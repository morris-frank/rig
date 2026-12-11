/**
 * NotebookLM: the consumer web app's undocumented batchexecute RPCs (LabsTailwindOrchestrationService)
 * through Chrome's cookies, and the Enterprise API through gcloud. The RPCs can break without
 * notice; payload layouts were observed on 2026-11-16 (bl boq_cloud-ml-notebooklm-ui-unified) and
 * 2026-11-24 (create, share, summary).
 */
import { existsSync, readdirSync, readFileSync, writeFileSync } from "node:fs";
import { join } from "node:path";
import { capture, say } from "tui-kit";
import { CHROME_DIR, LIMITS, entBase, entLabel, load, type Chrome, type Enterprise } from "./config";
import { cookies } from "./cookies";
import { AudioLimit, DAY, HttpError, RuntimeErr, patient, rpcError, type Ledger } from "./lib";
import { dumps, fromIso, or, truthy, utcIso } from "./py";

export const WEB = "https://notebook.google.com";
const UA = "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/140 Safari/537.36";
const MAX_AUTHUSER = 10; // Google caps signed-in accounts per browser profile at 10
export const FORM = "application/x-www-form-urlencoded;charset=UTF-8";
const TOKENS = ["SNlM0e", "cfb2h", "FdrFJe", "oPEP7c"] as const; // csrf, build label, session id, signed-in email

export const MIME: Record<string, string> = {
  pdf: "application/pdf",
  txt: "text/plain",
  md: "text/markdown",
  docx: "application/vnd.openxmlformats-officedocument.wordprocessingml.document",
  pptx: "application/vnd.openxmlformats-officedocument.presentationml.presentation",
  xlsx: "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet",
  mp3: "audio/mpeg",
  mpeg: "audio/mpeg",
  wav: "audio/wav",
  m4a: "audio/m4a",
  aac: "audio/aac",
  ogg: "audio/ogg",
  opus: "audio/ogg",
  mp4: "video/mp4",
  png: "image/png",
  jpg: "image/jpeg",
  jpeg: "image/jpeg",
};
export const isAudio = (name: string) => (MIME[name.slice(name.lastIndexOf(".") + 1)] ?? "").startsWith("audio/") && name.includes(".");

/** Python's urlencode (quote_plus). */
export const urlencode = (o: Record<string, string>) => new URLSearchParams(o).toString();

/** One HTTP request, no redirects followed; a non-2xx (redirects included) throws HttpError. */
export async function request(url: string, init: { method?: string; body?: Uint8Array | string; headers?: Record<string, string>; timeout?: number; follow?: boolean } = {}) {
  const r = await fetch(url, {
    method: init.method ?? (init.body !== undefined ? "POST" : "GET"),
    body: init.body as BodyInit | undefined,
    headers: init.headers,
    redirect: init.follow ? "follow" : "manual",
    signal: AbortSignal.timeout((init.timeout ?? 300) * 1000),
  });
  if (r.status < 200 || r.status >= 300) throw new HttpError(r.status, url, r.headers, await r.text().catch(() => ""));
  return r;
}

export class Session {
  email = "";
  tok: Record<string, string> = {};
  last = ""; // id of the last rpc sent
  constructor(
    readonly profile: string,
    readonly authuser: string, // switcher index or email (lh3 media hops accept only the index)
    readonly origin = WEB, // or the enterprise app, https://notebook.cloud.google.com
    readonly prefix = "", // enterprise: /go/<location>
    readonly page: Record<string, string> = {}, // extra page query, e.g. {project: ...}
  ) {}

  /**
   * Follow redirects by hand: audio hops notebook -> lh3.googleusercontent -> lh3.google ->
   * drum.usercontent, and each host needs its own cookies plus the account index. `out` receives
   * the response headers.
   */
  async get(url: string, data?: Uint8Array | string, ctype?: string, headers?: Record<string, string>, out?: Record<string, string>): Promise<Uint8Array> {
    for (let i = 0; i < 8; i++) {
      const host = new URL(url).hostname;
      if (host === "accounts.google.com") throw new RuntimeErr(`signed out; open ${this.origin} in Chrome to sign in again`);
      if (host.endsWith(".google.com") && !host.startsWith("notebook.") && !url.includes("authuser=")) url += (url.includes("?") ? "&" : "?") + `authuser=${this.authuser}`;
      const h: Record<string, string> = { Cookie: await cookies(this.profile, host), "User-Agent": UA, "X-Same-Domain": "1", Origin: this.origin };
      if (ctype) h["Content-Type"] = ctype;
      const at = url;
      try {
        const r = await patient(() => request(at, { body: data, headers: { ...h, ...headers } }));
        if (out) r.headers.forEach((v, k) => (out[k.toLowerCase()] = v));
        return new Uint8Array(await r.arrayBuffer());
      } catch (e) {
        const loc = e instanceof HttpError ? e.headers.get("location") : null;
        if (!(e instanceof HttpError) || ![301, 302, 303, 307, 308].includes(e.code) || !loc) throw e;
        url = new URL(loc, url).toString();
        if (e.code !== 307 && e.code !== 308) data = undefined;
      }
    }
    throw new RuntimeErr("too many redirects");
  }

  async open(): Promise<this> {
    const q = urlencode({ ...this.page, authuser: this.authuser });
    const html = new TextDecoder().decode(await this.get(`${this.origin}${this.prefix}/?${q}`));
    this.tok = Object.fromEntries(TOKENS.map((k) => [k, new RegExp(`"${k}":"([^"]*)"`).exec(html)?.[1] ?? ""]));
    if (!this.tok.SNlM0e) throw new RuntimeErr("no session token in page");
    this.email = this.tok.oPEP7c!;
    return this;
  }

  async rpc(rpcid: string, inner: unknown): Promise<any> {
    this.last = rpcid; // create names it when a payload does not parse
    const body = urlencode({ "f.req": dumps([[[rpcid, dumps(inner), null, "generic"]]]), at: this.tok.SNlM0e! });
    const qs = urlencode({ rpcids: rpcid, "source-path": `${this.prefix}/`, bl: this.tok.cfb2h!, "f.sid": this.tok.FdrFJe!, hl: "en", authuser: this.authuser });
    const raw = new TextDecoder().decode(await this.get(`${this.origin}${this.prefix}/_/LabsTailwindUi/data/batchexecute?${qs}`, body, FORM));
    for (const e of JSON.parse(raw.slice(raw.indexOf("\n") + 1)) as any[]) {
      if (e[0] === "wrb.fr" && e[1] === rpcid) {
        if (e[2] === null || e[2] === undefined) throw rpcError(rpcid, e[5]);
        return JSON.parse(e[2]);
      }
    }
    throw new RuntimeErr(`${rpcid}: unexpected response`);
  }
}

/** The profile's name as Chrome's profile picker shows it, else its folder name. */
export function pname(profile: string): string {
  try {
    return JSON.parse(readFileSync(join(CHROME_DIR, "Local State"), "utf8")).profile.info_cache[profile].name ?? profile;
  } catch {
    return profile;
  }
}

/** Every account in the profile's switcher: authuser 0, 1, ... until an index falls back to a seen account. */
export async function discover(c: Chrome): Promise<Session[]> {
  const found: Session[] = [];
  const seen = new Set<string>();
  for (let i = 0; i < MAX_AUTHUSER; i++) {
    let s: Session;
    try {
      s = await new Session(c.profile, String(i)).open();
    } catch (e) {
      if (!(e instanceof RuntimeErr)) throw e;
      say.line(`[chrome ${pname(c.profile)} #${i}] skipped: ${e.message}`); // one signed-out account must not hide the ones after it
      continue;
    }
    if (seen.has(s.email)) break;
    seen.add(s.email);
    if (!c.skip.includes(s.email)) found.push(s);
  }
  return found;
}

/** The audio file of an artifact, downloaded into `d` once; null for anything that is no finished audio. */
export async function webAudio(s: Session, art: any[], d: string): Promise<string | null> {
  // art: [id, title, type (1 = audio), sources, status (3 = ready), _, [_, opts, url, url, ...]]
  // consumer: art[6][5] = [[url, kind, mime], ...]; enterprise: art[6][2] = signed storage.googleapis URL
  if (art[2] !== 1 || art[4] !== 3 || art.length < 7 || !Array.isArray(art[6])) return null;
  // the original audio, not its transcript, revoicing or their PDFs
  const done = readdirSync(d).find((f) => f.startsWith(`${art[0]}.`) && isAudio(f) && !f.includes(".revoiced."));
  if (done) return join(d, done);
  const media: any[] = art[6].length > 5 && Array.isArray(art[6][5]) ? art[6][5] : [];
  let url: string | undefined = media.find((m) => Array.isArray(m) && m.length > 2 && m[2] === "audio/mp4")?.[0];
  url ||= art[6].find((x: unknown) => typeof x === "string" && x.startsWith("https://"));
  if (!url) return null;
  const data = await s.get(url);
  const head = (a: number, b: number) => new TextDecoder("latin1").decode(data.subarray(a, b));
  const ext = head(0, 4) === "RIFF" ? ".wav" : head(0, 3) === "ID3" ? ".mp3" : head(4, 8) === "ftyp" ? ".m4a" : ".bin";
  const dest = join(d, `${art[0]}${ext}`);
  writeFileSync(dest, data);
  return dest;
}

// Create, share and summary RPCs. CTX is the client context every one of them carries as the UI sent it.
export const CTX = [2, null, [1], [1, null, null, null, null, null, null, null, null, null, [1, 3]]];

/** The notebook's generated summary (the chat panel's .summary-content box), in Markdown. */
export async function webSummary(s: Session, nb: string): Promise<string> {
  const r = await s.rpc("VfAZjd", [nb, CTX]); // -> [[[summary], [[question, prompt], ...], ...], id]
  return truthy(r) && truthy(r[0]) && truthy(r[0][0]) && truthy(r[0][0][0]) ? r[0][0][0] : "";
}

/** Anyone with the link can view; idempotent. A Workspace that forbids it answers BLOCKED_BY_ADMIN_POLICY. */
export async function webShare(s: Session, nb: string): Promise<void> {
  try {
    await s.rpc("QDyure", [[[nb, null, [1, 0]]], 1, null, CTX]);
  } catch (e) {
    if (e instanceof RuntimeErr && e.message.includes("BLOCKED_BY_ADMIN_POLICY"))
      throw new RuntimeErr(`${s.email}'s Workspace admin does not allow sharing notebooks by link`);
    throw e;
  }
}

/** o4cbdc registers the source and returns its id; the bytes go up as a Google resumable upload. */
async function webUpload(s: Session, nb: string, f: string): Promise<string> {
  const name = f.slice(f.lastIndexOf("/") + 1);
  const r = await s.rpc("o4cbdc", [[[name, 3]], nb, CTX]);
  const sid: string = r[0][0][0][0];
  const data = new Uint8Array(readFileSync(f));
  const hdr: Record<string, string> = {};
  const meta = dumps({ PROJECT_ID: nb, SOURCE_NAME: name, SOURCE_ID: sid });
  const start = { "x-goog-upload-command": "start", "x-goog-upload-protocol": "resumable", "x-goog-upload-header-content-length": String(data.length) };
  await s.get(`${WEB}/upload/_/?authuser=${s.authuser}`, meta, FORM, start, hdr);
  const url = hdr["x-goog-upload-url"];
  if (!url) throw new RuntimeErr(`upload ${name}: no upload URL`);
  await s.get(url, data, "application/octet-stream", { "x-goog-upload-command": "upload, finalize", "x-goog-upload-offset": "0" });
  return sid;
}

/** Ledger an audio overview started on `email`, or its daily limit hit (limits.json). */
export function noteAudio(email: string, limited = false): void {
  const d: Ledger = existsSync(LIMITS) ? JSON.parse(readFileSync(LIMITS, "utf8")) : {};
  const a = (d[email] ??= {});
  const now = new Date();
  a.started = (a.started ?? []).filter((t) => now.getTime() - fromIso(t).getTime() < DAY);
  if (limited) a.limited = utcIso(now);
  else a.started.push(utcIso(now));
  writeFileSync(LIMITS, dumps(d, { indent: 1 }));
}

export async function webCreate(s: Session, files: string[], title: string, focus: string | undefined, lang: string, made?: (nb: string) => void): Promise<string> {
  const nb: string = (await s.rpc("CCqFvf", ["", null, null, CTX]))[2];
  made?.(nb); // record it now: a dropped connection below must not make the caller create it again
  await s.rpc("s0tc2d", [nb, [[null, null, null, [null, title]]], CTX]);
  say.line(`[${s.email}] notebook ${nb} (${title})`);
  const ids: string[] = [];
  for (const f of files) {
    ids.push(await webUpload(s, nb, f));
    say.line(`uploaded ${f.slice(f.lastIndexOf("/") + 1)}`);
  }
  // rLM1Ne (get notebook): [[title, [[[id], name, meta, [_, status]], ...], ...]]; 2 = ready, 1/5 = processing
  let state: Record<string, unknown> = {};
  for (let i = 0; i < 120; i++) {
    const got = or(await s.rpc("rLM1Ne", [nb, null, CTX, null, 1, [[null, null, []]]]), [[null, []]]);
    const srcs: any[] = or(got[0][1], []);
    state = Object.fromEntries(srcs.map((x) => [x[0][0], or(x[3], [null, null])[1]]));
    if (ids.every((id) => ![1, 5, null, undefined].includes(state[id] as number))) break;
    await Bun.sleep(5000);
  }
  const bad = ids.filter((id) => state[id] !== 2);
  if (bad.length) say.line(`sources not ready (${bad.map((id) => `${id}: ${state[id] ?? "None"}`).join(", ")}); audio may miss them`);
  // R7cb6c (create artifact), type 1 = audio; [focus, 2, None, sources, lang, None, 1 = deep dive]
  const ctx = [2, null, null, [1, null, null, null, null, null, null, null, null, null, [1]], [[1, 25, 4, 8, 10, 14, 2, 3, 6]]];
  const opts = [focus || "", 2, null, ids.map((id) => [id]), lang, null, 1];
  let art: any;
  try {
    art = await s.rpc("R7cb6c", [ctx, nb, [null, null, 1, ids.map((id) => [[id]]), null, null, [null, opts]]]);
  } catch (e) {
    if (e instanceof AudioLimit) {
      // delete it, or the retry on the next account leaves a duplicate without audio
      noteAudio(s.email, true);
      await s.rpc("WWINqb", [[nb], [2]]);
      say.line(`[${s.email}] deleted notebook ${nb}: daily Audio Overview limit`);
    }
    throw e;
  }
  noteAudio(s.email);
  say.line(`audio overview: started ${art[0][0]}`);
  return nb;
}

// ── enterprise: the NotebookLM Enterprise API ───────────────────────────────

const tokens = new Map<string, Promise<string>>();

function token(a: Enterprise): Promise<string> {
  const id = a.email ?? "";
  let p = tokens.get(id);
  if (!p) {
    p = capture(["gcloud", "auth", "print-access-token", ...(a.email ? [`--account=${a.email}`] : [])]).then((t) => t.trim());
    tokens.set(id, p);
    p.catch(() => tokens.delete(id));
  }
  return p;
}

export async function api(a: Enterprise, method: string, path: string, body?: unknown, data?: Uint8Array, headers?: Record<string, string>): Promise<any> {
  const h: Record<string, string> = { Authorization: `Bearer ${await token(a)}`, ...headers };
  let payload: Uint8Array | string | undefined = data;
  if (body !== undefined) {
    payload = dumps(body);
    h["Content-Type"] = "application/json";
  }
  const url = `https://${a.endpoint || a.location}-discoveryengine.googleapis.com/${path}`;
  try {
    const r = await patient(() => request(url, { method, body: payload, headers: h, timeout: 120, follow: true }));
    const text = await r.text();
    return text ? JSON.parse(text) : {};
  } catch (e) {
    if (!(e instanceof HttpError)) throw e;
    let text = e.body;
    try {
      text = JSON.parse(text).error.message ?? text.slice(0, 400); // Google's error envelope: its message, not the JSON
    } catch {
      text = text.slice(0, 400);
    }
    throw new RuntimeErr(`${method} ${path}: ${e.code} ${text}`);
  }
}

export const entUrl = (a: Enterprise, nb: string) => `https://notebook.cloud.google.com/${a.location}/notebook/${nb}?project=${a.project}`;

/** Readable by `a.share`, so its link in Zotero opens for the team. The API shares with named accounts only. */
export async function entShare(a: Enterprise, nb: string): Promise<void> {
  if (!a.share.length) throw new RuntimeErr(`no share list for ${entLabel(a)}: its notebook links would open only for the owner`);
  const roles = a.share.map((email) => ({ email, role: "PROJECT_ROLE_READER" }));
  await api(a, "POST", `${entBase(a)}/${nb}:share`, { accountAndRoles: roles, notifyViaEmail: false });
}

/** The enterprise web app, for audio: the API has no audio GET. Its artifact RPC is ca0cne. */
export async function entSession(a: Enterprise): Promise<Session> {
  const { chrome } = await load();
  const profile = a.chrome_profile || (chrome[0]?.profile ?? "Default");
  return new Session(profile, a.email || "0", "https://notebook.cloud.google.com", `/go/${a.location}`, { project: a.project }).open();
}

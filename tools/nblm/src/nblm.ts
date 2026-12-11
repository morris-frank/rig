/**
 * What nblm does: sync every account into notebooks/ + index.json, create a notebook from files,
 * work the Zotero queue, backfill, publish the marked notebooks; and the rows and preview the TUI
 * draws from the index.
 */
import { spawn } from "node:child_process";
import { closeSync, copyFileSync, existsSync, mkdirSync, mkdtempSync, openSync, readdirSync, readFileSync, statSync, unlinkSync, utimesSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { basename, dirname, join, relative, resolve } from "node:path";
import { capture, inherit, say } from "tui-kit";
import { CONFIG, Fatal, HOME, LIMITS, LOG, OUT, PUBLISH, config, entBase, entLabel, expand, load, type Enterprise } from "./config";
import { MIME, Session, WEB, api, discover, entSession, entShare, entUrl, isAudio, pname, webAudio, webCreate, webShare, webSummary } from "./google";
import { AudioLimit, RuntimeErr, Throttled, ZKEY, cite, cleanSource, each, freeAt, keepUnsynced, match, paperTitle, plain, turns, type Ledger, type Library, type Row } from "./lib";
import { dumps, localIso, or, str, strftime, truthy } from "./py";
import { DISCLAIMER, byLib, filed, libOf, libraries, markDone, retag, transcript, transcriptPdf, writeback, zkey, zot, zoteroLibrary, zoteroPdfs, zoteroRef, zoteroUrl, quote } from "./zotero";

const readJson = (f: string) => JSON.parse(readFileSync(f, "utf8"));
const INDEX = join(OUT, "index.json");
const errName = (e: unknown) => (e instanceof RuntimeErr ? "RuntimeError" : e instanceof Error ? e.constructor.name : "Error");
const msg = (e: unknown) => (e instanceof Error ? e.message : String(e));
const stemOf = (p: string) => basename(p).replace(/\.[^.]*$/, "");

export function row(nb: string, title: string | null, account: string, backend: Row["backend"], sources: number, audio: string[], url: string): Row {
  return { id: nb, title, accounts: [account], backend, sources, audio: audio.map((p) => relative(OUT, p)), url };
}

// ── sync ─────────────────────────────────────────────────────────────────────

async function syncWeb(s: Session, index: Record<string, Row>): Promise<void> {
  const nbs: any[] = or(or(await s.rpc("wXbhsf", [null, 1, null, [2]]), [null])[0], []);
  say.line(`[${s.email}] ${nbs.length} notebooks`);
  const created = join(OUT, "created.json");
  const mine = new Set<string>(existsSync(created) ? readJson(created) : []);
  await each(async (n) => {
    try {
      await syncWebOne(s, n, index, mine);
    } catch (e) {
      if (e instanceof Throttled) throw e;
      say.line(`  ${truthy(n) ? str(n[0]) : str(n)}: ${errName(e)}: ${msg(e)}`);
    }
  }, nbs);
}

async function syncWebOne(s: Session, n: any[], index: Record<string, Row>, mine: Set<string>): Promise<void> {
  const [title, sources, nb] = [n[0], or(n[1], []) as any[], n[2] as string];
  if (nb in index) {
    index[nb]!.accounts.push(s.email); // claimed: an account sharing it does not sync it too
    return;
  }
  const r = (index[nb] = row(nb, title, s.email, "web", sources.length, [], `${WEB}/notebook/${nb}?authuser=${s.email}`));
  const d = join(OUT, nb);
  mkdirSync(d, { recursive: true });
  writeFileSync(join(d, "notebook.json"), dumps({ raw: n }, { indent: 1, ascii: false }));
  let audio: string[] = [];
  let arts: any[] = [];
  try {
    arts = or(or(await s.rpc("gArtLc", [[2], nb, 'NOT artifact.status = "ARTIFACT_STATUS_SUGGESTED"']), [null])[0], []);
    writeFileSync(join(d, "artifacts.json"), dumps({ raw: arts }, { indent: 1, ascii: false }));
    for (const a of arts) {
      const p = await webAudio(s, a, d);
      if (p) audio.push(p);
    }
  } catch (e) {
    if (e instanceof Throttled) throw e;
    say.line(`  ${str(title)}: artifacts: ${msg(e)}`);
  }
  try {
    const text = await webSummary(s, nb);
    if (text) writeFileSync(join(d, "summary.txt"), text + "\n");
  } catch (e) {
    if (e instanceof Throttled) throw e;
    say.line(`  ${str(title)}: summary: ${msg(e)}`);
  }
  r.audio = audio.map((p) => relative(OUT, p));
  say.line(`  ${str(title)}${audio.length ? `  [${audio.length} audio]` : ""}`);
  const keys = [...new Set(sources.filter((src) => typeof src[1] === "string").map((src) => ZKEY.exec(src[1])?.[1]).filter((k): k is string => !!k))].sort();
  if ((await load()).group && keys.length) {
    try {
      r.zotero = await Promise.all(keys.map(async (k) => ({ key: k, url: await zoteroUrl(await libOf(k), k) })));
      if (audio.length && mine.has(nb)) {
        // only notebooks nblm created (created.json); hand-made ones stay untouched
        try {
          await webShare(s, nb); // link-public, so the URL filed in Zotero opens for the team
        } catch (e) {
          if (!(e instanceof RuntimeErr)) throw e;
          say.line(`  ${str(title)}: not shared: ${e.message}`);
        }
        const sf = join(d, "summary.txt");
        const summary = existsSync(sf) ? readFileSync(sf, "utf8").trim() : "";
        const names = Object.fromEntries(arts.map((a) => [a[0], a[1]]));
        for (const [lib, ks] of Object.entries(await byLib(keys))) await writeback(lib, ks, audio, names, d, `${WEB}/notebook/${nb}`, "NotebookLM", summary);
      }
    } catch (e) {
      if (e instanceof Throttled) throw e;
      say.line(`  ${str(title)}: zotero: ${msg(e)}`);
    }
  }
}

async function syncEnterprise(a: Enterprise, index: Record<string, Row>): Promise<void> {
  let web: Session | null = null;
  try {
    web = await entSession(a);
  } catch (e) {
    say.line(`[${entLabel(a)}] no audio: ${msg(e)}`); // metadata still syncs without the web session
  }
  const nbs: any[] = [];
  let page = "";
  for (;;) {
    const r = await api(a, "GET", `${entBase(a)}:listRecentlyViewed?pageSize=500` + (page ? `&pageToken=${page}` : ""));
    nbs.push(...(r.notebooks ?? []));
    if (!(page = r.nextPageToken)) break;
  }
  say.line(`[${entLabel(a)} · ${a.project}] ${nbs.length} enterprise notebooks`);
  await each(async (n) => {
    try {
      await syncEnterpriseOne(a, web, n, index);
    } catch (e) {
      if (e instanceof Throttled) throw e;
      say.line(`  ${n.notebookId ?? "None"}: ${errName(e)}: ${msg(e)}`);
    }
  }, nbs);
}

async function syncEnterpriseOne(a: Enterprise, web: Session | null, n: any, index: Record<string, Row>): Promise<void> {
  const nb: string = n.notebookId;
  if (nb in index) {
    index[nb]!.accounts.push(entLabel(a));
    return;
  }
  index[nb] = row(nb, n.title ?? null, entLabel(a), "enterprise", 0, [], entUrl(a, nb));
  try {
    n = await api(a, "GET", `${entBase(a)}/${nb}`);
  } catch (e) {
    if (!(e instanceof RuntimeErr)) throw e;
    say.line(`  ${nb}: ${e.message}`);
  }
  const d = join(OUT, nb);
  mkdirSync(d, { recursive: true });
  writeFileSync(join(d, "notebook.json"), dumps(n, { indent: 2, ascii: false }));
  const body = n.notebook ?? n;
  const title = body.title ?? null;
  const audio: string[] = [];
  let arts: any[] = [];
  if (web) {
    try {
      const ctx = { "70000": `projects/${a.project}/locations/${a.location}/notebooks/${nb}` };
      arts = or(or(await web.rpc("ca0cne", [[2], nb, ctx]), [null])[0], []);
      writeFileSync(join(d, "artifacts.json"), dumps({ raw: arts }, { indent: 1, ascii: false }));
      for (const art of arts) {
        const p = await webAudio(web, art, d);
        if (p) audio.push(p);
      }
    } catch (e) {
      if (e instanceof Throttled) throw e;
      say.line(`  ${str(title)}: artifacts: ${msg(e)}`);
    }
  }
  const r = index[nb]!;
  Object.assign(r, { title, sources: (body.sources ?? []).length, audio: audio.map((p) => relative(OUT, p)) });
  say.line(`  ${str(title)}${audio.length ? `  [${audio.length} audio]` : ""}`);
  if ((await load()).group) {
    const keys = [...new Set((body.sources ?? []).map((src: any) => ZKEY.exec(src.title ?? "")?.[1]).filter(Boolean) as string[])].sort();
    const names = Object.fromEntries(arts.map((art) => [art[0], art[1]]));
    try {
      r.zotero = await Promise.all(keys.map(async (k) => ({ key: k, url: await zoteroUrl(await libOf(k), k) })));
      if (keys.length && audio.length) {
        await entShare(a, nb);
        for (const [lib, ks] of Object.entries(await byLib(keys))) await writeback(lib, ks, audio, names, d, r.url, "NotebookLM Enterprise");
      }
    } catch (e) {
      if (e instanceof Throttled) throw e;
      say.line(`  ${str(title)}: zotero: ${msg(e)}`);
    }
  }
}

export async function sync(): Promise<void> {
  mkdirSync(OUT, { recursive: true });
  const index: Record<string, Row> = {}; // keyed by notebook id: one shared with several accounts appears once
  const synced = new Set<string>(); // "backend\taccount" whose listing worked: a web and an enterprise account can share an email
  const { chrome, ent } = await load();
  const jobs: [string, string, () => Promise<void>][] = ent.map((a) => ["enterprise", entLabel(a), () => syncEnterprise(a, index)]);
  for (const c of chrome) {
    try {
      for (const s of await discover(c)) jobs.push(["web", s.email, () => syncWeb(s, index)]);
    } catch (e) {
      say.line(`[chrome ${pname(c.profile)}] skipped: ${msg(e)}`); // e.g. no such Chrome profile, Keychain access refused
    }
  }
  await Promise.all(jobs.map(async ([backend, name, fn]) => {
    try {
      await fn();
      synced.add(`${backend}\t${name}`);
    } catch (e) {
      say.line(`[${name}] skipped: ${msg(e)}`);
    }
  }));
  keepUnsynced(index, synced, existsSync(INDEX) ? readJson(INDEX).notebooks : []);
  const rows = Object.values(index).sort((a, b) => cmp((a.title || "").toLowerCase(), (b.title || "").toLowerCase()));
  writeFileSync(INDEX, dumps({ synced: localIso(), notebooks: rows }, { indent: 2, ascii: false }));
  say.line(`${rows.length} notebooks -> ${OUT}`);
}

const cmp = (a: string, b: string) => (a < b ? -1 : a > b ? 1 : 0);

// ── create ───────────────────────────────────────────────────────────────────

/** Every file behind the paths: a folder means its files, hidden ones skipped. */
export function collect(paths: string[]): string[] {
  const files: string[] = [];
  for (const p of paths) {
    let st;
    try {
      st = statSync(p);
    } catch {
      throw new Fatal(`not found: ${p}`);
    }
    if (st.isDirectory()) {
      const found: string[][] = [];
      const walk = (dir: string, parts: string[]) => {
        for (const e of readdirSync(dir, { withFileTypes: true })) {
          if (e.name.startsWith(".")) continue;
          const full = join(dir, e.name);
          if (e.isDirectory()) walk(full, [...parts, e.name]);
          else {
            try {
              if (statSync(full).isFile()) found.push([...parts, e.name]);
            } catch {}
          }
        }
      };
      walk(p, []);
      found.sort((a, b) => {
        for (let i = 0; i < Math.min(a.length, b.length); i++) if (a[i] !== b[i]) return cmp(a[i]!, b[i]!);
        return a.length - b.length;
      });
      files.push(...found.map((parts) => join(p, ...parts)));
    } else if (st.isFile()) files.push(p);
    else throw new Fatal(`not found: ${p}`);
  }
  return files;
}

/** The signed-in Chrome account `email` (any [[chrome]] profile), or the first profile's first account. */
async function webAccount(email?: string): Promise<Session> {
  const { chrome } = await load();
  const profiles = chrome.length ? chrome : [{ profile: "Default", skip: [] }];
  for (const c of email ? profiles : profiles.slice(0, 1)) {
    let found: Session[];
    try {
      // by switcher index, not email: the upload endpoint ignores an email authuser
      found = email ? await discover(c) : [await new Session(c.profile, "0").open()];
    } catch (e) {
      say.line(`[chrome ${pname(c.profile)}] ${msg(e)}`);
      continue;
    }
    const s = found.find((x) => !email || x.email === email);
    if (s) return s;
  }
  throw new RuntimeErr(`no Chrome profile is signed in to notebook.google.com${email ? ` as ${email}` : ""}`);
}

/**
 * New notebook from `paths` -> [account label, notebook id, url]. `account` is a Chrome account's
 * email (consumer NotebookLM), else an [[enterprise]] email; none = the first Chrome account.
 * `made(nb)` is called as soon as the notebook exists, before its sources and audio.
 */
export async function create(account: string | undefined, paths: string[], title: string | undefined, focus: string | undefined, lang: string, made?: (nb: string) => void): Promise<[string, string, string]> {
  const ent = (await load()).ent.find((x) => account && x.email === account);
  let s: Session | null;
  try {
    s = await webAccount(account); // an email signed in to Chrome creates on the web even when it is also an [[enterprise]] one
  } catch (e) {
    if (!(e instanceof RuntimeErr) || !ent) throw e;
    s = null;
  }
  const tmp = mkdtempSync(join(tmpdir(), "nblm-zotero-"));
  const names: string[] = [];
  const local: string[] = [];
  const zfiles: string[] = [];
  for (const p of paths) {
    const ref = await zoteroRef(p);
    if (ref) {
      const [name, got] = await zoteroPdfs(...ref, tmp);
      names.push(name);
      zfiles.push(...got);
    } else local.push(p);
  }
  const files = [...zfiles, ...collect(local).filter((f) => {
    const ok = f.slice(f.lastIndexOf(".") + 1).toLowerCase() in MIME && basename(f).includes(".");
    if (!ok) say.line(`skip (unsupported): ${f}`);
    return ok;
  })];
  if (!files.length) throw new RuntimeErr("no supported files");
  if (!title) {
    const p = resolve(paths[0]!);
    const isDir = (() => {
      try {
        return statSync(p).isDirectory();
      } catch {
        return false;
      }
    })();
    title = names.length && paths.length === 1 ? names[0]! : paths.length === 1 ? (isDir ? basename(p) : stemOf(p)) : `nblm ${strftime("%Y-%m-%d %H:%M", new Date())}`;
  }
  if (s) {
    let nb: string;
    try {
      nb = await webCreate(s, files, title, focus, lang, made);
    } catch (e) {
      if (e instanceof TypeError || e instanceof RangeError || e instanceof SyntaxError) throw new RuntimeErr(`${s.last}: unexpected response (${e.constructor.name}: ${e.message})`); // an RPC payload changed shape
      throw e;
    }
    const ledger = join(OUT, "created.json"); // sync files only these in Zotero
    const mine: string[] = existsSync(ledger) ? readJson(ledger) : [];
    writeFileSync(ledger, dumps([...new Set([...mine, nb])].sort(), { indent: 1 }));
    try {
      await webShare(s, nb);
    } catch (e) {
      if (!(e instanceof RuntimeErr)) throw e;
      say.line(`not shared: ${e.message}`); // the notebook stands; only its link stays private
    }
    return listed(row(nb, title, s.email, "web", files.length, [], `${WEB}/notebook/${nb}?authuser=${s.email}`));
  }
  const a = ent!;
  const nb: string = (await api(a, "POST", entBase(a), { title })).notebookId;
  made?.(nb);
  say.line(`[${entLabel(a)}] notebook ${nb} (${title})`);
  if (a.share.length) await entShare(a, nb);
  const ids: string[] = [];
  for (const f of files) {
    const r = await api(a, "POST", `upload/${entBase(a)}/${nb}/sources:uploadFile`, undefined, new Uint8Array(readFileSync(f)), {
      "X-Goog-Upload-File-Name": basename(f),
      "X-Goog-Upload-Protocol": "raw",
      "Content-Type": MIME[f.slice(f.lastIndexOf(".") + 1).toLowerCase()]!,
    });
    ids.push(r.sourceId.id);
    say.line(`uploaded ${basename(f)}`);
  }
  for (const sid of ids) {
    // sources must finish processing before the audio overview is generated
    for (let i = 0; i < 60; i++) {
      const st: string = (await api(a, "GET", `${entBase(a)}/${nb}/sources/${sid}`)).settings?.status ?? "";
      if (st === "SOURCE_STATUS_COMPLETE" || st.includes("FAIL")) {
        if (st.includes("FAIL")) say.line(`source ${sid} failed: ${st}`);
        break;
      }
      await Bun.sleep(5000);
    }
  }
  const opts = { languageCode: lang, ...(focus ? { episodeFocus: focus } : {}) };
  const ao = await api(a, "POST", `${entBase(a)}/${nb}/audioOverviews`, { generationOptions: opts });
  say.line(`audio overview: ${ao.audioOverview?.status ?? "None"}`);
  return listed(row(nb, title, entLabel(a), "enterprise", files.length, [], entUrl(a, nb)));
}

/** Put a new notebook into index.json at once, so the TUI shows it before the next sync. */
function listed(r: Row): [string, string, string] {
  const idx = existsSync(INDEX) ? readJson(INDEX) : { synced: "", notebooks: [] };
  r.created = Date.now() / 1000;
  idx.notebooks = [...idx.notebooks.filter((n: Row) => n.id !== r.id), r];
  mkdirSync(OUT, { recursive: true });
  writeFileSync(INDEX, dumps(idx, { indent: 2, ascii: false }));
  return [r.accounts[0]!, r.id, r.url];
}

// ── the Zotero queue and backfill ────────────────────────────────────────────

/**
 * The Zotero tag queue: an item (paper or single attachment) tagged `nblm` gets a notebook and
 * becomes `nblm:pending`; once the sync before this has filed its audio, it becomes `nblm:done`.
 * queue.json maps item key -> notebook id. An account at its daily Audio Overview limit is dropped
 * from `accounts` and the item goes to the next; with none left it waits for the next run.
 */
async function queue(lib: string, accounts: string[], focus: string | undefined, lang: string): Promise<void> {
  const g = lib;
  const stateF = join(OUT, "queue.json");
  const state: Record<string, string> = existsSync(stateF) ? readJson(stateF) : {};
  const save = () => writeFileSync(stateF, dumps(state, { indent: 1 }));
  const audio: Record<string, string[]> = existsSync(INDEX) ? Object.fromEntries(readJson(INDEX).notebooks.map((r: Row) => [r.id, r.audio])) : {};
  for (const tag of ["nblm:pending", "nblm"]) {
    const items: any[] = [];
    for (let start = 0; ; start += 100) {
      const batch = await zot("GET", `${g}/items?tag=${quote(tag)}&limit=100&start=${start}`);
      if (!batch?.length) break;
      items.push(...batch);
    }
    for (const it of items) {
      const key: string = it.key;
      const title = (it.data.title ?? "").slice(0, 60);
      try {
        if (await filed(g, key)) {
          await retag(g, key, tag, "nblm:done");
          say.line(`queue: ${key} ${title}: done`);
        } else if (tag === "nblm:pending") {
          // reported, not retagged: audio can take a while
          const age = Date.now() - new Date(it.data.dateModified).getTime();
          const nb = state[key];
          if (age > 2 * 3600e3 && !truthy(nb && audio[nb])) say.line(`queue: ${key} ${title}: pending ${Math.floor(age / 3600e3)} h, no audio in ${nb ?? "None"}`);
        } else {
          let nb = state[key]; // set but still `nblm`: a create that failed after making it
          const made = (n: string) => {
            state[key] = n;
            save();
          };
          while (!nb && accounts.length) {
            try {
              nb = (await create(accounts[0], [await zoteroUrl(lib, key)], undefined, focus, lang, made))[1];
            } catch (e) {
              if (!(e instanceof AudioLimit)) throw e;
              delete state[key]; // webCreate deleted the notebook
              save();
              say.line(`queue: ${accounts.shift()} at its daily Audio Overview limit`);
            }
          }
          if (!nb) {
            say.line(`queue: ${key} ${title}: every account at its limit; next run`);
            continue;
          }
          state[key] = nb;
          save();
          const idx = readJson(INDEX); // the TUI shows it as a paper before the sync
          for (const r of idx.notebooks) if (r.id === nb) r.zotero = [{ key, url: await zoteroUrl(lib, key) }];
          writeFileSync(INDEX, dumps(idx, { indent: 2, ascii: false }));
          await retag(g, key, tag, "nblm:pending");
          say.line(`queue: ${key} ${title}: notebook ${nb}`);
        }
      } catch (e) {
        say.line(`queue: ${key} ${title}: ${e instanceof Fatal ? "SystemExit" : errName(e)}: ${msg(e)}`);
      }
    }
  }
}

/** -s: sync, then (with a Zotero group) the tag queue on every account not resting at its limit. */
export async function syncAll(account: string | undefined, focus: string | undefined, lang: string, alsoQueue: boolean): Promise<void> {
  await sync();
  if (!alsoQueue || !(await load()).group) return;
  let accounts: string[] = [];
  if (account) accounts = [account];
  else for (const c of (await load()).chrome) accounts.push(...(await discover(c)).map((s) => s.email));
  const led: Ledger = existsSync(LIMITS) && !account ? readJson(LIMITS) : {};
  const resting = accounts.filter((a) => {
    const f = freeAt(led[a] ?? {});
    return f && f > new Date();
  });
  accounts = accounts.filter((a) => !resting.includes(a));
  if (resting.length) say.line(`queue: at the daily audio limit, skipped: ${resting.join(", ")}`);
  for (const lib of await libraries()) await queue(lib, accounts, focus, lang);
}

/**
 * File the audio of notebooks made before the queue, or by hand. Only a notebook whose every source
 * is a paper already in one library qualifies. Remote notebooks stay untouched (not shared).
 */
export async function backfill(): Promise<void> {
  const libs: Record<string, Library> = {};
  for (const lib of await libraries()) libs[lib] = await zoteroLibrary(lib);
  const index: Record<string, Row> = Object.fromEntries(readJson(INDEX).notebooks.map((n: Row) => [n.id, n]));
  const dirs = readdirSync(OUT, { withFileTypes: true }).filter((e) => e.isDirectory()).map((e) => e.name).sort();
  for (const name of dirs) {
    const d = join(OUT, name);
    // zotero-*.m4a: compact()'s upload copy of a WAV, not its own overview
    const audio = readdirSync(d).filter((f) => isAudio(f) && !f.startsWith("zotero-")).sort().map((f) => join(d, f));
    const zf = join(d, "zotero.json");
    const done = existsSync(zf) ? readJson(zf) : {};
    const nf = join(d, "notebook.json");
    if (audio.every((a) => done[basename(a)]?.complete) || !existsSync(nf)) continue;
    const j = readJson(nf);
    const n: Partial<Row> & { backend?: string } = index[name] ?? {};
    let names: string[];
    if ("raw" in j) {
      const raw = j.raw;
      const srcs: any[] = or(Array.isArray(raw) && raw.length > 1 ? raw[1] : null, []);
      names = srcs.filter((s) => typeof s[1] === "string").map((s) => s[1]);
    } else names = (j.sources ?? []).map((s: any) => s.title ?? "");
    const hits = Object.fromEntries(Object.entries(libs).map(([lib, z]) => [lib, names.map((s) => match(s, z))]));
    const lib = Object.keys(hits).find((l) => names.length && hits[l]!.every(Boolean));
    if (!lib) continue;
    const keys = [...new Set(hits[lib]! as string[])].sort();
    const af = join(d, "artifacts.json");
    let arts: any = existsSync(af) ? readJson(af).raw : [];
    arts = Array.isArray(arts) ? Object.fromEntries(arts.filter((a: any) => Array.isArray(a) && a.length > 1).map((a: any) => [a[0], a[1]])) : {};
    const sf = join(d, "summary.txt");
    const summary = existsSync(sf) ? readFileSync(sf, "utf8").trim() : "";
    const web = (n.backend ?? "web") === "web";
    const url = web ? `${WEB}/notebook/${name}` : n.url ?? "";
    try {
      await writeback(lib, keys, audio, arts, d, url, web ? "NotebookLM" : "NotebookLM Enterprise", summary);
      for (const k of keys) await markDone(lib, k);
      say.line(`backfill: ${n.title || name}: ${lib} ${keys.join(", ")}`);
    } catch (e) {
      say.line(`backfill: ${n.title || name}: ${msg(e)}`);
    }
  }
}

// ── the index as the TUI reads it ────────────────────────────────────────────

export const published = (): string[] => (existsSync(PUBLISH) ? readJson(PUBLISH) : []);
export type Notebook = Row & { created: number };

/** index.json's notebooks, newest first, each with `created` (epoch s). */
export function notebooks(): Notebook[] {
  const out: Notebook[] = [];
  for (const n of existsSync(INDEX) ? (readJson(INDEX).notebooks as Row[]) : []) {
    const d = join(OUT, n.id);
    if (!n.created) {
      try {
        // web raw[5][8] = [created s, ns] (observed 2026-11-27); enterprise metadata.createTime
        const j = readJson(join(d, "notebook.json"));
        if ("raw" in j) n.created = j.raw[5][8][0];
        else {
          const ct = (j.notebook ?? j).metadata?.createTime;
          if (ct) n.created = new Date(ct.replace(/(\.\d{3})\d+/, "$1")).getTime() / 1000;
        }
      } catch {}
      if (!truthy(n.created)) {
        try {
          n.created = statSync(d).mtimeMs / 1000;
        } catch {
          n.created = 0;
        }
      }
    }
    out.push(n as Notebook);
  }
  return out.sort((a, b) => b.created - a.created);
}

export const lastSync = (): string => (existsSync(INDEX) ? String(readJson(INDEX).synced ?? "").slice(0, 16).replace("T", " ") : "");
export const isFiled = (n: Row) => existsSync(join(OUT, n.id, "zotero.json")); // backfilled ones have no index link, only this

/** The old fzf rows (`--rows`): hidden fields url, audio, paper urls, id; then what is shown. */
export function tuiRows(): string {
  const pub = published();
  return notebooks().map((n) => {
    const z = n.zotero ?? [];
    const filed = isFiled(n);
    // Zotero red #CC2936: ● audio filed back, ○ built from papers but nothing filed yet
    const zot = z.length || filed ? `\x1b[38;2;204;41;54m${filed ? "●" : "○"} zot\x1b[0m` : "     ";
    const mark = pub.includes(n.id) ? "\x1b[38;2;238;128;42m rss\x1b[0m" : "     "; // feed-icon orange
    const when = `\x1b[2m${strftime("%Y-%m-%d", new Date(n.created * 1000))}\x1b[0m`;
    const shown = `${when}   ${String(n.sources).padStart(3)}  ♪ ${String(n.audio.length).padStart(2)}  ${zot}  ${mark}  ${n.title || "(untitled)"}`;
    const audio = n.audio.length ? join(OUT, n.audio[0]!) : "";
    return [n.url, audio, z.map((x) => x.url).join(" "), n.id, shown].join("\t");
  }).join("\n");
}

const artTitles = (nb: string): Record<string, string> => {
  try {
    return Object.fromEntries(readJson(join(OUT, nb, "artifacts.json")).raw.map((a: any[]) => [a[0], a[1]]));
  } catch {
    return {};
  }
};

/** The preview pane: date, accounts, links, sources, summary, audio and transcript. ANSI bold only. */
export function preview(nb: string): string {
  const n = notebooks().find((x) => x.id === nb);
  if (!n) return "";
  const d = join(OUT, nb);
  const b = (s: string) => `\x1b[1m${s}\x1b[0m`;
  const out: string[] = [b(n.title || "(untitled)")];
  const pub = published().includes(nb) ? " · marked for the podcast" : "";
  out.push(`${strftime("%a %-d %b %Y, %H:%M", new Date(n.created * 1000))} · ${n.backend}${pub}`);
  out.push(`${n.accounts.join(", ")}\n${n.url}`);
  for (const z of n.zotero ?? []) out.push(z.url);
  let names: unknown[] = [];
  try {
    const j = readJson(join(d, "notebook.json"));
    names = "raw" in j ? (or(j.raw[1], []) as any[]).map((s) => s[1]) : ((j.notebook ?? j).sources ?? []).map((s: any) => s.title);
  } catch {}
  if (names.length) {
    out.push(`\n${b(`Sources (${names.length})`)}`);
    for (const s of names) out.push(`  · ${str(s)}`);
  }
  if (existsSync(join(d, "summary.txt"))) out.push(`\n${b("Summary")}\n${plain(readFileSync(join(d, "summary.txt"), "utf8").trim())}`);
  const titles = artTitles(nb);
  for (const rel of n.audio) {
    const a = join(OUT, rel);
    out.push(`\n${b(titles[stemOf(a)] || stemOf(a))}\n${a}`);
    const r = join(dirname(a), `${stemOf(a)}.revoiced.mp3`); // ^v's, beside its editable .revoiced.md
    if (existsSync(r)) out.push(r);
    const t = join(dirname(a), `${stemOf(a)}.transcript.md`);
    if (existsSync(t)) {
      out.push(t);
      for (const [who, line] of turns(readFileSync(t, "utf8"))) out.push(`${who}: ${line}`);
    }
  }
  return out.join("\n") + "\n";
}

/** The audio a notebook can play: each overview, and its revoicing after it. */
export function playable(nb: string): [string, string][] {
  const n = notebooks().find((x) => x.id === nb);
  const titles = artTitles(nb);
  const opts: [string, string][] = [];
  for (const rel of n?.audio ?? []) {
    const a = join(OUT, rel);
    opts.push([a, titles[stemOf(a)] || stemOf(a)]);
    const v = join(dirname(a), `${stemOf(a)}.revoiced.mp3`);
    if (existsSync(v)) opts.push([v, `${titles[stemOf(a)] || stemOf(a)} (revoiced)`]);
  }
  return opts;
}

/**
 * The notebook's first audio overview spoken again by cappy in a fresh cast of voices. It speaks
 * <stem>.revoiced.md, a copy of the transcript made once, so a line edited out there stays out of
 * every later revoicing; a `voices:` block in its front matter pins speakers. cappy writes
 * <stem>.revoiced.mp3 beside it.
 */
export async function revoice(nb: string): Promise<void> {
  const n = notebooks().find((x) => x.id === nb);
  if (!n || !n.audio.length) throw new Fatal("revoice: this notebook has no audio overview");
  const a = join(OUT, n.audio[0]!);
  const md = join(dirname(a), `${stemOf(a)}.revoiced.md`);
  if (!existsSync(md)) {
    const t = await transcript(a);
    copyFileSync(t, md);
    const st = statSync(t);
    utimesSync(md, st.atime, st.mtime);
  }
  const code = await inherit(["cappy", "speech", "revoice", md]);
  if (code) throw new RuntimeErr(`cappy speech revoice exited ${code}`);
  if (published().includes(nb)) await publish(); // a podcast episode takes its revoicing at once
}

/** Flip `nb` in publish.json. */
export function toggleMark(nb: string): boolean {
  const set = new Set(published());
  const on = !set.has(nb);
  if (on) set.add(nb);
  else set.delete(nb);
  mkdirSync(OUT, { recursive: true });
  writeFileSync(PUBLISH, dumps([...set].sort(), { indent: 1 }) + "\n");
  return on;
}

/** The published episode file stem for `nb`, if it is on the site. */
export async function episodeStem(nb: string): Promise<{ stem: string; site: string } | null> {
  const cfg = (await config()).publish ?? {};
  const dir = join(expand(cfg.media ?? "/nonexistent"), "podcast", nb);
  const eps = existsSync(dir) ? readdirSync(dir).filter((f) => f.endsWith(".episode.json")).sort() : [];
  if (!eps.length) return null;
  return { stem: eps[0]!.slice(0, -".episode.json".length), site: expand(cfg.site ?? ".") };
}

/** Run nblm with `args` detached, output appended to nblm.log; resolves to its exit code. */
export function background(...args: string[]): Promise<number> {
  mkdirSync(HOME, { recursive: true });
  const fd = openSync(LOG, "a");
  writeFileSync(fd, `\n--- ${strftime("%Y-%m-%d %H:%M:%S", new Date())} nblm ${args.map(shq).join(" ")}\n`);
  const child = spawn(process.execPath, ["--no-env-file", Bun.main, ...args], { stdio: ["ignore", fd, fd], detached: true });
  closeSync(fd);
  child.unref();
  return new Promise((res) => {
    child.on("exit", (code) => res(code ?? 1));
    child.on("error", () => res(1));
  });
}
const shq = (s: string) => (/^[\w@%+=:,./-]+$/.test(s) ? s : `'${s.replaceAll("'", `'"'"'`)}'`);

// ── publish: the notebooks in publish.json as episode files ──────────────────
// Audio, transcript JSON/PDF/Markdown and one <stem>.episode.json per episode go to the bucket mirror
// <media>/podcast/<notebook>/; the site's `mise run podcast:build` turns every episode file into
// episodes.json + feed.xml and copies the mirror up with rclone (adds and updates, never deletes).

type Episode = { nb: string; id: string; notebook: string; audio: string; title: string; date: Date; dur: number; summary: string; sources: [string, string][]; transcript: string | null };

/** (citation, DOI or group Zotero link) for a source in any library, else (its cleaned name, its URL or ''). */
async function source(name: string, group: string | null, libs: Record<string, Library>): Promise<[string, string]> {
  for (const [lib, topBy] of Object.entries(libs)) {
    const k = match(name, topBy);
    if (k) {
      const d = topBy[0][k]!;
      const m = /^DOI:\s*(\S+)/im.exec(d.extra ?? "");
      const doi = d.DOI || (m ? m[1] : "");
      // a personal item's Zotero link is private, a DOI is not
      const url = doi ? `https://doi.org/${doi}` : lib === `/groups/${group}` ? await zoteroUrl(lib, k) : "";
      return [cite(d), url];
    }
  }
  return cleanSource(name);
}

async function episodes(group: string | null): Promise<Episode[]> {
  const index: Record<string, Row> = Object.fromEntries(readJson(INDEX).notebooks.map((n: Row) => [n.id, n]));
  const libs: Record<string, Library> = {};
  if (await zkey()) for (const lib of await libraries()) libs[lib] = await zoteroLibrary(lib);
  const eps: Episode[] = [];
  for (const nb of published()) {
    const d = join(OUT, nb);
    let n: { title: string | null; audio: string[] } | undefined = index[nb];
    if (!n && !existsSync(join(d, "notebook.json"))) {
      say.line(`publish: ${nb} is not in index.json or on disk, skipped`);
      continue;
    }
    const raw = readJson(join(d, "notebook.json")).raw;
    // an account the last sync skipped drops out of index.json; its folder still has it all
    n ??= {
      title: truthy(raw) && typeof raw[0] === "string" ? raw[0] : "",
      audio: readdirSync(d).sort().filter(isAudio).map((f) => `${nb}/${f}`),
    };
    const af = join(d, "artifacts.json");
    let artList: any = existsSync(af) ? readJson(af).raw : [];
    const arts: Record<string, any[]> = Array.isArray(artList) ? Object.fromEntries(artList.filter((a: any) => Array.isArray(a) && a.length).map((a: any) => [a[0], a])) : {};
    const sf = join(d, "summary.txt");
    const summary = existsSync(sf) ? plain(readFileSync(sf, "utf8").trim()) : "";
    const names: string[] = (or(Array.isArray(raw) && raw.length > 1 ? raw[1] : null, []) as any[]).filter((s) => typeof s[1] === "string").map((s) => s[1]);
    const seen = new Set<string>();
    const sources: [string, string][] = [];
    for (const s of names) {
      const src = await source(s, group, libs);
      const k = JSON.stringify(src);
      if (!seen.has(k)) seen.add(k), sources.push(src);
    }
    const paper = Object.values(libs).map((x) => paperTitle(names, x)).find(Boolean) ?? null;
    for (const rel of n.audio) {
      if (rel.endsWith(".revoiced.mp3") || rel.includes("/zotero-")) continue; // a revoicing or upload copy beside its original
      let a = join(OUT, rel);
      let md: string;
      const v = join(dirname(a), `${stemOf(a)}.revoiced.mp3`);
      if (existsSync(v)) {
        a = v; // ^v's revoicing replaces it, under its id
        md = v.replace(/\.mp3$/, ".md");
      } else md = await transcript(a); // transcribes one never filed to Zotero
      const stem = stemOf(a).replace(/\.revoiced$/, "");
      const art = arts[stem] ?? [];
      // web artifact: art[15] = [created s, ns], art[10] = [updated s, ns] (observed 2026-11-25)
      const ts = [15, 10].map((i) => (art.length > i && Array.isArray(art[i]) && art[i].length ? art[i][0] : null)).find((x) => x !== null) ?? null;
      const info = await capture(["afinfo", a]).catch(() => "");
      const m = /estimated duration: ([\d.]+)/.exec(info);
      eps.push({
        nb,
        id: stem,
        notebook: n.title || "",
        audio: a,
        title: paper || (art.length > 1 && art[1] ? art[1] : null) || n.title || stem,
        date: new Date((truthy(ts) ? ts : statSync(a).mtimeMs / 1000) * 1000),
        dur: m ? Math.round(parseFloat(m[1]!)) : 0,
        summary,
        sources,
        transcript: md,
      });
    }
  }
  return eps.sort((x, y) => y.date.getTime() - x.date.getTime());
}

/** flock(2) on a file through libc, so a publish here and one from the old Python wait for each other. */
async function lockFile(path: string): Promise<() => void> {
  const fd = openSync(path, "w");
  try {
    const { dlopen, FFIType } = await import("bun:ffi");
    const libc = dlopen("/usr/lib/libSystem.B.dylib", { flock: { args: [FFIType.i32, FFIType.i32], returns: FFIType.i32 } });
    libc.symbols.flock(fd, 2 /* LOCK_EX */);
  } catch {}
  return () => closeSync(fd);
}

/**
 * Write an episode file next to each marked notebook's audio and transcripts in the bucket mirror,
 * drop those of unmarked notebooks, and let the site build the feed from them.
 */
export async function publish(): Promise<void> {
  const cfg = (await config()).publish;
  if (!cfg) throw new Fatal(`publishing needs a [publish] table in ${CONFIG} (nblm --setup)`);
  const unlock = await lockFile(join(HOME, "publish.lock")); // ^s in the TUI can start several runs: one at a time, in order
  try {
    const media = join(expand(cfg.media!), "podcast");
    const cdn = cfg.cdn!.replace(/\/+$/, "") + "/podcast/";
    const eps = await episodes((await load()).group);
    const keep = new Set<string>();
    for (const ep of eps) {
      const { audio: a, id: stem, nb } = ep;
      mkdirSync(join(media, nb), { recursive: true });
      const dst = join(media, nb, basename(a));
      if (!existsSync(dst) || statSync(dst).size !== statSync(a).size) copy2(a, dst);
      const ext = a.slice(a.lastIndexOf(".") + 1);
      const audio = { url: `${cdn}${nb}/${basename(a)}`, size: statSync(a).size, type: ext === "m4a" ? "audio/x-m4a" : MIME[ext] ?? "audio/mpeg" };
      let tr: Record<string, string> | null = null;
      const md = ep.transcript;
      if (md) {
        const pdf = await transcriptPdf(md, ep.title, "Transcript of an " + DISCLAIMER[0]!.toLowerCase() + DISCLAIMER.slice(1));
        copy2(pdf, join(media, nb, `${stem}.transcript.pdf`));
        copy2(md, join(media, nb, `${stem}.transcript.md`));
        const ts = turns(readFileSync(md, "utf8")).map(([speaker, text]) => ({ speaker, text }));
        writeFileSync(join(media, nb, `${stem}.transcript.json`), dumps({ id: stem, turns: ts }, { indent: 1 }));
        tr = Object.fromEntries(["json", "pdf", "md"].map((k) => [k, `${cdn}${nb}/${stem}.transcript.${k}`]));
      }
      const f = join(media, nb, `${stem}.episode.json`);
      keep.add(f);
      const out = {
        id: stem,
        kind: "notebooklm",
        notebook: { id: nb, title: ep.notebook },
        title: ep.title,
        date: ep.date.toISOString().slice(0, 19) + "+00:00",
        duration: ep.dur,
        audio,
        summary: ep.summary.split("\n\n").map((p) => p.trim()).filter(Boolean),
        sources: ep.sources.map(([citation, url]) => ({ citation, url: url || null })),
        transcript: tr,
      };
      writeFileSync(f, dumps(out, { indent: 1, ascii: false }));
    }
    // an unmarked notebook leaves the feed; other producers' files stay
    for (const dir of existsSync(media) ? readdirSync(media, { withFileTypes: true }).filter((e) => e.isDirectory()) : []) {
      for (const name of readdirSync(join(media, dir.name)).filter((x) => x.endsWith(".episode.json"))) {
        const f = join(media, dir.name, name);
        if (!keep.has(f) && readJson(f).kind === "notebooklm") unlinkSync(f);
      }
    }
    const code = await inherit(["mise", "run", "podcast:build"], { cwd: expand(cfg.site ?? ".") });
    if (code) throw new RuntimeErr(`mise run podcast:build exited ${code}`);
    say.line(`published ${eps.length} NotebookLM episodes`);
  } finally {
    unlock();
  }
}

/** shutil.copy2: the bytes and the times. */
function copy2(src: string, dst: string) {
  copyFileSync(src, dst);
  const st = statSync(src);
  utimesSync(dst, st.atime, st.mtime);
}

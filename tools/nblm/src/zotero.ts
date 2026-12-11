/**
 * Zotero: the team group library (and the key owner's own with `personal = true`). Sources uploaded
 * from Zotero are named "<item key> · <author year> · <title>.pdf", so a notebook's sources map back
 * to Zotero items on every sync; audio overviews are filed back as Audio Recordings.
 */
import { createHash } from "node:crypto";
import { existsSync, mkdirSync, mkdtempSync, readFileSync, rmSync, statSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { basename, dirname, join } from "node:path";
import { capture, exec, say } from "tui-kit";
import { OUT, config, load } from "./config";
import { FORM, request, urlencode } from "./google";
import { HttpError, RuntimeErr, norm, parseZoteroRef, pickPdf, plain, turns, type Library, type ZItem } from "./lib";
import { dumps, strftime } from "./py";

/** urllib.parse.quote: like encodeURIComponent, but "/" stays and !'()* are escaped. */
export const quote = (s: string) => encodeURIComponent(s).replaceAll("%2F", "/").replace(/[!'()*]/g, (c) => "%" + c.charCodeAt(0).toString(16).toUpperCase());

const ZAPI = "https://api.zotero.org";
export const DISCLAIMER = "AI-generated NotebookLM audio overview, not a publication.";
const LIBS = join(OUT, "libraries.json"); // item key -> library, for keys fetched from outside the group

export const zkey = async (): Promise<string | undefined> => (await config()).zotero?.key || process.env.ZOTERO_API_KEY || undefined;

export async function zot(method: string, path: string, body?: unknown, data?: Uint8Array | string, headers?: Record<string, string>, raw = false): Promise<any> {
  const key = await zkey();
  if (!key) throw new RuntimeErr("no Zotero key: set [zotero] key in the config or $ZOTERO_API_KEY");
  const h: Record<string, string> = { "Zotero-API-Key": key, "Zotero-API-Version": "3", ...headers };
  if (body !== undefined) {
    data = dumps(body);
    h["Content-Type"] = "application/json";
  } else if (data !== undefined && !Object.keys(h).some((k) => k.toLowerCase() === "content-type")) h["Content-Type"] = "application/x-www-form-urlencoded";
  const url = path.startsWith("https://") ? path : `${ZAPI}${path}`;
  try {
    const r = await request(url, { method, body: data, headers: h, timeout: 120, follow: true });
    const out = new Uint8Array(await r.arrayBuffer());
    if (raw) return out;
    const text = new TextDecoder().decode(out);
    return text ? JSON.parse(text) : null;
  } catch (e) {
    if (e instanceof HttpError) throw new RuntimeErr(`zotero ${method} ${path}: ${e.code} ${e.body.slice(0, 300)}`);
    throw e;
  }
}

// A library is an API path: "/groups/<id>" (the team group) or "/users/<id>" (the key owner's own).

let meP: Promise<{ userID: number; username: string }> | undefined;
/** The key owner: {userID, username, ...}. */
export const me = () => (meP ??= zot("GET", "/keys/current"));

/** The libraries the queue works: the group, then the key owner's own if `personal = true`. */
export async function libraries(): Promise<string[]> {
  const { group } = await load();
  const libs = group ? [`/groups/${group}`] : [];
  return (await config()).zotero?.personal ? [...libs, `/users/${(await me()).userID}`] : libs;
}

const slugs = new Map<string, Promise<string>>();
const zoteroSlug = (group: string) => {
  let p = slugs.get(group);
  if (!p) slugs.set(group, (p = zot("GET", `/groups/${group}`).then((g) => g.data.name.trim().toLowerCase().replace(/[^\p{L}\p{N}_]+/gu, "_"))));
  return p;
};

export async function zoteroUrl(lib: string, key: string): Promise<string> {
  if (lib.startsWith("/users/")) return `https://www.zotero.org/${(await me()).username}/items/${key}/library`;
  const group = lib.slice(lib.lastIndexOf("/") + 1);
  return `https://www.zotero.org/groups/${group}/${await zoteroSlug(group)}/items/${key}/library`;
}

/** (library, 'collections'|'items', key) for a zotero.org or zotero://select link, else null. */
export async function zoteroRef(arg: string, who: () => Promise<{ userID: number }> = me): Promise<[string, "collections" | "items", string] | null> {
  const r = parseZoteroRef(arg);
  if (!r) return null;
  return [r.lib ?? `/users/${(await who()).userID}`, r.kind, r.key];
}

/** The library a notebook source came from: recorded by zoteroPdfs, else the group (older notebooks). */
export async function libOf(key: string): Promise<string> {
  const rec = existsSync(LIBS) ? JSON.parse(readFileSync(LIBS, "utf8")) : {};
  return rec[key] || `/groups/${(await load()).group}`;
}

export async function byLib(keys: string[]): Promise<Record<string, string[]>> {
  const out: Record<string, string[]> = {};
  for (const k of keys) (out[await libOf(k)] ??= []).push(k);
  return out;
}

/** Download the main PDF of each item behind a collection or item link; returns [name, files]. */
export async function zoteroPdfs(g: string, kind: string, key: string, into: string): Promise<[string, string[]]> {
  let items: ZItem[];
  let name: string | null = null;
  if (kind === "items") items = [await zot("GET", `${g}/items/${key}`)];
  else {
    items = [];
    for (let start = 0; ; start += 100) {
      const batch = await zot("GET", `${g}/collections/${key}/items/top?limit=100&start=${start}`);
      if (!batch?.length) break;
      items.push(...batch);
    }
    name = (await zot("GET", `${g}/collections/${key}`)).data.name;
  }
  const files: string[] = [];
  for (const it of items) {
    let d = it.data;
    let pdf: ZItem | null;
    if (d.itemType !== "attachment") pdf = pickPdf(await zot("GET", `${g}/items/${d.key}/children`));
    else {
      pdf = pickPdf([it]); // a single attachment: exactly that one, named after its paper
      d = d.parentItem ? (await zot("GET", `${g}/items/${d.parentItem}`)).data : d;
    }
    name ||= d.title; // item link: the paper's title, also for one of its attachments
    if (!pdf) {
      say.line(`skip (no stored PDF): ${d.key} ${(d.title ?? "").slice(0, 60)}`);
      continue;
    }
    const creators = d.creators?.length ? d.creators : [{}];
    const who = creators[0].lastName || creators[0].name || "Anon";
    const year = /\d{4}/.exec(d.date ?? "")?.[0] ?? "";
    const label = `${d.key} · ${who} ${year} · ${d.title ?? ""}`.replace(/[/\\:*?"<>|]/g, " ").slice(0, 150).trim();
    const f = join(into, `${label}.pdf`);
    writeFileSync(f, await zot("GET", `${g}/items/${pdf.key}/file`, undefined, undefined, undefined, true));
    files.push(f);
    if (g.startsWith("/users/")) {
      mkdirSync(OUT, { recursive: true });
      const rec = existsSync(LIBS) ? JSON.parse(readFileSync(LIBS, "utf8")) : {};
      writeFileSync(LIBS, dumps({ ...rec, [d.key]: g }));
    }
  }
  return [name || key, files];
}

/**
 * Enterprise overviews arrive as ~65 MB WAV; Zotero group storage is a paid quota, so attach a 64 kbit/s
 * AAC copy made with macOS's afconvert. Other formats, or no afconvert: as is.
 */
export async function compact(src: string): Promise<string> {
  const stem = basename(src).replace(/\.[^.]*$/, "");
  const dst = join(dirname(src), `zotero-${stem}.m4a`);
  if (!src.endsWith(".wav") || !Bun.which("afconvert")) return src;
  if (!existsSync(dst)) await capture(["afconvert", "-f", "m4af", "-d", "aac", "-b", "64000", src, dst]);
  return dst;
}

const stemOf = (p: string) => basename(p).replace(/\.[^.]*$/, "");

/** Speaker-labelled Markdown transcript via cappy (OpenRouter), with its provenance frontmatter. */
export async function transcript(a: string): Promise<string> {
  const dst = join(dirname(a), `${stemOf(a)}.transcript.md`);
  if (!existsSync(dst)) {
    const out = await exec(["cappy", "recording", "transcribe", a]);
    if (out.code) throw new RuntimeErr(`cappy transcribe exit ${out.code}: ${out.stderr.trim().slice(-300)}`);
    writeFileSync(dst, out.stdout);
  }
  return dst;
}

const TRANSCRIPT_TYP = `#let d = json("t.json")
#set document(title: d.title)
#set page(paper: "a4", margin: (x: 2.4cm, y: 2.2cm), numbering: "1", number-align: right)
#set text(font: ("Inter", "Helvetica"), size: 10pt, fill: rgb("#1f2328"))
#set par(leading: 0.62em, spacing: 0.9em)
#text(size: 15pt, weight: "semibold", d.title)
#v(-0.4em)
#text(size: 8.5pt, fill: rgb("#6e7781"), d.note)
#line(length: 100%, stroke: 0.4pt + rgb("#d0d7de"))
#for (who, said) in d.turns [
  #grid(columns: (1.4em, 1fr), gutter: 0.6em,
    text(size: 8.5pt, weight: "semibold", fill: rgb("#6e7781"), who), said)
]
`;

/** The Markdown transcript as a plain A4 PDF (Inter, speaker gutter) that Zotero's reader opens; needs typst. */
export async function transcriptPdf(md: string, title: string, note: string): Promise<string> {
  const dst = md.replace(/\.[^./]*$/, ".pdf");
  if (!existsSync(dst) || statSync(dst).mtimeMs < statSync(md).mtimeMs) {
    const t = mkdtempSync(join(tmpdir(), "nblm-typ-"));
    try {
      writeFileSync(join(t, "t.json"), dumps({ title, note, turns: turns(readFileSync(md, "utf8")) }));
      writeFileSync(join(t, "t.typ"), TRANSCRIPT_TYP);
      await capture(["typst", "compile", "t.typ", dst], { cwd: t });
    } finally {
      rmSync(t, { recursive: true, force: true });
    }
  }
  return dst;
}

/**
 * Attach the file `make()` returns under `parent` unless a child with this filename already holds a
 * file (then `make` is not called); a child left without one by an interrupted run is reused.
 */
async function upload(g: string, parent: string, title: string, make: () => Promise<string>, fname: string, ctype: string): Promise<string> {
  const kids: Record<string, any> = {};
  for (const c of await zot("GET", `${g}/items/${parent}/children`)) kids[c.data.filename] = c.data;
  const k = kids[fname];
  if (k?.md5) return k.key;
  const f = await make();
  let ak: string | undefined = k?.key;
  if (!ak) {
    const att = { itemType: "attachment", parentItem: parent, linkMode: "imported_file", title };
    const r = await zot("POST", `${g}/items`, [{ ...att, contentType: ctype, filename: fname, tags: [] }]);
    ak = r.success?.["0"];
    if (!ak) throw new RuntimeErr(`create attachment: ${JSON.stringify(r.failed)}`);
  }
  const data = new Uint8Array(readFileSync(f));
  const form = { "Content-Type": FORM.split(";")[0]!, "If-None-Match": "*" };
  const md5 = createHash("md5").update(data).digest("hex"); // Zotero asks for md5
  const meta = { md5, filename: fname, filesize: String(data.length), mtime: String(Math.floor(statSync(f).mtimeMs)) };
  const auth = await zot("POST", `${g}/items/${ak}/file`, undefined, urlencode(meta), form);
  if (!auth.exists) {
    const up = Buffer.concat([Buffer.from(auth.prefix), data, Buffer.from(auth.suffix)]);
    await request(auth.url, { body: new Uint8Array(up), headers: { "Content-Type": auth.contentType }, timeout: 600, follow: true });
    await zot("POST", `${g}/items/${ak}/file`, undefined, `upload=${auth.uploadKey}`, form, true);
  }
  return ak!;
}

/** Add `other` to `key`'s Related list; callers relate both ways (Zotero shows a relation only from the side that holds it). */
async function relate(g: string, key: string, other: string): Promise<void> {
  const item = await zot("GET", `${g}/items/${key}`);
  const rel = { ...(item.data.relations ?? {}) };
  let cur = rel["dc:relation"] ?? [];
  cur = typeof cur === "string" ? [cur] : cur;
  const uri = `http://zotero.org${g}/items/${other}`;
  if (cur.includes(uri)) return;
  rel["dc:relation"] = [...cur, uri];
  await zot("PATCH", `${g}/items/${key}`, { relations: rel }, undefined, { "If-Unmodified-Since-Version": String(item.version) }, true);
}

/**
 * File each audio overview as its own Zotero item: an "Audio Recording" whose URL is the notebook,
 * holding the audio and its transcript, Related both ways to every paper the notebook used.
 * zotero.json maps audio file -> recording key, and a recording is marked complete only once every
 * step landed, so an interrupted run resumes instead of duplicating.
 */
export async function writeback(lib: string, keys: string[], audio: string[], names: Record<string, string>, d: string, nbUrl: string, label: string, summary = ""): Promise<void> {
  if (!keys.length || !audio.length) return;
  if (!Bun.which("cappy")) throw new RuntimeErr("cappy is not installed; it writes the transcripts (see the cappy skill)");
  const doneF = join(d, "zotero.json");
  const done: Record<string, { key: string; complete?: boolean }> = existsSync(doneF) ? JSON.parse(readFileSync(doneF, "utf8")) : {};
  const g = lib;
  for (const src of audio) {
    const name = basename(src);
    const rec = done[name];
    if (rec?.complete) continue;
    const title = names[stemOf(src)] || stemOf(src);
    const a = await compact(src);
    let rk = rec?.key;
    if (!rk) {
      // zotero.json may be gone: ask Zotero too
      const same: any[] = await zot("GET", `${g}/items?itemType=audioRecording&qmode=titleCreatorYear&q=${quote(title)}&limit=100`);
      rk = same.find((i) => i.data.url === nbUrl && i.data.title === title)?.key;
    }
    if (!rk) {
      const item = {
        itemType: "audioRecording",
        title,
        creators: [{ creatorType: "performer", name: "NotebookLM" }], // performer: audioRecording's primary role
        abstractNote: [DISCLAIMER, plain(summary)].filter(Boolean).join("\n\n"),
        audioRecordingFormat: a.slice(a.lastIndexOf(".") + 1),
        label,
        date: strftime("%Y-%m-%d", new Date(statSync(src).mtimeMs)),
        url: nbUrl,
        tags: [],
      };
      const r = await zot("POST", `${g}/items`, [item]);
      rk = r.success?.["0"];
      if (!rk) throw new RuntimeErr(`create recording: ${JSON.stringify(r.failed)}`);
      done[name] = { key: rk };
      writeFileSync(doneF, dumps(done, { indent: 1 }));
    }
    const stem = title.replace(/[^\p{L}\p{N}_]+/gu, "_").replace(/^_+|_+$/g, "").slice(0, 100);
    const ext = a.slice(a.lastIndexOf("."));
    const ctype = ({ ".m4a": "audio/x-m4a", ".wav": "audio/wav", ".mp3": "audio/mpeg" } as Record<string, string>)[ext] ?? "audio/mpeg";
    await upload(g, rk, "Audio", async () => a, stem + ext, ctype);
    const note = `Transcript of an AI-generated NotebookLM audio overview, not a publication. Sources: ${keys.join(", ")}`;
    await upload(g, rk, "Transcript", async () => transcriptPdf(await transcript(a), title, note), stem + ".pdf", "application/pdf");
    for (const k of keys) {
      await relate(g, rk, k);
      await relate(g, k, rk);
    }
    done[name] = { key: rk, complete: true };
    writeFileSync(doneF, dumps(done, { indent: 1 }));
    say.line(`  zotero: filed “${title}” as ${rk}, related to ${keys.join(", ")}`);
  }
}

export async function retag(g: string, key: string, old: string, neu: string): Promise<void> {
  const item = await zot("GET", `${g}/items/${key}`);
  const tags = [...item.data.tags.filter((t: any) => t.tag !== old), { tag: neu }];
  await zot("PATCH", `${g}/items/${key}`, { tags }, undefined, { "If-Unmodified-Since-Version": String(item.version) }, true);
}

/** Whether the paper behind `key` (an item or one of its attachments) is Related to an audio recording. */
export async function filed(g: string, key: string): Promise<boolean> {
  let d = (await zot("GET", `${g}/items/${key}`)).data;
  if (d.parentItem) d = (await zot("GET", `${g}/items/${d.parentItem}`)).data;
  const rel = d.relations?.["dc:relation"] ?? [];
  const keys = (typeof rel === "string" ? [rel] : rel).filter((u: string) => u.includes(`${g}/items/`)).map((u: string) => u.slice(u.lastIndexOf("/") + 1));
  if (!keys.length) return false;
  const items: any[] = await zot("GET", `${g}/items?itemKey=${keys.slice(0, 50).join(",")}`);
  return items.some((i) => i.data.itemType === "audioRecording");
}

export async function markDone(g: string, key: string): Promise<void> {
  const item = await zot("GET", `${g}/items/${key}`);
  const tags = item.data.tags.filter((t: any) => !["nblm", "nblm:pending", "nblm:done"].includes(t.tag));
  await zot("PATCH", `${g}/items/${key}`, { tags: [...tags, { tag: "nblm:done" }] }, undefined, { "If-Unmodified-Since-Version": String(item.version) }, true);
}

/** (top item key -> data, normalized title or attachment filename -> top item key), read-only. */
export async function zoteroLibrary(lib: string): Promise<Library> {
  const every = async (path: string) => {
    const out: any[] = [];
    for (;;) {
      const page = await zot("GET", `${lib}/${path}&limit=100&start=${out.length}`);
      if (!page?.length) return out;
      out.push(...page);
    }
  };
  const top: Record<string, Record<string, any>> = {};
  for (const i of await every("items/top?")) if (i.data.itemType !== "audioRecording") top[i.key] = i.data;
  const by: Record<string, string> = {};
  for (const [k, d] of Object.entries(top)) by[norm(d.title ?? "")] = k;
  for (const a of await every("items?itemType=attachment")) {
    const d = a.data;
    if (d.parentItem in top && d.filename) by[norm(d.filename)] = d.parentItem;
  }
  delete by[""];
  return [top, by];
}

/**
 * nblm's pure logic: no network, no config, so the tests can hold it to its old behaviour.
 */
import { repr, strftime, fromIso } from "./py";

// ── errors ───────────────────────────────────────────────────────────────────

/** What Python raised as RuntimeError: an expected failure, caught where the old code caught it. */
export class RuntimeErr extends Error {}

/** A 429 that outlasted the retries: the account stops for this sync instead of pressing on. */
export class Throttled extends Error {}

/** The account's daily Audio Overview limit: the queue moves on to the next account. */
export class AudioLimit extends RuntimeErr {}

/** A non-2xx answer (urllib's HTTPError). */
export class HttpError extends Error {
  constructor(readonly code: number, readonly url: string, readonly headers: Headers, readonly body: string) {
    super(`HTTP Error ${code}`);
  }
}

export const UI_ERRORS: Record<number, string> = { 2: "daily Audio Overview limit" }; // UserDisplayableError codes

/** The exception for a failed batchexecute call; detail is e[5]: [code, _, [[ErrorInfo type, [reason]]]]. */
export function rpcError(rpcid: string, detail: unknown): RuntimeErr {
  const text = repr(detail);
  const m = /UserDisplayableError', \[\[None, \[\[(\d+)\]\]/.exec(text);
  if (m) {
    const code = parseInt(m[1]!, 10);
    const why = UI_ERRORS[code] ?? `UserDisplayableError ${code}`;
    return new (code === 2 ? AudioLimit : RuntimeErr)(`${rpcid}: ${why}`);
  }
  const reasons = [...text.matchAll(/'([A-Z_]{4,})'/g)].map((x) => x[1]!);
  return new RuntimeErr(`${rpcid}: ${(reasons.length ? reasons : [text.slice(0, 200)]).join(", ")}`);
}

export const BACKOFF = [5, 10]; // seconds before each retry of a 429

/** send() again after each backoff on a 429; Throttled once they run out. */
export async function patient<T>(send: () => Promise<T>, backoff: number[] = BACKOFF): Promise<T> {
  for (const wait of [...backoff, null]) {
    try {
      return await send();
    } catch (e) {
      if (!(e instanceof HttpError) || e.code !== 429) throw e;
      if (wait === null) throw new Throttled(`429 from ${new URL(e.url).hostname}`);
      await Bun.sleep(wait * 1000);
    }
  }
  throw new Error("unreachable");
}

/** fn over items, `width` at once; Throttled stops starting new ones and propagates. */
export async function each<T>(fn: (item: T) => Promise<void>, items: T[], width = 8): Promise<void> {
  let next = 0;
  let stop: Throttled | undefined;
  const worker = async () => {
    while (!stop && next < items.length) {
      const item = items[next++]!;
      try {
        await fn(item);
      } catch (e) {
        if (e instanceof Throttled) stop ??= e;
        else throw e;
      }
    }
  };
  await Promise.all(Array.from({ length: Math.min(width, items.length) }, worker));
  if (stop) throw stop;
}

// ── text ─────────────────────────────────────────────────────────────────────

const W = "[\\p{L}\\p{N}_]"; // Python's Unicode \w

/** Markdown headings, bold (two stars or underscores) and em (one star) to plain text; Zotero abstracts are plain. */
export function plain(md: string): string {
  let s = md.replace(/^#{1,6}\s+/gm, "");
  s = s.replace(/(\*\*|__)(.+?)\1/g, "$2");
  return s.replace(new RegExp(`(?<![*${W.slice(1, -1)}])\\*(?![\\s*])(.+?)(?<![\\s*])\\*(?![*${W.slice(1, -1)}])`, "gu"), "$1");
}

/** [speaker, line] pairs of a cappy transcript, frontmatter and mario comments dropped. */
export function turns(md: string): [string, string][] {
  const body = md.replace(/^---\n[\s\S]*?\n---\n|<!--[\s\S]*?-->/g, "");
  return [...body.matchAll(new RegExp(`^(${W}{1,3}): (.+)$`, "gmu"))].map((m) => [m[1]!, m[2]!]);
}

// ── the audio ledger ─────────────────────────────────────────────────────────

export type Ledger = Record<string, { started?: string[]; limited?: string }>;
export const DAY = 24 * 3600 * 1000; // assumed rolling window: Google does not say when the limit lifts

/** When an account at its limit is expected to take audio again: DAY after the hit; null if not limited. */
export const freeAt = (a: { limited?: string }): Date | null => (a.limited ? new Date(fromIso(a.limited).getTime() + DAY) : null);

/** One line per ledgered account: audio started in the last DAY, and its limit state. */
export function limitLines(d: Ledger, now = new Date()): string[] {
  return Object.keys(d).sort().map((email) => {
    const a = d[email]!;
    const n = (a.started ?? []).filter((t) => now.getTime() - fromIso(t).getTime() < DAY).length;
    const free = freeAt(a);
    const state = free && free > now
      ? `limit hit ${strftime("%a %H:%M", new Date(free.getTime() - DAY))}, est. free ${strftime("%a %H:%M", free)}`
      : "available";
    return `${email.padEnd(32)} ${String(n).padStart(2)} audio in 24 h   ${state}`;
  });
}

// ── zotero ───────────────────────────────────────────────────────────────────

export const ZKEY = /^([A-Z0-9]{8})(?: · |  )/; // NotebookLM drops the "·" from upload names

export type ZItem = { key: string; data: Record<string, any>; links?: Record<string, any>; version?: number };

/** The stored PDF to upload: the largest unless it is over `cap` and a smaller one exists. Ties: first. */
export function pickPdf(kids: ZItem[], cap = 50_000_000): ZItem | null {
  const pdfs = kids.filter((c) => c.data.contentType === "application/pdf" && ["imported_file", "imported_url"].includes(c.data.linkMode));
  const size = (c: ZItem): number => c.links?.enclosure?.length || 0;
  const pool = pdfs.filter((c) => size(c) <= cap);
  let best: ZItem | null = null;
  for (const c of pool.length ? pool : pdfs) if (!best || size(c) > size(best)) best = c;
  return best;
}

/**
 * A zotero.org or zotero://select link as (library, kind, key); a link without groups/<id> is the
 * key owner's own library, `{ personal: true }` until main resolves the user id.
 */
export function parseZoteroRef(arg: string): { lib: string | null; kind: "collections" | "items"; key: string } | null {
  if (!(arg.includes("zotero.org") || arg.startsWith("zotero://"))) return null;
  let m = /groups\/(\d+)\/(?:[^/]+\/)?(collections|items)\/([A-Z0-9]{8})/.exec(arg);
  if (m) return { lib: `/groups/${m[1]}`, kind: m[2] as "items", key: m[3]! };
  m = /(?:zotero\.org\/[^/]+|select\/library)\/(collections|items)\/([A-Z0-9]{8})/.exec(arg);
  if (m) return { lib: null, kind: m[1] as "items", key: m[2]! };
  return null;
}

const EXT = /\.(pdf|md|epub|txt|docx?)$/i;

/** Lowercase alphanumerics of a name, without extension or a browser's " (1)" copy suffix. */
export const norm = (s: string) => s.toLowerCase().replace(EXT, "").replace(/ \(\d+\)$/, "").replace(/[^a-z0-9]/g, "");

/** (top item key -> data, normalized title or attachment filename -> top item key) */
export type Library = [Record<string, Record<string, any>>, Record<string, string>];

/** The top item a notebook source was made from: its key prefix, title or attachment filename. */
export function match(name: string, lib: Library): string | null {
  const [top, by] = lib;
  const t = /^.+? - \d{4} - (.+)/.exec(name);
  const title = t ? t[1]! : "";
  const z = ZKEY.exec(name);
  const k = z ? z[1]! : by[norm(name)] || by[norm(title)];
  return k && k in top ? k : null;
}

/** The Zotero title of the paper a one-source notebook was made from. */
export function paperTitle(names: string[], lib: Library): string | null {
  const k = names.length === 1 ? match(names[0]!, lib) : null;
  return k ? lib[0][k]!.title || null : null;
}

/** Authors (Year). Title. Venue. */
export function cite(d: Record<string, any>): string {
  const creators: any[] = d.creators ?? [];
  const authors = creators.filter((c) => c.creatorType === "author");
  const names = (authors.length ? authors : creators).map((c) => c.lastName || c.name || "");
  const who = names.length > 2 ? `${names[0]} et al.` : names.join(" & ");
  const year = /\d{4}/.exec(d.date ?? "")?.[0] ?? "n.d.";
  const venue = ["publicationTitle", "bookTitle", "proceedingsTitle", "websiteTitle", "publisher", "university"].map((f) => d[f]).find(Boolean) ?? "";
  return [`${who} (${year}).`.trim(), (d.title ?? "").replace(/\.+$/, "") + ".", venue && venue + "."].filter(Boolean).join(" ");
}

/** A source name cleaned for a citation list when it is no paper in any library. */
export function cleanSource(name: string): [string, string] {
  const n = name.split(" -- ")[0]!; // shadow-library names: "Title -- Authors -- ... -- md5 -- archive"
  const clean = n.replace(ZKEY, "").replace(/^#+\s*|\*/g, "").replace(EXT, "").replaceAll("_", " ").trim();
  return [clean, n.startsWith("https://") ? n : ""];
}

// ── index ────────────────────────────────────────────────────────────────────

export type Row = {
  id: string;
  title: string | null;
  accounts: string[];
  backend: "web" | "enterprise";
  sources: number;
  audio: string[];
  url: string;
  zotero?: { key: string; url: string }[];
  created?: number;
};

/**
 * Carry over the last index's rows of accounts that did not sync this time (signed out, expired
 * licence), so one failed account does not empty the TUI; a synced account's deleted notebooks drop.
 */
export function keepUnsynced(index: Record<string, Row>, synced: Set<string>, old: Row[]): void {
  for (const r of old) {
    if (!(r.id in index) && !r.accounts.some((a) => synced.has(`${r.backend}\t${a}`))) index[r.id] = r;
  }
}

/** shlex.split for the pasted paths of ^n: quotes and backslashes, nothing else. */
export function shlexSplit(s: string): string[] {
  const out: string[] = [];
  let cur = "";
  let has = false;
  let q: '"' | "'" | null = null;
  for (let i = 0; i < s.length; i++) {
    const c = s[i]!;
    if (q === "'") {
      if (c === "'") q = null;
      else cur += c;
    } else if (q === '"') {
      if (c === '"') q = null;
      else if (c === "\\" && i + 1 < s.length && '"\\$`\n'.includes(s[i + 1]!)) cur += s[++i];
      else cur += c;
    } else if (c === "'" || c === '"') {
      q = c;
      has = true;
    } else if (c === "\\" && i + 1 < s.length) {
      cur += s[++i];
      has = true;
    } else if (/\s/.test(c)) {
      if (cur || has) out.push(cur);
      cur = "";
      has = false;
    } else cur += c;
  }
  if (q) throw new Error("No closing quotation");
  if (cur || has) out.push(cur);
  return out;
}

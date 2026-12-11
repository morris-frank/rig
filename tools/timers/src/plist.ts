/**
 * XML property lists, read and written the way Python's plistlib does (keys sorted on write, tab
 * indents, <real> kept apart from <integer>), so a plist edited here diffs the same as one edited
 * by the old script. Binary plists are read through `plutil -convert xml1`.
 */
import { readFileSync } from "node:fs";
import { Real } from "./py";

/** A <date>, kept as its ISO text. */
export class PDate {
  constructor(readonly iso: string) {}
}
/** A <data> blob, kept as bytes. */
export class PData {
  constructor(readonly bytes: Uint8Array) {}
}

export type PValue = string | number | boolean | Real | PDate | PData | PValue[] | PDict;
export type PDict = { [key: string]: PValue };

// ── reading ──────────────────────────────────────────────────────────────────

const ENTITIES: Record<string, string> = { amp: "&", lt: "<", gt: ">", quot: '"', apos: "'" };
const unescape = (s: string) =>
  s.replace(/&(#x[0-9a-fA-F]+|#\d+|\w+);/g, (m, e: string) =>
    e[0] === "#" ? String.fromCodePoint(e[1] === "x" ? parseInt(e.slice(2), 16) : parseInt(e.slice(1), 10)) : ENTITIES[e] ?? m,
  );

type Tok = { kind: "open" | "close" | "empty"; name: string } | { kind: "text"; text: string };

function tokens(xml: string): Tok[] {
  const out: Tok[] = [];
  const re = /<!\[CDATA\[([\s\S]*?)\]\]>|<!--[\s\S]*?-->|<\?[\s\S]*?\?>|<!DOCTYPE[^>]*>|<(\/?)([A-Za-z_][\w.-]*)[^>]*?(\/?)>|([^<]+)/g;
  for (let m: RegExpExecArray | null; (m = re.exec(xml)); ) {
    if (m[1] !== undefined) out.push({ kind: "text", text: m[1] });
    else if (m[3] !== undefined) out.push({ kind: m[2] ? "close" : m[4] ? "empty" : "open", name: m[3] });
    else if (m[5] !== undefined) out.push({ kind: "text", text: unescape(m[5]) });
  }
  return out;
}

export function parseXml(xml: string): PValue {
  const toks = tokens(xml);
  let i = 0;
  const skipSpace = () => {
    while (i < toks.length && toks[i]!.kind === "text" && !(toks[i] as { text: string }).text.trim()) i++;
  };
  const textUntil = (name: string) => {
    let s = "";
    while (i < toks.length) {
      const t = toks[i++]!;
      if (t.kind === "text") s += t.text;
      else if (t.kind === "close" && t.name === name) return s;
      else throw new Error(`unexpected <${t.name}> in <${name}>`);
    }
    throw new Error(`unclosed <${name}>`);
  };
  const value = (): PValue => {
    skipSpace();
    const t = toks[i++];
    if (!t || t.kind === "text" || t.kind === "close") throw new Error("malformed plist");
    const empty = t.kind === "empty";
    switch (t.name) {
      case "dict": {
        const d: PDict = {};
        if (empty) return d;
        for (;;) {
          skipSpace();
          const k = toks[i];
          if (k?.kind === "close" && k.name === "dict") return i++, d;
          if (k?.kind === "empty" && k.name === "key") {
            i++;
            d[""] = value();
            continue;
          }
          if (k?.kind !== "open" || k.name !== "key") throw new Error("expected <key>");
          i++;
          const key = textUntil("key");
          d[key] = value();
        }
      }
      case "array": {
        const a: PValue[] = [];
        if (empty) return a;
        for (;;) {
          skipSpace();
          const k = toks[i];
          if (k?.kind === "close" && k.name === "array") return i++, a;
          a.push(value());
        }
      }
      case "string":
        return empty ? "" : textUntil("string");
      case "integer": {
        const s = (empty ? "" : textUntil("integer")).trim();
        return s.startsWith("0x") || s.startsWith("0X") ? parseInt(s, 16) : parseInt(s, 10);
      }
      case "real":
        return new Real(parseFloat(empty ? "" : textUntil("real")));
      case "true":
        if (!empty) textUntil("true");
        return true;
      case "false":
        if (!empty) textUntil("false");
        return false;
      case "date":
        return new PDate((empty ? "" : textUntil("date")).trim());
      case "data":
        return new PData(Buffer.from((empty ? "" : textUntil("data")).replace(/\s+/g, ""), "base64"));
      case "plist":
      case "xml": {
        const v = value();
        skipSpace();
        if (!empty && toks[i]?.kind === "close") i++;
        return v;
      }
      default:
        throw new Error(`unknown plist element <${t.name}>`);
    }
  };
  return value();
}

/** Read a plist file (XML, or binary via plutil); throws on anything unreadable. */
export function readPlist(path: string): PValue {
  const raw = readFileSync(path);
  if (raw.subarray(0, 6).toString("latin1") === "bplist") {
    const p = Bun.spawnSync(["plutil", "-convert", "xml1", "-o", "-", path], { stdin: "ignore" });
    if (p.exitCode !== 0) throw new Error(`plutil could not read ${path}`);
    return parseXml(p.stdout.toString());
  }
  return parseXml(raw.toString("utf8"));
}

export const isDict = (v: unknown): v is PDict =>
  typeof v === "object" && v !== null && !Array.isArray(v) && !(v instanceof Real) && !(v instanceof PDate) && !(v instanceof PData);

// ── writing (plistlib.dumps, sort_keys=True) ─────────────────────────────────

const esc = (s: string) => {
  if (/[\x00-\x08\x0b\x0c\x0e-\x1f]/.test(s)) throw new Error("strings can't contain control characters; use bytes instead");
  return s.replaceAll("\r\n", "\n").replaceAll("\r", "\n").replaceAll("&", "&amp;").replaceAll("<", "&lt;").replaceAll(">", "&gt;");
};

const pyRepr = (n: number) => (Number.isInteger(n) && Math.abs(n) < 1e16 ? `${n}.0` : String(n));

function write(v: PValue, level: number, out: string[]) {
  const ind = "\t".repeat(level);
  const line = (s: string) => out.push(ind + s);
  if (typeof v === "string") line(`<string>${esc(v)}</string>`);
  else if (v === true) line("<true/>");
  else if (v === false) line("<false/>");
  else if (typeof v === "number") line(`<integer>${v}</integer>`);
  else if (v instanceof Real) line(`<real>${pyRepr(v.value)}</real>`);
  else if (v instanceof PDate) line(`<date>${esc(v.iso)}</date>`);
  else if (v instanceof PData) {
    line("<data>");
    const width = Math.max(16, 76 - 8 * Math.max(0, level - 1));
    const per = Math.floor(width / 4) * 3;
    for (let o = 0; o < v.bytes.length; o += per) out.push("\t".repeat(Math.max(0, level - 1)) + Buffer.from(v.bytes.subarray(o, o + per)).toString("base64"));
    line("</data>");
  } else if (Array.isArray(v)) {
    if (!v.length) return line("<array/>");
    line("<array>");
    for (const x of v) write(x, level + 1, out);
    line("</array>");
  } else {
    const keys = Object.keys(v).sort();
    if (!keys.length) return line("<dict/>");
    line("<dict>");
    for (const k of keys) {
      out.push("\t".repeat(level + 1) + `<key>${esc(k)}</key>`);
      write(v[k]!, level + 1, out);
    }
    line("</dict>");
  }
}

export function dumpPlist(v: PValue): string {
  const out = [
    '<?xml version="1.0" encoding="UTF-8"?>',
    '<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">',
    '<plist version="1.0">',
  ];
  write(v, 0, out);
  out.push("</plist>");
  return out.join("\n") + "\n";
}

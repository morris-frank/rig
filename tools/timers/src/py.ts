/**
 * The few Python standard-library behaviours timers' output depends on, ported exactly so the
 * plain output (`--rows`, `--preview`) and the label cache stay byte-identical to the old script:
 * shlex quote/join/split, json.dumps, str.split(None, n) and str.splitlines.
 */

// ── shlex ────────────────────────────────────────────────────────────────────

/** shlex.quote */
export function quote(s: string): string {
  if (!s) return "''";
  if (!/[^\w@%+=:,./-]/.test(s)) return s;
  return "'" + s.replaceAll("'", `'"'"'`) + "'";
}

/** shlex.join */
export const join = (args: string[]) => args.map(quote).join(" ");

/** shlex.split (posix mode, no comments); throws "No closing quotation" like Python. */
export function split(s: string): string[] {
  const out: string[] = [];
  let cur = "";
  let inWord = false;
  let quoteCh: "'" | '"' | null = null;
  for (let i = 0; i < s.length; i++) {
    const ch = s[i]!;
    if (quoteCh === "'") {
      if (ch === "'") quoteCh = null;
      else cur += ch;
    } else if (quoteCh === '"') {
      if (ch === '"') quoteCh = null;
      else if (ch === "\\" && i + 1 < s.length) {
        const next = s[i + 1]!;
        if (next === '"' || next === "\\") {
          cur += next;
          i++;
        } else cur += ch;
      } else cur += ch;
    } else if (/\s/.test(ch)) {
      if (inWord) out.push(cur);
      cur = "";
      inWord = false;
    } else if (ch === "'" || ch === '"') {
      quoteCh = ch;
      inWord = true;
    } else if (ch === "\\") {
      if (i + 1 >= s.length) throw new Error("No escaped character");
      cur += s[++i];
      inWord = true;
    } else {
      cur += ch;
      inWord = true;
    }
  }
  if (quoteCh) throw new Error("No closing quotation");
  if (inWord) out.push(cur);
  return out;
}

// ── str ──────────────────────────────────────────────────────────────────────

/** str.splitlines(): every Unicode line boundary, no trailing empty line. */
export function splitlines(s: string): string[] {
  const parts = s.split(/\r\n|[\n\r\v\f\x1c\x1d\x1e\x85\u2028\u2029]/);
  if (parts[parts.length - 1] === "") parts.pop();
  return parts;
}

const WS = /[\s\x1c-\x1f\x85]/;

/** str.split(None, maxsplit): runs of whitespace separate; the remainder keeps its inner spacing. */
export function pysplit(s: string, maxsplit = -1): string[] {
  const out: string[] = [];
  let i = 0;
  const n = s.length;
  while (i < n) {
    while (i < n && WS.test(s[i]!)) i++;
    if (i >= n) break;
    if (maxsplit >= 0 && out.length === maxsplit) {
      let end = n;
      while (end > i && WS.test(s[end - 1]!)) end--;
      out.push(s.slice(i, end));
      break;
    }
    let j = i;
    while (j < n && !WS.test(s[j]!)) j++;
    out.push(s.slice(i, j));
    i = j;
  }
  return out;
}

/** Python's basename for Path(a).name: trailing slashes do not count. */
export const pathName = (p: string) => p.replace(/\/+$/, "").split("/").pop() ?? "";

// ── json.dumps ───────────────────────────────────────────────────────────────

/** A plist <real>: kept apart from <integer> so it round-trips and prints as Python prints a float. */
export class Real {
  constructor(readonly value: number) {}
}

const pyFloat = (n: number) => {
  if (Number.isNaN(n)) return "NaN";
  if (!Number.isFinite(n)) return n > 0 ? "Infinity" : "-Infinity";
  if (Number.isInteger(n) && Math.abs(n) < 1e16) return `${n}.0`;
  return String(n).replace(/e([+-])(\d)$/, "e$10$2");
};

const escapeString = (s: string) =>
  '"' +
  s.replace(/[\\"\x00-\x1f\x7f-￿]/g, (c) => {
    const map: Record<string, string> = { "\\": "\\\\", '"': '\\"', "\n": "\\n", "\r": "\\r", "\t": "\\t", "\b": "\\b", "\f": "\\f" };
    return map[c] ?? "\\u" + c.charCodeAt(0).toString(16).padStart(4, "0");
  }) +
  '"';

/** json.dumps(value) with Python's defaults (", " and ": ", ensure_ascii), or indent=N. */
export function dumps(value: unknown, indent?: number, level = 0): string {
  if (value === null || value === undefined) return "null";
  if (value === true) return "true";
  if (value === false) return "false";
  if (value instanceof Real) return pyFloat(value.value);
  if (typeof value === "number") return Number.isInteger(value) ? String(value) : pyFloat(value);
  if (typeof value === "string") return escapeString(value);
  const nl = indent === undefined ? "" : "\n" + " ".repeat(indent * (level + 1));
  const close = indent === undefined ? "" : "\n" + " ".repeat(indent * level);
  const sep = indent === undefined ? ", " : ",";
  if (Array.isArray(value)) {
    if (!value.length) return "[]";
    return "[" + value.map((v) => nl + dumps(v, indent, level + 1)).join(sep) + close + "]";
  }
  if (typeof value === "object") {
    const entries = Object.entries(value as Record<string, unknown>);
    if (!entries.length) return "{}";
    return "{" + entries.map(([k, v]) => nl + escapeString(k) + ": " + dumps(v, indent, level + 1)).join(sep) + close + "}";
  }
  return escapeString(String(value));
}

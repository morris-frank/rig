/**
 * The few Python semantics the old nblm.py leaned on and the data on disk still carries: truthiness
 * (an empty list is false), json.dumps' exact text (files the old and new versions share must not
 * churn), str()/repr() of a parsed payload (error matching reads it) and strftime.
 */

/** Python truthiness: None, False, 0, "", [] and {} are false. */
export const truthy = (v: unknown): boolean =>
  !(v === null || v === undefined || v === false || v === 0 || v === "" ||
    (Array.isArray(v) && v.length === 0) ||
    (typeof v === "object" && !Array.isArray(v) && Object.keys(v as object).length === 0));

/** Python's `a or b`. */
export const or = <A, B>(a: A, b: B): A | B => (truthy(a) ? a : b);

const asciiEscape = (s: string) => s.replace(/[\u0080-￿]/g, (c) => "\\u" + c.charCodeAt(0).toString(16).padStart(4, "0"));

/**
 * json.dumps(v, indent=…, ensure_ascii=…): Python's separators (", " and ": " inline, "," and ": "
 * indented) and its escaping, so a file written here is byte-identical to the old one.
 */
export function dumps(v: unknown, opts: { indent?: number; ascii?: boolean } = {}): string {
  const ascii = opts.ascii ?? true;
  const ind = opts.indent;
  const go = (x: unknown, depth: number): string => {
    if (x === null || x === undefined) return "null";
    if (x === true) return "true";
    if (x === false) return "false";
    if (typeof x === "number") return Number.isFinite(x) ? String(x) : x > 0 ? "Infinity" : x < 0 ? "-Infinity" : "NaN";
    if (typeof x === "string") return ascii ? asciiEscape(JSON.stringify(x)) : JSON.stringify(x);
    const nl = ind === undefined ? "" : "\n" + " ".repeat(ind * (depth + 1));
    const end = ind === undefined ? "" : "\n" + " ".repeat(ind * depth);
    const sep = ind === undefined ? ", " : ",";
    if (Array.isArray(x)) {
      if (!x.length) return "[]";
      return "[" + x.map((y) => nl + go(y, depth + 1)).join(sep) + end + "]";
    }
    const entries = Object.entries(x as object).filter(([, y]) => y !== undefined);
    if (!entries.length) return "{}";
    return "{" + entries.map(([k, y]) => nl + go(k, depth + 1) + ": " + go(y, depth + 1)).join(sep) + end + "}";
  };
  return go(v, 0);
}

function reprStr(s: string): string {
  const q = s.includes("'") && !s.includes('"') ? '"' : "'";
  let out = "";
  for (const ch of s) {
    const c = ch.codePointAt(0)!;
    if (ch === "\\") out += "\\\\";
    else if (ch === q) out += "\\" + q;
    else if (ch === "\n") out += "\\n";
    else if (ch === "\r") out += "\\r";
    else if (ch === "\t") out += "\\t";
    else if (c < 0x20 || c === 0x7f) out += "\\x" + c.toString(16).padStart(2, "0");
    else out += ch;
  }
  return q + out + q;
}

/** repr() of a JSON value as Python shows it: ['a', None, [1, True]]. */
export function repr(v: unknown): string {
  if (v === null || v === undefined) return "None";
  if (v === true) return "True";
  if (v === false) return "False";
  if (typeof v === "number") return String(v);
  if (typeof v === "string") return reprStr(v);
  if (Array.isArray(v)) return "[" + v.map(repr).join(", ") + "]";
  return "{" + Object.entries(v as object).map(([k, x]) => `${reprStr(k)}: ${repr(x)}`).join(", ") + "}";
}

/** str(): strings as themselves, None as "None", the rest as repr. */
export const str = (v: unknown): string => (typeof v === "string" ? v : repr(v));

const DAYS = ["Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun"];
const MONTHS = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"];
const p2 = (n: number) => String(n).padStart(2, "0");

/** strftime in local time for the codes nblm uses: %Y %m %d %-d %H %M %S %a %b. */
export function strftime(fmt: string, d: Date): string {
  return fmt.replace(/%(-?)([YmdHMSab])/g, (_m, dash: string, c: string) => {
    switch (c) {
      case "Y": return String(d.getFullYear());
      case "m": return p2(d.getMonth() + 1);
      case "d": return dash ? String(d.getDate()) : p2(d.getDate());
      case "H": return p2(d.getHours());
      case "M": return p2(d.getMinutes());
      case "S": return p2(d.getSeconds());
      case "a": return DAYS[(d.getDay() + 6) % 7]!;
      case "b": return MONTHS[d.getMonth()]!;
    }
    return c;
  });
}

/** datetime.now().isoformat(timespec="seconds"): local, no offset. */
export const localIso = (d = new Date()) => strftime("%Y-%m-%dT%H:%M:%S", d);

/** datetime.now(UTC).isoformat(timespec="seconds"): 2026-12-03T10:00:00+00:00. */
export const utcIso = (d = new Date()) => d.toISOString().slice(0, 19) + "+00:00";

/** datetime.fromisoformat for the stamps nblm writes and Google sends (offset, Z or none = local). */
export const fromIso = (s: string) => new Date(s.replace(/(\.\d{3})\d+/, "$1"));

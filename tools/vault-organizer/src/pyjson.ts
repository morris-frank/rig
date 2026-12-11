/**
 * JSON the way the Python version wrote and read it, so files, bw payloads and printed labels stay
 * byte-identical: `ensure_ascii` escaping (everything outside space..tilde), Python's `", "` and
 * `": "` separators, and a reader that refuses duplicate keys instead of keeping the last one.
 */

export class OrganizerError extends Error {}

const SHORT: Record<string, string> = { '"': '\\"', "\\": "\\\\", "\b": "\\b", "\f": "\\f", "\n": "\\n", "\r": "\\r", "\t": "\\t" };

/** json.dumps(str, ensure_ascii=True) */
export const pyStr = (s: string) =>
  '"' + s.replace(/[^ -~]|["\\]/g, (c) => SHORT[c] ?? "\\u" + c.charCodeAt(0).toString(16).padStart(4, "0")) + '"';

const isObj = (v: unknown): v is Record<string, unknown> => typeof v === "object" && v !== null && !Array.isArray(v);

/** json.dumps(value, ensure_ascii=True), or json.dump(..., indent=2) with `indent`. */
export function dumps(v: unknown, indent?: number, depth = 0): string {
  if (v === null || v === undefined) return "null";
  if (typeof v === "string") return pyStr(v);
  if (typeof v === "boolean" || typeof v === "number") return String(v);
  const pairs = Array.isArray(v) ? v.map((x) => dumps(x, indent, depth + 1)) : Object.entries(v as object).map(([k, x]) => `${pyStr(k)}: ${dumps(x, indent, depth + 1)}`);
  const [open, close] = Array.isArray(v) ? ["[", "]"] : ["{", "}"];
  if (!pairs.length) return open + close;
  if (indent === undefined) return open + pairs.join(", ") + close;
  const inner = "\n" + " ".repeat(indent * (depth + 1));
  return open + inner + pairs.join("," + inner) + "\n" + " ".repeat(indent * depth) + close;
}

/** render(): the label form every printed name goes through */
export const render = (v: unknown) => dumps(v ?? null);
/** render(value)[1:-1]: a label without its quotes */
export const bare = (v: unknown) => render(v).slice(1, -1);

/**
 * json.loads with Python's grammar (NaN/Infinity accepted, raw control characters in strings not)
 * and an object hook that raises on a duplicate key. Objects have no prototype, so a `__proto__`
 * key is only data.
 */
export function loads(text: string): any {
  let i = 0;
  const fail = (): never => {
    throw new SyntaxError(`invalid JSON at ${i}`);
  };
  const ws = () => {
    while (i < text.length && " \t\n\r".includes(text[i]!)) i++;
  };
  const lit = (word: string, value: unknown) => {
    if (text.startsWith(word, i)) return (i += word.length), value;
    return fail();
  };
  const str = (): string => {
    i++; // opening quote
    let out = "";
    for (;;) {
      const c = text[i++];
      if (c === undefined || c < " ") fail();
      if (c === '"') return out;
      if (c !== "\\") {
        out += c;
        continue;
      }
      const e = text[i++];
      const simple: Record<string, string> = { '"': '"', "\\": "\\", "/": "/", b: "\b", f: "\f", n: "\n", r: "\r", t: "\t" };
      if (e !== undefined && e in simple) out += simple[e];
      else if (e === "u" && /^[0-9a-fA-F]{4}$/.test(text.slice(i, i + 4))) {
        out += String.fromCharCode(parseInt(text.slice(i, i + 4), 16));
        i += 4;
      } else fail();
    }
  };
  const value = (): unknown => {
    ws();
    const c = text[i];
    if (c === '"') return str();
    if (c === "{") {
      i++;
      const obj = Object.create(null) as Record<string, unknown>;
      let n = 0;
      ws();
      if (text[i] === "}") return i++, obj;
      for (;;) {
        ws();
        if (text[i] !== '"') fail();
        const k = str();
        ws();
        if (text[i++] !== ":") fail();
        obj[k] = value();
        n++;
        ws();
        const sep = text[i++];
        if (sep === "}") break;
        if (sep !== ",") fail();
      }
      if (Object.keys(obj).length !== n) throw new OrganizerError("JSON contains a duplicate key.");
      return obj;
    }
    if (c === "[") {
      i++;
      const arr: unknown[] = [];
      ws();
      if (text[i] === "]") return i++, arr;
      for (;;) {
        arr.push(value());
        ws();
        const sep = text[i++];
        if (sep === "]") return arr;
        if (sep !== ",") fail();
      }
    }
    if (c === "t") return lit("true", true);
    if (c === "f") return lit("false", false);
    if (c === "n") return lit("null", null);
    if (c === "N") return lit("NaN", NaN);
    if (c === "I") return lit("Infinity", Infinity);
    if (text.startsWith("-Infinity", i)) return lit("-Infinity", -Infinity);
    const m = /^-?(?:0|[1-9]\d*)(?:\.\d+)?(?:[eE][-+]?\d+)?/.exec(text.slice(i));
    if (!m) return fail();
    i += m[0].length;
    return Number(m[0]);
  };
  const v = value();
  ws();
  if (i !== text.length) fail();
  return v;
}

export { isObj };

/** Python `==` on JSON values: dicts compare without regard to key order. */
export function same(a: unknown, b: unknown): boolean {
  if (a === b) return true;
  if (Array.isArray(a) && Array.isArray(b)) return a.length === b.length && a.every((x, i) => same(x, b[i]));
  if (isObj(a) && isObj(b)) {
    const ka = Object.keys(a);
    return ka.length === Object.keys(b).length && ka.every((k) => Object.hasOwn(b, k) && same(a[k], b[k]));
  }
  return false;
}

/** Python truthiness for JSON values */
export const truthy = (v: unknown) =>
  Array.isArray(v) ? v.length > 0 : isObj(v) ? Object.keys(v).length > 0 : !!v;

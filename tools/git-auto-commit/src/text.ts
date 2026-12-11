/** Pure text helpers: message clean-up, branch names, the diff budget, shell quoting, UTF-8. */

const TYPES = "feat|fix|docs|style|refactor|perf|test|build|ci|chore|revert";
const HEADER = new RegExp(`^(${TYPES})(\\([^)]*\\))?!?: `);
const WS = "[ \\t\\n\\v\\f\\r]";

/** Drop CRs and leading/trailing whitespace, as the bash parameter expansions did. */
export const cleanMessage = (s: string) => s.replace(/\r/g, "").replace(new RegExp(`^${WS}+|${WS}+$`, "g"), "");

/**
 * Reasoning models leak their thinking into stdout; keep only the last line that is a
 * Conventional Commit header, or the whole message when there is none.
 */
export function pickHeader(msg: string): string {
  const lines = msg.split("\n").filter((l) => HEADER.test(l));
  return lines.length ? lines[lines.length - 1]! : msg;
}

/** `feat(scope): do a thing` → `feat/scope-do-a-thing`; "" when it slugs to nothing. */
export function branchNameFromMessage(msg: string): string {
  const subject = msg.split("\n")[0]!;
  const m = /^([a-z]+)(\(([^)]*)\))?!?:[ \t\n\v\f\r]*(.*)$/.exec(subject);
  const type = m ? m[1]! : "";
  let rest = m ? (m[3] ? `${m[3]}-` : "") + m[4]! : subject;
  rest = rest
    .replace(/[A-Z]/g, (c) => c.toLowerCase())
    .replace(/[^a-z0-9]+/g, "-")
    .replace(/^-+/, "")
    .replace(/-+$/, "");
  rest = [...rest].slice(0, 60).join("");
  if (rest.endsWith("-")) rest = rest.slice(0, -1);
  if (!rest) return "";
  return type ? `${type}/${rest}` : rest;
}

export const pluralize = (count: number, singular: string, plural = `${singular}s`) =>
  `${count} ${count === 1 ? singular : plural}`;

export const formatBytes = (b: number) => (b < 1024 ? `${b} bytes` : `${Math.floor(b / 1024)} KB`);

/** Strip trailing newlines, as a `$(…)` command substitution does. */
export const chompAll = (s: string) => s.replace(/\n+$/, "");

// ── pre-commit logs ──────────────────────────────────────────────────────────

/** The distinct `- hook id:` values of a pre-commit log, in order. */
export function failedHooks(log: string): string[] {
  const out: string[] = [];
  for (const line of log.split("\n")) {
    const m = /^- hook id:[ \t]*(.*)$/.exec(line);
    if (m && !out.includes(m[1]!)) out.push(m[1]!);
  }
  return out;
}

export const preCommitRealFailure = (log: string) =>
  log.includes("Stashed changes conflicted with hook auto-fixes") ||
  /Found [0-9]+ diagnostic|^[ \t]*error\[/m.test(log) ||
  /^- exit code:/m.test(log);

export const preCommitFixedFiles = (log: string) => log.includes("files were modified by this hook");

// ── the diff handed to the model ─────────────────────────────────────────────

export type Limits = { fileLines: number; fileBytes: number; totalBytes: number };

/** The first `n` lines of a buffer (each with its newline), as `head -n`. */
function headLines(b: Buffer, n: number): Buffer {
  let at = 0;
  for (let i = 0; i < n; i++) {
    const nl = b.indexOf(10, at);
    if (nl < 0) return b;
    at = nl + 1;
  }
  return b.subarray(0, at);
}

const countNewlines = (b: Buffer) => {
  let n = 0;
  for (const c of b) if (c === 10) n++;
  return n;
};
const chompBuf = (b: Buffer) => {
  let end = b.length;
  while (end > 0 && b[end - 1] === 10) end--;
  return b.subarray(0, end);
};

/**
 * The diff context: each file's diff, truncated past the per-file line or byte limit with a note,
 * and the whole capped at the total byte limit. `diffOf` is asked per file, and no longer once
 * the budget is spent.
 */
export function buildDiffContext(files: string[], diffOf: (file: string) => Buffer, lim: Limits): Buffer {
  const parts: Buffer[] = [];
  let size = 0;
  let truncatedTotal = false;
  for (const file of files) {
    if (size >= lim.totalBytes) {
      truncatedTotal = true;
      break;
    }
    const diff = diffOf(file);
    const lines = countNewlines(diff);
    const bytes = diff.length;
    let fileDiff: Buffer;
    if (lines > lim.fileLines || bytes > lim.fileBytes) {
      const cut = chompBuf(headLines(diff, lim.fileLines).subarray(0, lim.fileBytes));
      const reason =
        lines > lim.fileLines && bytes > lim.fileBytes
          ? `exceeded line limit (${lim.fileLines} lines) and size limit (${formatBytes(lim.fileBytes)})`
          : lines > lim.fileLines
            ? `exceeded line limit (${lim.fileLines} lines)`
            : `exceeded size limit (${formatBytes(lim.fileBytes)})`;
      fileDiff = Buffer.concat([cut, Buffer.from(`\n... [diff truncated for ${file}: ${reason}]`)]);
    } else {
      fileDiff = chompBuf(diff);
    }
    const part = Buffer.concat([fileDiff, Buffer.from("\n\n")]);
    parts.push(part);
    size += part.length;
  }
  let out: Buffer = Buffer.concat(parts);
  if (out.length > lim.totalBytes) {
    truncatedTotal = true;
    out = chompBuf(out.subarray(0, lim.totalBytes));
  }
  if (truncatedTotal)
    out = Buffer.concat([out, Buffer.from(`\n... [remaining diff content omitted/truncated due to total diff size limit of ${formatBytes(lim.totalBytes)}]\n`)]);
  return out;
}

/** Drop every byte that does not start a well-formed UTF-8 sequence (Python's `errors="ignore"`). */
export function scrubUtf8(b: Buffer): Buffer {
  const out = Buffer.allocUnsafe(b.length);
  let o = 0;
  const cont = (i: number, lo = 0x80, hi = 0xbf) => i < b.length && b[i]! >= lo && b[i]! <= hi;
  for (let i = 0; i < b.length; ) {
    const c = b[i]!;
    let n = 0;
    if (c < 0x80) n = 1;
    else if (c >= 0xc2 && c <= 0xdf) n = cont(i + 1) ? 2 : 0;
    else if (c >= 0xe0 && c <= 0xef) {
      const [lo, hi] = c === 0xe0 ? [0xa0, 0xbf] : c === 0xed ? [0x80, 0x9f] : [0x80, 0xbf];
      n = cont(i + 1, lo, hi) && cont(i + 2) ? 3 : 0;
    } else if (c >= 0xf0 && c <= 0xf4) {
      const [lo, hi] = c === 0xf0 ? [0x90, 0xbf] : c === 0xf4 ? [0x80, 0x8f] : [0x80, 0xbf];
      n = cont(i + 1, lo, hi) && cont(i + 2) && cont(i + 3) ? 4 : 0;
    }
    if (n === 0) {
      i++;
      continue;
    }
    for (let k = 0; k < n; k++) out[o++] = b[i + k]!;
    i += n;
  }
  return out.subarray(0, o);
}

// ── shell quoting, for the "<step> failed: <command>" line ───────────────────

const SPECIAL = new Set(" \t\n'\"\\|&;()<>!{}*[]?^$`,".split(""));
const ANSI_C: Record<number, string> = { 92: "\\\\", 39: "\\'", 10: "\\n", 9: "\\t", 13: "\\r", 7: "\\a", 8: "\\b", 12: "\\f", 11: "\\v", 27: "\\E" };

/**
 * bash 3.2's `printf %q`: backslash-escaped; `''` when empty; `$'…'` with octal bytes when it
 * holds a control or non-ASCII character.
 */
export function shellQuote(s: string): string {
  if (s === "") return "''";
  if (/[^\x20-\x7e]/.test(s)) {
    let esc = "";
    for (const b of Buffer.from(s)) {
      if (ANSI_C[b]) esc += ANSI_C[b];
      else if (b < 0x20 || b >= 0x7f) esc += `\\${b.toString(8).padStart(3, "0")}`;
      else esc += String.fromCharCode(b);
    }
    return `$'${esc}'`;
  }
  let out = "";
  [...s].forEach((c, i) => {
    if (SPECIAL.has(c) || (c === "#" && i === 0)) out += "\\";
    out += c;
  });
  return out;
}

export const formatCommand = (argv: string[]) => argv.map(shellQuote).join(" ");

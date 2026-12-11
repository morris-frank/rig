/**
 * The printed comparison tables, byte-for-byte what the Python version printed: column widths
 * shrink from the widest slack first, and cells wrap like textwrap.wrap(break_on_hyphens=False).
 */
import { colorOn } from "tui-kit";

/** text styled with one SGR code (1 bold, 2 faint, 7 reverse; 0 none), only on a terminal stdout */
export function accent(text: string, code: number) {
  return code && text.trim() && colorOn(process.stdout) ? `\x1b[${code}m${text}\x1b[0m` : text;
}

const expandTabs = (s: string, size = 8) => {
  let out = "";
  let col = 0;
  for (const c of s) {
    if (c === "\t") {
      const n = size - (col % size);
      out += " ".repeat(n);
      col += n;
    } else {
      out += c;
      col = c === "\n" || c === "\r" ? 0 : col + 1;
    }
  }
  return out;
};

const blank = (s: string) => s.trim() === "";

/** textwrap.wrap(text, width, break_on_hyphens=False) */
export function wrap(text: string, width: number): string[] {
  if (width <= 0) throw new Error(`invalid width ${width} (must be > 0)`);
  const munged = expandTabs(text).replace(/[\t\n\x0b\x0c\r]/g, " ");
  const chunks = munged.split(/([\t\n\x0b\x0c\r ]+)/).filter(Boolean).reverse();
  const lines: string[] = [];
  while (chunks.length) {
    const line: string[] = [];
    let len = 0;
    if (blank(chunks.at(-1)!) && lines.length) chunks.pop();
    while (chunks.length && len + chunks.at(-1)!.length <= width) {
      const c = chunks.pop()!;
      line.push(c);
      len += c.length;
    }
    if (chunks.length && chunks.at(-1)!.length > width) {
      const left = width - len;
      const c = chunks.at(-1)!;
      line.push(c.slice(0, left));
      chunks[chunks.length - 1] = c.slice(left);
    }
    if (line.length && blank(line.at(-1)!)) line.pop();
    if (line.length) lines.push(line.join(""));
  }
  return lines;
}

export const terminalColumns = () => {
  const env = Number.parseInt(process.env.COLUMNS ?? "", 10);
  if (env > 0) return env;
  return process.stdout.columns || 80;
};

export type Cell = [string, number];

/** print_table: headers bold, a rule, then rows whose cells may wrap onto several lines */
export function table(headers: string[], rows: Cell[][], columns = terminalColumns()): string[] {
  const minimums = headers.map((h) => h.length);
  const sum = (xs: number[]) => xs.reduce((a, b) => a + b, 0);
  const available = Math.max(sum(minimums), columns - 3 * (headers.length - 1));
  const widths = minimums.map((min, i) => Math.min(available, Math.max(min, ...rows.map((r) => r[i]![0].length))));
  while (sum(widths) > available) {
    let at = 0;
    widths.forEach((w, i) => w - minimums[i]! > widths[at]! - minimums[at]! && (at = i));
    widths[at]!--;
  }
  const out = [accent(headers.map((h, i) => h.padEnd(widths[i]!)).join("   ").trimEnd(), 1)];
  out.push(widths.map((w) => "─".repeat(w)).join("   "));
  for (const row of rows) {
    const cols = row.map(([value], i) => wrap(value, widths[i]!));
    const height = Math.max(0, ...cols.map((c) => c.length));
    for (let l = 0; l < height; l++) {
      out.push(cols.map((c, i) => accent((c[l] ?? "").padEnd(widths[i]!), row[i]![1])).join("   ").trimEnd());
    }
  }
  return out;
}

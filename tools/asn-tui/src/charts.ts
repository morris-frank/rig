/**
 * Terminal plots from block characters: sparklines, horizontal gauges and a monthly column
 * chart. Each returns chunks, so the caller decides the colours by meaning, not by series.
 */
import { C, chunk, type RGBA, type TextChunk } from "tui-kit";

const TICKS = "▁▂▃▄▅▆▇█";
const EIGHTHS = ["", "▏", "▎", "▍", "▌", "▋", "▊", "▉"];

/** One character per value; zero (and anything negative) is a blank, so quiet months read as gaps. */
export function spark(values: number[], max = Math.max(0, ...values)): string {
  return values.map((v) => (v <= 0 || max <= 0 ? " " : TICKS[Math.min(7, Math.max(0, Math.ceil((v / max) * 8) - 1))]!)).join("");
}

/** A left-to-right bar of `frac` (0..) over `width` cells, in eighths. */
export function bar(frac: number, width: number): string {
  const cells = Math.max(0, Math.min(width, frac * width));
  const full = Math.floor(cells);
  const part = EIGHTHS[Math.round((cells - full) * 8)] ?? "";
  return ("█".repeat(full) + (full < width ? part : "")).padEnd(width);
}

/**
 * A gauge of spend against plan: the scale runs to 150% of plan, a `│` marks 100%.
 * Colour by where the projection lands: under plan, within 10% over, beyond.
 */
export function gauge(value: number, planned: number | null, width: number, scaleMax: number): TextChunk[] {
  if (!planned) return [chunk(bar(scaleMax > 0 ? value / scaleMax : 0, width), { fg: C.muted })];
  const scale = planned * 1.5;
  const r = value / planned;
  const ink = r > 1.1 ? C.negative : r > 1 ? C.warning : C.positive;
  const filled = bar(value / scale, width);
  const mark = Math.min(width - 1, Math.round((width * 2) / 3));
  const chars = [...filled];
  const out: TextChunk[] = [];
  for (let i = 0; i < width; i++) {
    const c = chars[i] ?? " ";
    if (i === mark && c === " ") out.push(chunk("│", { fg: C.muted }));
    else out.push(chunk(c, { fg: ink }));
  }
  return merge(out);
}

/** Join neighbouring chunks of the same style, so a long gauge is a few chunks, not one per cell. */
function merge(cs: TextChunk[]): TextChunk[] {
  const out: TextChunk[] = [];
  for (const c of cs) {
    const last = out[out.length - 1];
    if (last && last.fg === c.fg && last.bg === c.bg && last.attributes === c.attributes) last.text += c.text;
    else out.push({ ...c });
  }
  return out;
}

export type Column = { value: number; label: string; ink?: RGBA; mark?: boolean };

/**
 * A column chart, one column per value (`colWidth` cells wide, a gap between), `height` rows of
 * eighth blocks, an optional dashed `plan` line, and the labels under it. Returns one chunk
 * list per line, top first.
 */
export function columns(cols: Column[], height: number, colWidth = 1, planLine: number | null = null): TextChunk[][] {
  const max = Math.max(1, ...cols.map((c) => c.value), planLine ?? 0);
  const planRow = planLine ? Math.round((planLine / max) * height * 8) : -1; // in eighths
  const lines: TextChunk[][] = [];
  for (let row = height - 1; row >= 0; row--) {
    const cs: TextChunk[] = [];
    for (const c of cols) {
      const eighths = c.value > 0 ? Math.max(1, Math.round((c.value / max) * height * 8)) : 0;
      const inRow = Math.max(0, Math.min(8, eighths - row * 8));
      const glyph = inRow === 0 ? " " : TICKS[inRow - 1]!;
      const onPlan = planRow >= row * 8 && planRow < (row + 1) * 8;
      if (glyph === " " && onPlan) cs.push(chunk("╌".repeat(colWidth + 1), { fg: C.muted }));
      else cs.push(chunk(glyph.repeat(colWidth), { fg: c.ink ?? C.muted }), chunk(onPlan ? "╌" : " ", { fg: C.muted }));
    }
    lines.push(merge(cs));
  }
  lines.push(merge(cols.map((c) => chunk(c.label.slice(0, colWidth).padEnd(colWidth + 1), { fg: c.mark ? C.accent : C.muted }))));
  return lines;
}

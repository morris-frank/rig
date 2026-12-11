import { RGBA, StyledText, type KeyEvent, type TextChunk } from "@opentui/core";

// ── colour roles: mid-tones legible on both the light and the dark ground ────

export const C = {
  accent: RGBA.fromHex("#C96A52"), // personal terracotta ink
  muted: RGBA.fromHex("#8A857C"),
  positive: RGBA.fromHex("#0F9A62"),
  warning: RGBA.fromHex("#E59D2A"),
  negative: RGBA.fromHex("#D14D41"),
  tint: RGBA.fromInts(201, 106, 82, 38), // accent at ~15%, composited over whatever the ground is
};

export const BOLD = 1;
const DIM = 2;

export type ChunkStyle = Partial<Pick<TextChunk, "fg" | "bg" | "attributes">>;
export const chunk = (text: string, o: ChunkStyle = {}): TextChunk => ({ __isChunk: true, text, ...o }) as TextChunk;
export const styled = (...chunks: TextChunk[]) => new StyledText(chunks);

// ── width helpers ────────────────────────────────────────────────────────────

/** Truncate to `w` columns with an ellipsis. */
export const fit = (s: string, w: number) => (w <= 0 ? "" : s.length <= w ? s : w === 1 ? "…" : s.slice(0, w - 1) + "…");
/** Fit and pad to exactly `w` columns; `right` aligns numbers. */
export const pad = (s: string, w: number, right = false) => {
  const t = fit(s, w);
  return right ? t.padStart(w) : t.padEnd(w);
};
export const isEnter = (k: KeyEvent) => k.name === "return" || k.name === "enter";

// ── ANSI SGR → StyledText ────────────────────────────────────────────────────

const ANSI16 = [
  "#000000", "#CD3131", "#0DBC79", "#E5E510", "#2472C8", "#BC3FBC", "#11A8CD", "#E5E5E5",
  "#666666", "#F14C4C", "#23D18B", "#F5F543", "#3B8EEA", "#D670D6", "#29B8DB", "#FFFFFF",
].map((h) => RGBA.fromHex(h));

export function ansiToStyled(text: string): StyledText {
  const chunks: TextChunk[] = [];
  let fg: RGBA | undefined, bg: RGBA | undefined, attributes = 0;
  const push = (s: string) => {
    if (s) chunks.push(chunk(s, { fg: fg ?? (attributes & DIM ? C.muted : undefined), bg, attributes }));
  };
  // drop OSC (hyperlinks, titles) and every CSI that is not SGR
  const clean = text.replace(/\x1b\][^\x07\x1b]*(\x07|\x1b\\)/g, "").replace(/\x1b\[[0-9;?]*[A-La-ln-z]/g, "");
  const re = /\x1b\[([0-9;]*)m/g;
  let last = 0;
  for (let m: RegExpExecArray | null; (m = re.exec(clean)); ) {
    push(clean.slice(last, m.index));
    last = re.lastIndex;
    const codes = (m[1] || "0").split(";").map(Number);
    for (let i = 0; i < codes.length; i++) {
      const c = codes[i]!;
      if (c === 0) { fg = bg = undefined; attributes = 0; }
      else if (c === 1) attributes |= BOLD;
      else if (c === 2) attributes |= DIM;
      else if (c === 22) attributes &= ~(BOLD | DIM);
      else if (c >= 30 && c <= 37) fg = ANSI16[c - 30];
      else if (c >= 90 && c <= 97) fg = ANSI16[c - 82];
      else if (c === 39) fg = undefined;
      else if (c >= 40 && c <= 47) bg = ANSI16[c - 40];
      else if (c === 49) bg = undefined;
      else if ((c === 38 || c === 48) && codes[i + 1] === 2) {
        const col = RGBA.fromInts(codes[i + 2]!, codes[i + 3]!, codes[i + 4]!);
        if (c === 38) fg = col; else bg = col;
        i += 4;
      } else if ((c === 38 || c === 48) && codes[i + 1] === 5) {
        const col = RGBA.fromIndex(codes[i + 2]!);
        if (c === 38) fg = col; else bg = col;
        i += 2;
      }
    }
  }
  push(clean.slice(last));
  return new StyledText(chunks);
}


// ── keys ─────────────────────────────────────────────────────────────────────

/**
 * A key spec is how actions name their keys, the same in every tool:
 * "enter", "alt+enter", "ctrl+e", "e", "E" (shift+e), "?", "/", "space", "tab", "delete".
 */
export function matchKey(k: KeyEvent, spec: string): boolean {
  const parts = spec.split("+");
  const base = parts.pop()!;
  const want = { ctrl: parts.includes("ctrl"), alt: parts.includes("alt"), shift: parts.includes("shift") };
  const alt = !!(k.meta || k.option);
  let name = k.name;
  if (name === "enter") name = "return";
  let b = base === "enter" ? "return" : base;
  // single printable characters: compare the typed sequence, so "?" and "E" work without shift flags
  if (b.length === 1 && !want.ctrl && !want.alt) {
    return !k.ctrl && !alt && (k.sequence === b || (k.name === b.toLowerCase() && k.shift === (b !== b.toLowerCase())));
  }
  if (b.length === 1) b = b.toLowerCase();
  return name === b && k.ctrl === want.ctrl && alt === want.alt && (!want.shift || k.shift);
}

/** How a key spec is written in legends: ^e, alt-enter, enter, e, ?. */
export const keyLabel = (spec: string) =>
  spec.replace(/^ctrl\+/, "^").replace(/^alt\+/, "alt-").replace(/^shift\+/, "⇧");

// ── filtering ────────────────────────────────────────────────────────────────

/**
 * fzf-ish score of `q` against `hay`, or null for no match. Space-separated terms must all match;
 * a term matches as an in-order subsequence, except that terms of 3 characters or fewer must be a
 * substring (short terms are typed as prefixes, not abbreviations). `primary` (usually the name)
 * ranks a term found there above one found only in the rest.
 */
export function fuzzy(q: string, hay: string, primary = ""): number | null {
  if (!q.trim()) return 0;
  const h = hay.toLowerCase();
  const p = primary.toLowerCase();
  let total = 0;
  for (const term of q.toLowerCase().split(/\s+/).filter(Boolean)) {
    if (term.length <= 3 && !h.includes(term)) return null;
    let pos = -1, first = -1, gaps = 0;
    for (const ch of term) {
      const next = h.indexOf(ch, pos + 1);
      if (next < 0) return null;
      if (first < 0) first = next;
      else gaps += next - pos - 1;
      pos = next;
    }
    total += 1000 - gaps * 10 - first - (p && p.includes(term) ? 0 : 200);
  }
  return total;
}

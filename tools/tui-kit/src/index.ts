/**
 * tui-kit: what every OpenTUI tool in this repo shares, so each tool is only its data and its actions.
 *
 *   C, chunk, styled      colour roles and StyledText helpers (one register for every tool)
 *   ansiToStyled          SGR-coloured output (bat, git --color, --help) as StyledText
 *   ListView              a scrolling, mouse-aware list with a tinted selection row
 *   Footer                key legend with a flash line for results and errors
 *   outside               hand the terminal to a command and take the screen back
 *   isEnter, fit, pad     small key and width helpers
 */
import {
  BoxRenderable,
  RGBA,
  StyledText,
  TextRenderable,
  type CliRenderer,
  type KeyEvent,
  type TextChunk,
} from "@opentui/core";

export * from "@opentui/core";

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

// ── ListView ─────────────────────────────────────────────────────────────────

export type RowPainter<T> = (item: T, selected: boolean, width: number) => TextChunk[];

/**
 * A list that owns cursor, scroll offset, wheel and click; the caller owns the items and
 * how a row reads. The selected row is tinted with a ▌ accent bar, never reverse video.
 */
export class ListView<T> {
  readonly box: BoxRenderable;
  private rows: TextRenderable[] = [];
  items: T[] = [];
  cursor = 0;
  top = 0;
  empty = "○ nothing";
  onChange?: (item: T | undefined) => void;

  constructor(readonly r: CliRenderer, readonly paintRow: RowPainter<T>, opts: ConstructorParameters<typeof BoxRenderable>[1] = {}) {
    this.box = new BoxRenderable(r, { flexDirection: "column", flexGrow: 1, flexBasis: 0, ...opts });
    this.box.onSizeChange = () => this.layout();
    this.box.onMouseScroll = (ev) => this.move(ev.scroll?.direction === "up" ? -3 : 3);
  }

  get page() {
    return Math.max(1, this.box.height);
  }
  get current(): T | undefined {
    return this.items[this.cursor];
  }

  set(items: T[], cursor = 0) {
    this.items = items;
    this.cursor = Math.max(0, Math.min(cursor, items.length - 1));
    this.top = 0;
    this.layout();
    this.onChange?.(this.current);
  }

  select(i: number) {
    if (!this.items.length) return;
    const next = Math.max(0, Math.min(this.items.length - 1, i));
    if (next === this.cursor) return;
    this.cursor = next;
    this.paint();
    this.onChange?.(this.current);
  }
  move(d: number) {
    this.select(this.cursor + d);
  }

  /** Arrows, pgup/pgdn, home/end (and silent j/k, ^n/^p when `letters`). True when handled. */
  key(k: KeyEvent, letters = false): boolean {
    const n = k.name;
    if (n === "up" || (k.ctrl && n === "p") || (letters && n === "k" && !k.ctrl)) this.move(-1);
    else if (n === "down" || (k.ctrl && n === "n") || (letters && n === "j" && !k.ctrl)) this.move(1);
    else if (n === "pageup") this.move(-this.page);
    else if (n === "pagedown") this.move(this.page);
    else if (n === "home" || (letters && n === "g" && !k.shift)) this.select(0);
    else if (n === "end" || (letters && n === "g" && k.shift)) this.select(this.items.length - 1);
    else return false;
    return true;
  }

  private layout() {
    const n = this.page;
    while (this.rows.length < n) {
      const i = this.rows.length;
      const t = new TextRenderable(this.r, { height: 1, content: "" });
      t.onMouseDown = () => this.select(this.top + i);
      this.rows.push(t);
      this.box.add(t);
    }
    while (this.rows.length > n) this.box.remove(this.rows.pop()!);
    this.paint();
  }

  paint() {
    const n = this.page;
    if (this.cursor < this.top) this.top = this.cursor;
    if (this.cursor >= this.top + n) this.top = this.cursor - n + 1;
    this.top = Math.max(0, Math.min(this.top, Math.max(0, this.items.length - n)));
    const w = this.box.width;
    this.rows.forEach((row, i) => {
      const item = this.items[this.top + i];
      if (item === undefined) {
        row.content = i === 0 && !this.items.length ? styled(chunk(`  ${this.empty}`, { fg: C.muted })) : "";
        return;
      }
      const on = this.top + i === this.cursor;
      const bg = on ? C.tint : undefined;
      const chunks = [chunk(on ? "▌ " : "  ", { fg: C.accent, bg }), ...this.paintRow(item, on, w - 2).map((c) => ({ ...c, bg: c.bg ?? bg }))];
      const used = chunks.reduce((a, c) => a + c.text.length, 0);
      if (on && used < w) chunks.push(chunk(" ".repeat(w - used), { bg }));
      row.content = new StyledText(chunks as TextChunk[]);
    });
  }
}

// ── Footer ───────────────────────────────────────────────────────────────────

/** One line: the current view's key legend, temporarily replaced by a flash message. */
export class Footer {
  readonly text: TextRenderable;
  private timer: Timer | undefined;
  constructor(r: CliRenderer, private legend: string) {
    this.text = new TextRenderable(r, { height: 1, paddingLeft: 1, content: "" });
    this.show();
  }
  setLegend(legend: string) {
    this.legend = legend;
    if (!this.timer) this.show();
  }
  flash(msg: string, kind: "ok" | "error" = "ok", ms = kind === "error" ? 4000 : 1500) {
    clearTimeout(this.timer);
    this.text.content = styled(chunk(msg, { fg: kind === "error" ? C.negative : C.accent }));
    this.timer = setTimeout(() => {
      this.timer = undefined;
      this.show();
    }, ms);
  }
  private show() {
    this.text.content = styled(chunk(this.legend, { fg: C.muted }));
  }
}

// ── handing the terminal over ────────────────────────────────────────────────

const faint = (s: string) => `\x1b[2m${s}\x1b[0m\n`;

/**
 * Suspend the screen, run `argv` on the real terminal, resume. ^C belongs to the child while it
 * runs. With `announce`, a faint `→ name` / `← name · ok` pair frames it in the scrollback.
 */
export async function outside(r: CliRenderer, argv: string[], announce?: string, cwd?: string): Promise<number> {
  await r.suspend();
  if (announce) process.stderr.write(faint(`→ ${announce}`));
  const onInt = () => {};
  process.on("SIGINT", onInt);
  try {
    const p = Bun.spawn(argv, { stdio: ["inherit", "inherit", "inherit"], cwd });
    const code = await p.exited;
    if (announce) process.stderr.write(faint(`← ${announce} · ${code === 0 ? "ok" : `exit ${code}`}`));
    return code;
  } finally {
    process.off("SIGINT", onInt);
    await r.resume();
  }
}

/** Run a command quietly and return stdout; throws with its stderr on a non-zero exit. */
export async function capture(argv: string[], opts: { cwd?: string; env?: Record<string, string> } = {}): Promise<string> {
  const p = Bun.spawn(argv, { cwd: opts.cwd, stdin: "ignore", stdout: "pipe", stderr: "pipe", env: { ...process.env, ...opts.env } });
  const [out, err] = await Promise.all([new Response(p.stdout).text(), new Response(p.stderr).text()]);
  if ((await p.exited) !== 0) throw new Error(err.trim() || `${argv[0]} failed`);
  return out;
}

/** Leave the screen for good: destroy, wait until the terminal is restored. */
export async function teardown(r: CliRenderer) {
  r.destroy();
  await r.closed;
}

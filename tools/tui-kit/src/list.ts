import { BoxRenderable, StyledText, TextRenderable, type CliRenderer, type KeyEvent, type TextChunk } from "@opentui/core";
import { SPROUT } from "./cli";
import { C, chunk, styled } from "./theme";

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

/**
 * One line at the bottom: the current view's key legend; a flash replaces it for a moment
 * (results in accent, errors in red); running tasks show the sprout spinner and their label.
 */
export class Footer {
  readonly text: TextRenderable;
  private timer: Timer | undefined;
  private flashing: TextChunk | undefined;
  private tasks = new Map<number, string>();
  private nextTask = 0;
  private frame = 0;
  private ticker: Timer | undefined;

  constructor(r: CliRenderer, private legend: string) {
    this.text = new TextRenderable(r, { height: 1, paddingLeft: 1, content: "" });
    this.show();
  }
  setLegend(legend: string) {
    this.legend = legend;
    this.show();
  }
  flash(msg: string, kind: "ok" | "error" = "ok", ms = kind === "error" ? 5000 : 1800) {
    clearTimeout(this.timer);
    this.flashing = chunk(msg, { fg: kind === "error" ? C.negative : C.accent });
    this.timer = setTimeout(() => {
      this.flashing = undefined;
      this.show();
    }, ms);
    this.show();
  }
  /** Show a spinner and `label` while `work` runs; returns its result. */
  async task<T>(label: string, work: Promise<T>): Promise<T> {
    const id = this.nextTask++;
    this.tasks.set(id, label);
    this.ticker ??= setInterval(() => {
      this.frame++;
      this.show();
    }, 100);
    this.show();
    try {
      return await work;
    } finally {
      this.tasks.delete(id);
      if (!this.tasks.size) {
        clearInterval(this.ticker);
        this.ticker = undefined;
      }
      this.show();
    }
  }
  private show() {
    const parts: TextChunk[] = [];
    if (this.tasks.size) {
      parts.push(chunk(SPROUT[this.frame % SPROUT.length]! + " ", { fg: C.accent }));
      parts.push(chunk([...this.tasks.values()].join(" · ") + "   ", { fg: C.muted }));
    }
    parts.push(this.flashing ?? chunk(this.legend, { fg: C.muted }));
    this.text.content = new StyledText(parts);
  }
}

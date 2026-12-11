/**
 * PickerApp: the one full-screen shape every tool uses: a header with a filter, a list, an
 * optional preview pane, a footer legend, and modals (help, confirm, prompt, choose).
 *
 * Key model (the same in every tool):
 *   filter mode (the default when the tool has a filter): typing filters; arrows move;
 *     ctrl/alt actions and enter work; esc clears the filter, then a second esc leaves to list mode.
 *   list mode: plain-letter actions work; / focuses the filter; ? opens help; q quits.
 *     esc closes a modal or clears a flash, and never quits.
 *   ^c quits from anywhere, always.
 */
import {
  BoxRenderable,
  InputRenderable,
  RGBA,
  ScrollBoxRenderable,
  StyledText,
  TextRenderable,
  createCliRenderer,
  type CliRenderer,
  type KeyEvent,
  type TextChunk,
} from "@opentui/core";
import { Footer, ListView, type RowPainter } from "./list";
import { outside, teardown } from "./proc";
import { BOLD, C, ansiToStyled, chunk, fit, fuzzy, isEnter, keyLabel, matchKey, styled } from "./theme";

export type Action<T> = {
  /** key specs, e.g. ["ctrl+e", "e"]; plain letters only fire in list mode */
  keys: string[];
  label: string;
  /** shown in the footer legend (default true); every action is listed under ? */
  legend?: boolean;
  /** false when it works without a selected row (new, refresh) */
  needsItem?: boolean;
  run: (item: T, app: PickerApp<T>) => unknown;
};

export type PickerSpec<T> = {
  /** the tool's name, drawn as the header mark (`name ›`) */
  name: string;
  load: () => Promise<T[]>;
  /** stable id: keeps the cursor on the same row across reloads */
  id: (item: T) => string;
  row: RowPainter<T>;
  /** filter haystack; `primary` ranks name matches first. Omit `filterText` for a tool without a filter. */
  filterText?: (item: T) => { text: string; primary?: string };
  /** false: the filter only hides rows and keeps the list's own order (a sorted table); default true ranks by match */
  rank?: boolean;
  /** a line of column headings drawn above the list */
  columns?: (width: number) => TextChunk[];
  /** extra header text after the filter (counts, mode, sort) */
  status?: (app: PickerApp<T>) => TextChunk[];
  /** preview for the selected row: ANSI text or StyledText */
  preview?: (item: T, width: number) => Promise<string | StyledText>;
  previewSide?: "right" | "bottom";
  /** right: width; bottom: height; e.g. "45%" */
  previewSize?: `${number}%`;
  actions: Action<T>[];
  empty?: string;
  /** a short paragraph under the key list in the ? modal */
  help?: string;
  /** called once the screen is up and the first load is under way */
  ready?: (app: PickerApp<T>) => void;
};

const GLOBAL_KEYS: [string, string][] = [
  ["↑ ↓ pgup pgdn", "move (j/k, g/G in list mode)"],
  ["/", "filter (type to filter while it is focused)"],
  ["esc", "back out: close · clear filter · leave filter"],
  ["?", "this help"],
  ["q", "quit (list mode)"],
  ["^c", "quit, from anywhere"],
];

export class PickerApp<T> {
  readonly r: CliRenderer;
  readonly list: ListView<T>;
  readonly footer: Footer;
  readonly input?: InputRenderable;
  private statusText: TextRenderable;
  private previewText?: TextRenderable;
  private previewBox?: ScrollBoxRenderable;
  private previewSeq = 0;
  private previewTimer: Timer | undefined;
  private all: T[] = [];
  private modal: ((k: KeyEvent) => boolean) | undefined;
  private busy = false;
  private finish!: (v: unknown) => void;
  readonly done: Promise<unknown>;

  private constructor(r: CliRenderer, readonly spec: PickerSpec<T>) {
    this.r = r;
    this.done = new Promise((res) => (this.finish = res));
    const root = new BoxRenderable(r, { flexDirection: "column", width: "100%", height: "100%" });
    r.root.add(root);

    const head = new BoxRenderable(r, { flexDirection: "row", height: 1, paddingLeft: 1, paddingRight: 1 });
    head.add(new TextRenderable(r, { content: styled(chunk(`${spec.name} › `, { fg: C.accent, attributes: BOLD })) }));
    if (spec.filterText) {
      this.input = new InputRenderable(r, { flexGrow: 1, flexShrink: 1, minWidth: 8, placeholder: "type to filter · esc for keys" });
      this.input.on("input", () => this.refilter());
      head.add(this.input);
    } else head.add(new BoxRenderable(r, { flexGrow: 1 }));
    this.statusText = new TextRenderable(r, { content: "", flexShrink: 0 });
    head.add(this.statusText);
    root.add(head);

    const bottom = spec.previewSide === "bottom";
    const body = new BoxRenderable(r, { flexDirection: bottom ? "column" : "row", flexGrow: 1, paddingTop: 1 });
    const listCol = new BoxRenderable(r, { flexDirection: "column", flexGrow: 1, flexBasis: 0 });
    if (spec.columns) {
      const cols = new TextRenderable(r, { height: 1, content: "" });
      listCol.add(cols);
      listCol.onSizeChange = () => (cols.content = new StyledText([chunk("  "), ...spec.columns!(listCol.width - 2)]));
    }
    this.list = new ListView(r, spec.row);
    this.list.empty = spec.empty ?? "○ nothing";
    this.list.onChange = () => {
      this.paintStatus();
      this.schedulePreview();
    };
    listCol.add(this.list.box);
    body.add(listCol);
    if (spec.preview) {
      const size = spec.previewSize ?? (bottom ? "40%" : "45%");
      this.previewBox = new ScrollBoxRenderable(r, bottom
        ? { height: size, border: ["top"], borderColor: C.muted, paddingLeft: 1 }
        : { width: size, border: ["left"], borderColor: C.muted, paddingLeft: 1 });
      this.previewText = new TextRenderable(r, { content: "", wrapMode: bottom ? "none" : "word", width: "100%" });
      this.previewBox.add(this.previewText);
      body.add(this.previewBox);
    }
    root.add(body);

    this.footer = new Footer(r, "");
    root.add(this.footer.text);
    r.keyInput.on("keypress", (k: KeyEvent) => this.key(k));
    this.input?.focus();
    this.paintLegend(); // after focus, so a filter-first tool starts with the filter legend
  }

  /** Take the screen, run until an action calls finish(), restore the terminal; resolves to finish's value. */
  static async run<T, R = unknown>(spec: PickerSpec<T>): Promise<R | undefined> {
    const r = await createCliRenderer({ exitOnCtrlC: false, useMouse: true, screenMode: "alternate-screen" });
    const app = new PickerApp(r, spec);
    void app.reload();
    spec.ready?.(app);
    const result = await app.done;
    await teardown(r);
    return result as R | undefined;
  }

  // ── state ──────────────────────────────────────────────────────────────────

  get current(): T | undefined {
    return this.list.current;
  }
  get items(): readonly T[] {
    return this.all;
  }
  get filtering(): boolean {
    return !!this.input?.focused;
  }

  /** Keys mode: letters are actions, / comes back to the filter. */
  leaveFilter() {
    this.input?.blur();
    this.paintLegend();
  }
  focusFilter() {
    this.input?.focus();
    this.paintLegend();
  }

  /** Leave the app; PickerApp.run resolves to `value`. */
  quit(value?: unknown) {
    this.finish(value);
  }

  /** Reload from spec.load, keeping the cursor on `keep` (default: the current row). */
  private loadSeq = 0;

  /**
   * Reload from spec.load, keeping the cursor on `keep` (default: the current row). The latest call
   * wins: a slow earlier load that finishes after a later one is dropped. `clear` empties the list
   * while loading (for a mode switch, where the old rows would be wrong, not just stale).
   */
  async reload(keep = this.current ? this.spec.id(this.current) : undefined, opts: { clear?: boolean; label?: string } = {}) {
    const seq = ++this.loadSeq;
    try {
      this.list.empty = `${opts.label ?? "loading"}…`;
      if (opts.clear || !this.all.length) {
        this.all = [];
        this.list.set([]);
        this.paintStatus();
      }
      const items = await this.footer.task(opts.label ?? "loading", this.spec.load());
      if (seq !== this.loadSeq) return;
      this.all = items;
      this.list.empty = this.spec.empty ?? "○ nothing";
      this.refilter(keep);
    } catch (err) {
      if (seq !== this.loadSeq) return;
      this.list.empty = "○ could not load";
      this.list.set([]);
      this.footer.flash(`load failed · ${firstLine(err)}`, "error", 10000);
    }
  }

  /** Replace the items without calling load (for tools that fill in the background). */
  setItems(items: T[], keep = this.current ? this.spec.id(this.current) : undefined) {
    this.all = items;
    this.refilter(keep);
  }

  private refilter(keep?: string) {
    const q = this.input?.value.trim() ?? "";
    let shown = this.all;
    if (q && this.spec.filterText) {
      shown = this.all
        .map((item, i) => {
          const f = this.spec.filterText!(item);
          return { item, i, s: fuzzy(q, f.text, f.primary) };
        })
        .filter((x) => x.s !== null)
        .sort((a, b) => (this.spec.rank === false ? 0 : b.s! - a.s!) || a.i - b.i)
        .map((x) => x.item);
    }
    const at = keep ? shown.findIndex((x) => this.spec.id(x) === keep) : -1;
    this.list.set(shown, Math.max(0, at));
    this.paintStatus();
  }

  paintStatus() {
    const extra = this.spec.status?.(this) ?? [];
    const count = this.input?.value.trim() ? `${this.list.items.length}/${this.all.length}` : `${this.all.length}`;
    this.statusText.content = new StyledText([...extra, chunk(`  ${count}`, { fg: C.muted })]);
  }

  private paintLegend() {
    if (this.input) this.input.placeholder = this.filtering ? "type to filter · esc for keys" : "/ to filter";
    const keys = this.spec.actions
      .filter((a) => a.legend !== false)
      .map((a) => {
        const k = this.filtering ? a.keys.find((s) => !typed(s)) : a.keys.find(typed) ?? a.keys[0];
        return k ? `${keyLabel(k)} ${a.label}` : "";
      })
      .filter(Boolean);
    keys.push(this.filtering ? "esc keys" : "/ filter · ? help · q quit");
    this.footer.setLegend(keys.join(" · "));
  }

  // ── preview ────────────────────────────────────────────────────────────────

  schedulePreview() {
    if (!this.spec.preview) return;
    clearTimeout(this.previewTimer);
    this.previewTimer = setTimeout(() => void this.refreshPreview(), 70);
  }

  async refreshPreview() {
    const item = this.current;
    const seq = ++this.previewSeq;
    if (!item || !this.previewText || !this.previewBox) return void (this.previewText && (this.previewText.content = ""));
    try {
      const out = await this.spec.preview!(item, Math.max(20, this.previewBox.width - 3));
      if (seq !== this.previewSeq) return;
      this.previewText.content = typeof out === "string" ? ansiToStyled(out) : out;
      this.previewBox.scrollTop = 0;
    } catch (err) {
      if (seq === this.previewSeq) this.previewText.content = styled(chunk(firstLine(err), { fg: C.warning }));
    }
  }

  // ── running things ─────────────────────────────────────────────────────────

  /** Hand the terminal to `argv` and come back. */
  outside(argv: string[], announce?: string, cwd?: string) {
    return this.exclusive(() => outside(this.r, argv, announce, cwd));
  }

  /** Background work with the footer spinner; flashes `done` (or the error) when it finishes. */
  async task<R>(label: string, work: Promise<R>, done?: string | ((r: R) => string)): Promise<R | undefined> {
    try {
      const res = await this.footer.task(label, work);
      if (done) this.footer.flash(typeof done === "function" ? done(res) : done);
      return res;
    } catch (err) {
      this.footer.flash(`${label} failed · ${firstLine(err)}`, "error");
      return undefined;
    }
  }

  flash(msg: string, kind: "ok" | "error" = "ok") {
    this.footer.flash(msg, kind);
  }

  private async exclusive<R>(fn: () => Promise<R>): Promise<R> {
    this.busy = true;
    try {
      return await fn();
    } finally {
      this.busy = false;
    }
  }

  // ── modals ─────────────────────────────────────────────────────────────────

  private openModal(title: string, lines: TextChunk[][], onKey: (k: KeyEvent, close: () => void) => boolean, input?: InputRenderable) {
    const width = Math.min(this.r.width - 4, Math.max(40, title.length + 6, ...lines.map((l) => l.reduce((a, c) => a + c.text.length, 0) + 4)));
    const box = new BoxRenderable(this.r, {
      position: "absolute",
      zIndex: 100,
      width,
      left: Math.max(0, Math.floor((this.r.width - width) / 2)),
      top: Math.max(1, Math.floor(this.r.height / 4)),
      border: true,
      borderColor: C.accent,
      title: ` ${title} `,
      titleColor: C.accent,
      backgroundColor: RGBA.defaultBackground(), // the terminal's own ground, so nothing shows through
      shouldFill: true,
      flexDirection: "column",
      paddingLeft: 1,
      paddingRight: 1,
    } as never);
    const texts = lines.map((l) => new TextRenderable(this.r, { content: new StyledText(l), height: 1 }));
    texts.forEach((t) => box.add(t));
    if (input) box.add(input);
    this.r.root.add(box);
    const hadFocus = this.filtering;
    this.input?.blur();
    input?.focus();
    const close = () => {
      this.modal = undefined;
      this.r.root.remove(box);
      if (hadFocus) this.input?.focus();
    };
    this.modal = (k) => {
      if (k.name === "escape") {
        close();
        onKey(k, () => {});
        return true;
      }
      // A modal swallows everything else -- except that a modal with a text field passes the keys
      // it did not handle on to the field, which only receives what is not preventDefault'ed.
      return onKey(k, close) || !input;
    };
    return { box, texts, close };
  }

  /** y/N (destructive) or Y/n (safe). In the destructive form only `y` confirms; any other key declines. */
  confirm(question: string, opts: { destructive?: boolean } = {}): Promise<boolean> {
    const destructive = opts.destructive ?? true;
    return new Promise((res) => {
      const width = Math.max(20, Math.min(this.r.width - 8, 72));
      this.openModal("confirm", [...wrap(question, width).map((l) => [chunk(l, { attributes: BOLD })]), [chunk(destructive ? "y yes · any other key no" : "enter or y yes · n or esc no", { fg: C.muted })]], (k, close) => {
        if (k.name === "escape") return res(false), true;
        const yes = k.name === "y" || (!destructive && isEnter(k));
        close();
        res(yes);
        return true;
      });
    });
  }

  /** One line of text, prefilled; enter submits, esc cancels (null). */
  prompt(question: string, initial = ""): Promise<string | null> {
    return new Promise((res) => {
      const input = new InputRenderable(this.r, { value: initial, width: "100%" });
      this.openModal(question, [[chunk("enter ok · esc cancel", { fg: C.muted })]], (k, close) => {
        if (k.name === "escape") return res(null), true;
        if (isEnter(k)) {
          const v = input.value;
          close();
          res(v);
          return true;
        }
        return false;
      }, input);
    });
  }

  /** Arrow-key menu over 2–9 options (digits jump); resolves to the index or null on esc. */
  choose(question: string, options: string[], initial = 0): Promise<number | null> {
    return new Promise((res) => {
      let at = initial;
      const lines = () => options.map((o, i) => [chunk(i === at ? "▌ " : "  ", { fg: C.accent, bg: i === at ? C.tint : undefined }), chunk(o, { attributes: i === at ? BOLD : 0, bg: i === at ? C.tint : undefined })]);
      const { texts } = this.openModal(question, lines(), (k, close) => {
        if (k.name === "escape") return res(null), true;
        if (k.name === "up" || k.name === "k") at = (at + options.length - 1) % options.length;
        else if (k.name === "down" || k.name === "j") at = (at + 1) % options.length;
        else if (/^[1-9]$/.test(k.name) && +k.name <= options.length) at = +k.name - 1;
        else if (isEnter(k)) {
          close();
          res(at);
          return true;
        } else return true;
        lines().forEach((l, i) => (texts[i]!.content = new StyledText(l)));
        if (/^[1-9]$/.test(k.name)) {
          close();
          res(at);
        }
        return true;
      });
    });
  }

  /** Show text (help, details); any key closes. */
  show(title: string, lines: TextChunk[][]) {
    this.openModal(title, lines, (_k, close) => (close(), true));
  }

  showHelp() {
    const w = 18;
    const row = (k: string, v: string) => [chunk(fit(k, w).padEnd(w), { fg: C.accent }), chunk(v)];
    const lines: TextChunk[][] = [
      ...this.spec.actions.map((a) => row(a.keys.map(keyLabel).join(" "), a.label)),
      [chunk("")],
      ...GLOBAL_KEYS.map(([k, v]) => row(k, v).map((c) => ({ ...c, fg: C.muted }))),
    ];
    if (this.spec.help) lines.push([chunk("")], ...this.spec.help.split("\n").map((l) => [chunk(l, { fg: C.muted })]));
    this.show(`${this.spec.name} keys`, lines);
  }

  // ── keys ───────────────────────────────────────────────────────────────────

  private key(k: KeyEvent) {
    if (k.ctrl && k.name === "c") return this.quit();
    if (this.busy) return;
    if (this.modal) {
      if (this.modal(k)) k.preventDefault();
      return;
    }
    const filtering = this.filtering;
    for (const a of this.spec.actions) {
      const hit = a.keys.some((s) => matchKey(k, s) && (!filtering || !typed(s)));
      if (!hit) continue;
      const item = this.current;
      if (a.needsItem !== false && item === undefined) return;
      k.preventDefault();
      Promise.resolve(a.run(item as T, this)).catch((err) => this.flash(`${a.label} failed · ${firstLine(err)}`, "error"));
      return;
    }
    if (this.list.key(k, !filtering)) return k.preventDefault();
    if (k.name === "escape") {
      if (filtering && this.input!.value) {
        this.input!.value = "";
        this.refilter();
      } else if (filtering) this.leaveFilter();
      return k.preventDefault();
    }
    if (filtering) return;
    if (matchKey(k, "/") && this.input) this.focusFilter();
    else if (matchKey(k, "?")) this.showHelp();
    else if (matchKey(k, "q")) this.quit();
    else return;
    k.preventDefault();
  }
}

/** A key that types a character while the filter has focus, so it acts only in keys mode. */
const typed = (spec: string) => spec.length === 1 || spec === "space";

/** Greedy word wrap (long words are cut), for modal text that must not be truncated. */
export function wrap(text: string, width: number): string[] {
  const out: string[] = [];
  for (const para of text.split("\n")) {
    let line = "";
    for (let word of para.split(/\s+/).filter(Boolean)) {
      while (word.length > width) {
        if (line) out.push(line), (line = "");
        out.push(word.slice(0, width));
        word = word.slice(width);
      }
      if (line && line.length + 1 + word.length > width) out.push(line), (line = "");
      line = line ? `${line} ${word}` : word;
    }
    out.push(line);
  }
  return out;
}

export const firstLine = (err: unknown) => (err instanceof Error ? err.message : String(err)).split("\n")[0]!;

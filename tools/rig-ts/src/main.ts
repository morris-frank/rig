#!/usr/bin/env bun
/**
 * rig-ts: the rig menu as an OpenTUI app instead of fzf.
 *
 * Discovery, previews, edit and copy are not reimplemented: they come from
 * `bin/rig` itself (--json, --preview, --edit, --copy), so the two front ends
 * list the same entries and show the same cards. This file is only the screen.
 */
import { parseArgs } from "node:util";
import { existsSync, realpathSync, writeFileSync } from "node:fs";
import { dirname, join } from "node:path";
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

const HELP = `rig-ts: the rig menu, drawn with OpenTUI

Usage: rig-ts [--list | --json]

  rig-ts             browse; enter runs the pick and comes back here
  rig-ts --list      every entry as TSV (same as rig --list)
  rig-ts --json      every entry as JSON (same as rig --json)

Keys
  ↑ ↓ pgup pgdn      move              type   filter
  enter              run, then back    alt-enter  put on the prompt and leave
  ^e                 edit source       ^y     copy name
  esc                clear filter, then leave        ^c  quit

Needs bun. Entries, previews, edit and copy come from bin/rig.
RIG_OUT=<file> receives the alt-enter pick (the zsh rig wrapper's contract).
`;

// tools/rig-ts/src/main.ts -> repo root
const ROOT = join(dirname(realpathSync(import.meta.path)), "..", "..", "..");
const RIG = join(ROOT, "bin", "rig");

type Entry = {
  kind: "tool" | "bin" | "zsh";
  name: string;
  caption: string;
  source: string;
  line: number;
  installed: boolean;
  once: boolean;
};
const id = (e: Entry) => `${e.kind}:${e.name}`;

// ── colour roles (personal register: terracotta, legible on light and dark) ──
const C = {
  accent: RGBA.fromHex("#C96A52"),
  muted: RGBA.fromHex("#8A857C"),
  warn: RGBA.fromHex("#E59D2A"),
  tint: RGBA.fromInts(201, 106, 82, 38), // accent at ~15%, over whatever the ground is
};

// ── data ─────────────────────────────────────────────────────────────────────

async function rig(args: string[], env: Record<string, string> = {}): Promise<string> {
  const p = Bun.spawn(["python3", RIG, ...args], {
    stdin: "ignore",
    stdout: "pipe",
    stderr: "pipe",
    env: { ...process.env, ...env },
  });
  const [out, err] = await Promise.all([new Response(p.stdout).text(), new Response(p.stderr).text()]);
  if ((await p.exited) !== 0) throw new Error(err.trim() || `rig ${args.join(" ")} failed`);
  return out;
}

async function load(): Promise<Entry[]> {
  return JSON.parse(await rig(["--json"])).data as Entry[];
}

/** fzf-ish: every query char in order; tighter and earlier matches score higher. */
function score(q: string, e: Entry): number | null {
  if (!q) return 0;
  const hay = `${e.name} ${e.caption}`.toLowerCase();
  let best = -1;
  for (const term of q.toLowerCase().split(/\s+/).filter(Boolean)) {
    // short terms are typed as prefixes, not abbreviations: "tg" should not match "t…g" across words
    if (term.length <= 3 && !hay.includes(term)) return null;
    let pos = -1, first = -1, gaps = 0;
    for (const ch of term) {
      const next = hay.indexOf(ch, pos + 1);
      if (next < 0) return null;
      if (first < 0) first = next;
      else gaps += next - pos - 1;
      pos = next;
    }
    const s = 1000 - gaps * 10 - first - (e.name.toLowerCase().includes(term) ? 0 : 200);
    best = best < 0 ? s : Math.min(best, s);
  }
  return best;
}

// ── ANSI SGR → StyledText (for rig --preview, which colours with bat) ────────

const ANSI16 = [
  "#000000", "#CD3131", "#0DBC79", "#E5E510", "#2472C8", "#BC3FBC", "#11A8CD", "#E5E5E5",
  "#666666", "#F14C4C", "#23D18B", "#F5F543", "#3B8EEA", "#D670D6", "#29B8DB", "#FFFFFF",
].map((h) => RGBA.fromHex(h));

function ansiToStyled(text: string): StyledText {
  const chunks: TextChunk[] = [];
  let fg: RGBA | undefined, bg: RGBA | undefined, attributes = 0;
  const BOLD = 1, DIM = 2;
  const push = (s: string) => {
    if (!s) return;
    chunks.push({ __isChunk: true, text: s, fg: fg ?? (attributes & DIM ? C.muted : undefined), bg, attributes } as TextChunk);
  };
  // drop OSC (hyperlinks, titles) and non-SGR CSI
  const clean = text.replace(/\x1b\][^\x07\x1b]*(\x07|\x1b\\)/g, "").replace(/\x1b\[[0-9;?]*[A-La-ln-z]/g, "");
  const re = /\x1b\[([0-9;]*)m/g;
  let last = 0;
  for (let m: RegExpExecArray | null; (m = re.exec(clean)); ) {
    push(clean.slice(last, m.index));
    last = re.lastIndex;
    const codes = (m[1] || "0").split(";").map(Number);
    for (let i = 0; i < codes.length; i++) {
      const c = codes[i];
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
        const col = RGBA.fromInts(codes[i + 2], codes[i + 3], codes[i + 4]);
        if (c === 38) fg = col; else bg = col;
        i += 4;
      } else if ((c === 38 || c === 48) && codes[i + 1] === 5) {
        const col = RGBA.fromIndex(codes[i + 2]);
        if (c === 38) fg = col; else bg = col;
        i += 2;
      }
    }
  }
  push(clean.slice(last));
  return new StyledText(chunks);
}

const chunk = (text: string, o: Partial<Omit<TextChunk, "text">> = {}): TextChunk =>
  ({ __isChunk: true, text, ...o }) as TextChunk;

// ── app ──────────────────────────────────────────────────────────────────────

const NAME_WIDTH = 16;

class App {
  entries: Entry[] = [];
  shown: Entry[] = [];
  cursor = 0;
  top = 0;
  previewSeq = 0;
  previewTimer: Timer | undefined;
  busy = false;

  list: BoxRenderable;
  rows: TextRenderable[] = [];
  input: InputRenderable;
  count: TextRenderable;
  scroll: ScrollBoxRenderable;
  preview: TextRenderable;
  status: TextRenderable;

  constructor(readonly r: CliRenderer, readonly done: (pick: Entry | null) => void) {
    const root = new BoxRenderable(r, { flexDirection: "column", width: "100%", height: "100%" });
    r.root.add(root);

    const head = new BoxRenderable(r, { flexDirection: "row", height: 1, paddingLeft: 1, paddingRight: 1 });
    head.add(new TextRenderable(r, { content: new StyledText([chunk("rig › ", { fg: C.accent, attributes: 1 })]) }));
    this.input = new InputRenderable(r, { flexGrow: 1, placeholder: "filter" });
    this.count = new TextRenderable(r, { content: "", fg: C.muted });
    head.add(this.input);
    head.add(this.count);
    root.add(head);

    const body = new BoxRenderable(r, { flexDirection: "row", flexGrow: 1 });
    this.list = new BoxRenderable(r, { flexDirection: "column", flexGrow: 1, flexBasis: 0, paddingTop: 1 });
    this.list.onSizeChange = () => this.layoutRows();
    this.list.onMouseScroll = (ev) => this.move(ev.scroll?.direction === "up" ? -3 : 3);
    this.scroll = new ScrollBoxRenderable(r, {
      width: "45%",
      border: ["left"],
      borderColor: C.muted,
      paddingLeft: 1,
      paddingTop: 1,
    });
    this.preview = new TextRenderable(r, { content: "", wrapMode: "word", width: "100%" });
    this.scroll.add(this.preview);
    body.add(this.list);
    body.add(this.scroll);
    root.add(body);

    this.status = new TextRenderable(r, {
      height: 1,
      paddingLeft: 1,
      content: new StyledText([chunk("enter run · alt-enter to prompt · esc leave · ^e edit · ^y copy", { fg: C.muted })]),
    });
    root.add(this.status);

    this.input.on("input", () => this.filter());
    this.input.focus();
    r.keyInput.on("keypress", (k: KeyEvent) => this.key(k));
  }

  async reload(keep?: string) {
    this.entries = await load();
    this.filter(keep);
  }

  filter(keep?: string) {
    const q = this.input.value.trim();
    const scored = this.entries
      .map((e, i) => ({ e, i, s: score(q, e) }))
      .filter((x) => x.s !== null) as { e: Entry; i: number; s: number }[];
    if (q) scored.sort((a, b) => b.s - a.s || a.i - b.i);
    this.shown = scored.map((x) => x.e);
    const at = keep ? this.shown.findIndex((e) => id(e) === keep) : -1;
    this.cursor = at >= 0 ? at : 0;
    this.top = 0;
    this.count.content = ` ${this.shown.length}/${this.entries.length}`;
    this.layoutRows();
    this.schedulePreview();
  }

  get visible() {
    return Math.max(1, this.list.height - 1);
  }

  layoutRows() {
    const n = this.visible;
    while (this.rows.length < n) {
      const i = this.rows.length;
      const t = new TextRenderable(this.r, { height: 1, content: "" });
      t.onMouseDown = () => {
        if (this.top + i < this.shown.length) this.select(this.top + i);
      };
      this.rows.push(t);
      this.list.add(t);
    }
    while (this.rows.length > n) this.list.remove(this.rows.pop()!);
    this.paint();
  }

  paint() {
    const n = this.visible;
    if (this.cursor < this.top) this.top = this.cursor;
    if (this.cursor >= this.top + n) this.top = this.cursor - n + 1;
    const w = this.list.width;
    this.rows.forEach((row, i) => {
      const e = this.shown[this.top + i];
      if (!e) {
        row.content = i === 0 && !this.shown.length ? new StyledText([chunk("  ○ nothing matches", { fg: C.muted })]) : "";
        return;
      }
      const on = this.top + i === this.cursor;
      const name = e.name.length > NAME_WIDTH ? e.name.slice(0, NAME_WIDTH - 1) + "…" : e.name.padEnd(NAME_WIDTH);
      let note = e.caption || "—";
      const room = w - 2 - 4 - 2 - NAME_WIDTH - 2 - (e.installed ? 0 : 15);
      if (note.length > room) note = room > 1 ? note.slice(0, room - 1) + "…" : "";
      const bg = on ? C.tint : undefined;
      const chunks = [
        chunk(on ? "▌ " : "  ", { fg: C.accent, bg }),
        chunk(e.kind.padEnd(4), { fg: C.muted, bg }),
        chunk("  ", { bg }),
        chunk(name, { attributes: on ? 1 : 0, bg }),
        chunk("  ", { bg }),
        chunk(note, { fg: C.muted, bg }),
      ];
      if (!e.installed) chunks.push(chunk("  · not on PATH", { fg: C.warn, bg }));
      const used = chunks.reduce((a, c) => a + c.text.length, 0);
      if (on && used < w) chunks.push(chunk(" ".repeat(w - used), { bg }));
      row.content = new StyledText(chunks);
    });
  }

  select(i: number) {
    if (!this.shown.length) return;
    this.cursor = Math.max(0, Math.min(this.shown.length - 1, i));
    this.paint();
    this.schedulePreview();
  }

  move(d: number) {
    this.select(this.cursor + d);
  }

  get current(): Entry | undefined {
    return this.shown[this.cursor];
  }

  schedulePreview() {
    clearTimeout(this.previewTimer);
    this.previewTimer = setTimeout(() => this.loadPreview(), 60);
  }

  async loadPreview() {
    const e = this.current;
    const seq = ++this.previewSeq;
    if (!e) {
      this.preview.content = "";
      return;
    }
    try {
      const cols = String(Math.max(20, this.scroll.width - 3));
      const out = await rig(["--preview", id(e)], { COLUMNS: cols, FORCE_COLOR: "1" });
      if (seq !== this.previewSeq) return;
      this.preview.content = ansiToStyled(out);
      this.scroll.scrollTop = 0;
    } catch (err) {
      if (seq === this.previewSeq) this.preview.content = new StyledText([chunk(String(err), { fg: C.warn })]);
    }
  }

  flash(msg: string) {
    this.status.content = new StyledText([chunk(msg, { fg: C.accent })]);
    setTimeout(() => {
      this.status.content = new StyledText([
        chunk("enter run · alt-enter to prompt · esc leave · ^e edit · ^y copy", { fg: C.muted }),
      ]);
    }, 1500);
  }

  /** Hand the terminal to `argv`, wait for it, take the screen back. */
  async outside(argv: string[], announce?: string): Promise<number> {
    this.busy = true;
    await this.r.suspend();
    if (announce) process.stderr.write(`\x1b[2m→ ${announce}\x1b[0m\n`);
    const p = Bun.spawn(argv, { stdio: ["inherit", "inherit", "inherit"] });
    const onInt = () => {}; // ^C belongs to the child; rig only waits
    process.on("SIGINT", onInt);
    const code = await p.exited;
    process.off("SIGINT", onInt);
    if (announce) process.stderr.write(`\x1b[2m← ${announce} · ${code === 0 ? "ok" : `exit ${code}`}\x1b[0m\n`);
    await this.r.resume();
    this.busy = false;
    return code;
  }

  argv(e: Entry): string[] | null {
    if (e.kind === "zsh") return ["zsh", "-ic", e.name];
    return Bun.which(e.name) ? [e.name] : null;
  }

  async run(e: Entry) {
    const argv = this.argv(e);
    if (!argv) return this.flash(`${e.name} is not on PATH; run relink or brew install it`);
    if (e.once) {
      // No exec in bun: the closest is to leave the screen for good and pass the exit code through.
      this.r.destroy();
      await this.r.closed;
      process.stderr.write(`\x1b[2m→ ${e.name}\x1b[0m\n`);
      const p = Bun.spawn(argv, { stdio: ["inherit", "inherit", "inherit"] });
      process.on("SIGINT", () => {});
      process.exit(await p.exited);
    }
    await this.outside(argv, e.name);
    await this.reload(id(e));
  }

  key(k: KeyEvent) {
    if (this.busy) return;
    const e = this.current;
    const enter = k.name === "return" || k.name === "enter";
    if (enter && (k.meta || k.option)) {
      if (e) this.done(e);
    } else if (enter) {
      if (e) void this.run(e);
    } else if (k.name === "up" || (k.ctrl && k.name === "p")) this.move(-1);
    else if (k.name === "down" || (k.ctrl && k.name === "n")) this.move(1);
    else if (k.name === "pageup") this.move(-this.visible);
    else if (k.name === "pagedown") this.move(this.visible);
    else if (k.name === "escape") {
      if (this.input.value) {
        this.input.value = "";
        this.filter();
      } else this.done(null);
    } else if (k.ctrl && k.name === "e" && e) {
      void this.outside(["python3", RIG, "--edit", id(e)]).then(() => this.reload(id(e)));
    } else if (k.ctrl && k.name === "y" && e) {
      void rig(["--copy", id(e)]).then(() => this.flash(`copied ${e.name}`));
    } else return;
    k.preventDefault();
  }
}

// ── main ─────────────────────────────────────────────────────────────────────

async function main() {
  let a;
  try {
    a = parseArgs({ options: { list: { type: "boolean" }, json: { type: "boolean", short: "j" }, help: { type: "boolean", short: "h" } } });
  } catch (err) {
    process.stderr.write(`ERR ${(err as Error).message}\n\n${HELP}`);
    process.exit(2);
  }
  if (a.values.help) return void process.stdout.write(HELP);
  if (a.values.list) return void process.stdout.write(await rig(["--list"]));
  if (a.values.json) return void process.stdout.write(await rig(["--json"]));
  if (!process.stdin.isTTY || !existsSync("/dev/tty")) {
    process.stderr.write("ERR not a tty; use --list or --json\n");
    process.exit(2);
  }

  const entries = await load(); // fail before the screen is taken
  const r = await createCliRenderer({ exitOnCtrlC: false, useMouse: true, screenMode: "alternate-screen" });
  let finish!: (pick: Entry | null) => void;
  const picked = new Promise<Entry | null>((res) => (finish = res));
  const app = new App(r, finish);
  r.keyInput.on("keypress", (k: KeyEvent) => {
    if (k.ctrl && k.name === "c") finish(null);
  });
  app.entries = entries;
  app.filter();

  const pick = await picked;
  r.destroy();
  await r.closed;
  if (!pick) process.exit(130);
  if (process.env.RIG_OUT) writeFileSync(process.env.RIG_OUT, pick.name);
  else process.stdout.write(pick.name + "\n");
  process.stderr.write(`\x1b[2m→ ${pick.name}\x1b[0m\n`);
}

main().catch((err) => {
  process.stderr.write(`ERR ${err instanceof Error ? err.message : err}\n`);
  process.exit(1);
});

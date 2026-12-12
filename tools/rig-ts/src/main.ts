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
  BOLD,
  BoxRenderable,
  C,
  Footer,
  RGBA,
  InputRenderable,
  ListView,
  ScrollBoxRenderable,
  TextRenderable,
  ansiToStyled,
  capture,
  chunk,
  createCliRenderer,
  isEnter,
  outside,
  pad,
  fit,
  styled,
  teardown,
  type CliRenderer,
  type KeyEvent,
} from "tui-kit";

const HELP = `rig-ts: the rig menu, drawn with OpenTUI

Usage: rig-ts [--list | --json]

  rig-ts             browse; enter runs the pick and comes back here
  rig-ts --list      every entry as TSV (same as rig --list)
  rig-ts --json      every entry as JSON (same as rig --json)

Keys
  ↑ ↓ pgup pgdn      move              type   filter names
  enter              run, then back    alt-enter  put on the prompt and leave
  ^e                 edit source       ^y     copy name
  ^s                 filter names / everything (captions too)
  esc                clear filter, then leave        ^c  quit

The list and the card sit side by side from 110 columns, stacked below that.

Needs bun. Entries, previews, edit and copy come from bin/rig.
RIG_OUT=<file> receives the alt-enter pick (the zsh rig wrapper's contract).
`;
const LEGEND = "enter run · alt-enter to prompt · esc leave · ^e edit · ^y copy · ^s names/all";
const WIDE = 110; // side by side from here, stacked below

// tools/rig-ts/src/main.ts -> repo root
const ROOT = join(dirname(realpathSync(import.meta.path)), "..", "..", "..");
const RIG = join(ROOT, "bin", "rig");

type Kind = "tool" | "timer" | "repo" | "bin" | "zsh";
type Entry = {
  kind: Kind;
  name: string;
  caption: string;
  source: string;
  line: number;
  installed: boolean;
  once: boolean;
  state: "" | "active" | "paused" | "failed";
  detail: string;
  icon: string;
  prompt: string; // what alt-enter puts on the prompt
};

// The same inks bin/rig paints its fzf rows with.
const KIND_INK: Record<Kind, RGBA> = {
  tool: C.accent,
  timer: RGBA.fromHex("#5E8C7A"),
  repo: RGBA.fromHex("#8A6FB0"),
  bin: RGBA.fromHex("#3F86A8"),
  zsh: C.muted,
};
const STATE: Record<string, [string, RGBA]> = {
  active: ["\u25cf", C.positive],
  paused: ["\u25cc", C.warning],
  failed: ["\u2717", C.negative],
};
const id = (e: Entry) => `${e.kind}:${e.name}`;

const rig = (args: string[], env: Record<string, string> = {}) => capture(["python3", RIG, ...args], { env });
const load = async () => JSON.parse(await rig(["--json"])).data as Entry[];

/** fzf-ish: every query char in order; tighter and earlier matches score higher.
 *  Names only unless `all`, so a letter or two lands on a tool rather than on every caption holding it. */
function score(q: string, e: Entry, all: boolean): number | null {
  if (!q) return 0;
  const hay = (all ? `${e.name} ${e.caption} ${e.detail}` : e.name).toLowerCase();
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

const NAME_WIDTH = 22;

function paintEntry(e: Entry, on: boolean, w: number) {
  const tail = e.installed ? "" : "  · not on PATH";
  const room = w - 2 - NAME_WIDTH - 1 - tail.length;
  const head = [
    chunk(e.icon + " ", { fg: KIND_INK[e.kind] }),
    chunk(pad(e.name, NAME_WIDTH), { attributes: on ? BOLD : 0 }),
    chunk(" "),
  ];
  if (e.kind === "timer") {
    const [glyph, ink] = STATE[e.state] ?? STATE.active;
    return [...head, chunk(glyph + " ", { fg: ink }), chunk(fit(e.detail, room - 2), { fg: C.muted })];
  }
  const note = e.detail ? `${e.caption || "—"} · ${e.detail}` : e.caption || "—";
  return [...head, chunk(fit(note, room), { fg: C.muted }), ...(tail ? [chunk(tail, { fg: C.warning })] : [])];
}

class App {
  entries: Entry[] = [];
  previewSeq = 0;
  previewTimer: Timer | undefined;
  busy = false;
  all = false; // ^s: match captions as well as names

  list: ListView<Entry>;
  body: BoxRenderable;
  prompt: TextRenderable;
  input: InputRenderable;
  count: TextRenderable;
  scroll: ScrollBoxRenderable;
  preview: TextRenderable;
  footer: Footer;

  constructor(readonly r: CliRenderer, readonly done: (pick: Entry | null) => void) {
    const root = new BoxRenderable(r, { flexDirection: "column", width: "100%", height: "100%" });
    r.root.add(root);

    const head = new BoxRenderable(r, { flexDirection: "row", height: 1, paddingLeft: 1, paddingRight: 1 });
    this.prompt = new TextRenderable(r, { content: "" });
    head.add(this.prompt);
    this.input = new InputRenderable(r, { flexGrow: 1, placeholder: "filter" });
    this.count = new TextRenderable(r, { content: "", fg: C.muted });
    head.add(this.input);
    head.add(this.count);
    root.add(head);

    this.body = new BoxRenderable(r, { flexDirection: "row", flexGrow: 1, paddingTop: 1 });
    this.list = new ListView(r, paintEntry);
    this.list.empty = "○ nothing matches";
    this.list.onChange = () => this.schedulePreview();
    this.scroll = new ScrollBoxRenderable(r, { borderColor: C.muted, paddingLeft: 1 });
    this.preview = new TextRenderable(r, { content: "", wrapMode: "word", width: "100%" });
    this.scroll.add(this.preview);
    this.body.add(this.list.box);
    this.body.add(this.scroll);
    root.add(this.body);
    this.layout(r.width);
    r.on("resize", (w: number) => this.layout(w));
    this.paintPrompt();

    this.footer = new Footer(r, LEGEND);
    root.add(this.footer.text);

    this.input.on("input", () => this.filter());
    this.input.focus();
    r.keyInput.on("keypress", (k: KeyEvent) => this.key(k));
  }

  /** Side by side when wide; otherwise the card goes below and takes most of the height. */
  layout(width: number) {
    const wide = width >= WIDE;
    this.body.flexDirection = wide ? "row" : "column";
    if (wide) {
      this.list.box.flexGrow = 1;
      this.scroll.width = "55%";
      this.scroll.height = "100%";
      this.scroll.border = ["left"];
      this.scroll.paddingTop = 0;
    } else {
      this.list.box.flexGrow = 2;
      this.scroll.width = "100%";
      this.scroll.height = "60%";
      this.scroll.border = ["top"];
      this.scroll.paddingTop = 0;
    }
    this.schedulePreview();
  }

  paintPrompt() {
    this.prompt.content = styled(chunk(this.all ? "rig all › " : "rig › ", { fg: C.accent, attributes: BOLD }));
  }

  async reload(keep?: string) {
    this.entries = await load();
    this.filter(keep);
  }

  filter(keep?: string) {
    const q = this.input.value.trim();
    const scored = this.entries
      .map((e, i) => ({ e, i, s: score(q, e, this.all) }))
      .filter((x): x is { e: Entry; i: number; s: number } => x.s !== null);
    if (q) scored.sort((a, b) => b.s - a.s || a.i - b.i);
    const shown = scored.map((x) => x.e);
    this.count.content = ` ${shown.length}/${this.entries.length}`;
    this.list.set(shown, keep ? Math.max(0, shown.findIndex((e) => id(e) === keep)) : 0);
  }

  schedulePreview() {
    clearTimeout(this.previewTimer);
    this.previewTimer = setTimeout(() => this.loadPreview(), 60);
  }

  async loadPreview() {
    const e = this.list.current;
    const seq = ++this.previewSeq;
    if (!e) return void (this.preview.content = "");
    try {
      const cols = String(Math.max(20, this.scroll.width - 3));
      const out = await rig(["--preview", id(e)], { COLUMNS: cols });
      if (seq !== this.previewSeq) return;
      this.preview.content = ansiToStyled(out);
      this.scroll.scrollTop = 0;
    } catch (err) {
      if (seq === this.previewSeq) this.preview.content = styled(chunk(String(err), { fg: C.warning }));
    }
  }

  async around(task: () => Promise<unknown>) {
    this.busy = true;
    try {
      await task();
    } finally {
      this.busy = false;
    }
  }

  async run(e: Entry) {
    if (!e.installed) return this.footer.flash(`${e.name} is not on PATH; run relink or brew install it`, "error");
    // bin/rig runs it, so a timer, a repo CLI run from its checkout and a zsh function all go one way
    const argv = ["python3", RIG, "--run", id(e)];
    if (e.once) {
      // No exec in bun: the closest is to leave the screen for good and pass the exit code through.
      await teardown(this.r);
      process.stderr.write(`\x1b[2m→ ${e.name}\x1b[0m\n`);
      process.on("SIGINT", () => {});
      process.exit(await Bun.spawn(argv, { stdio: ["inherit", "inherit", "inherit"] }).exited);
    }
    await this.around(async () => {
      await outside(this.r, argv, e.name);
      await this.reload(id(e));
    });
  }

  key(k: KeyEvent) {
    if (this.busy) return;
    const e = this.list.current;
    if (isEnter(k) && (k.meta || k.option)) {
      if (e) this.done(e);
    } else if (isEnter(k)) {
      if (e) void this.run(e);
    } else if (this.list.key(k)) {
      // moved
    } else if (k.name === "escape") {
      if (this.input.value) {
        this.input.value = "";
        this.filter();
      } else this.done(null);
    } else if (k.ctrl && k.name === "e" && e) {
      void this.around(async () => {
        await outside(this.r, ["python3", RIG, "--edit", id(e)]);
        await this.reload(id(e));
      });
    } else if (k.ctrl && k.name === "s") {
      this.all = !this.all;
      this.paintPrompt();
      this.filter(e && id(e));
    } else if (k.ctrl && k.name === "y" && e) {
      void rig(["--copy", id(e)]).then(() => this.footer.flash(`copied ${e.name}`));
    } else return;
    k.preventDefault();
  }
}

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
  await teardown(r);
  if (!pick) process.exit(130);
  const text = pick.prompt || pick.name;
  if (process.env.RIG_OUT) writeFileSync(process.env.RIG_OUT, text);
  else process.stdout.write(text + "\n");
  process.stderr.write(`\x1b[2m→ ${text}\x1b[0m\n`);
  process.exit(0); // a preview may still be in flight
}

main().catch((err) => {
  process.stderr.write(`ERR ${err instanceof Error ? err.message : err}\n`);
  process.exit(1);
});

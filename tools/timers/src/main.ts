#!/usr/bin/env bun
/**
 * timers: view, edit, pause, run and delete your own scheduled jobs (launchd agents + crontab).
 */
import { existsSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import {
  BOLD,
  C,
  EXIT,
  InputRenderable,
  PickerApp,
  ask,
  chunk,
  cli,
  die,
  fit,
  inherit,
  interactive,
  pad,
  run,
  say,
  spin,
  type Action,
  type KeyEvent,
  type TextChunk,
} from "tui-kit";
import { MARK_GLYPH, ROLES, card, markOf, rowLine, whenText } from "./card";
import {
  HOME,
  TIMING_PROMPT,
  allJobs,
  applyCommand,
  applyTiming,
  cacheKey,
  cachedNames,
  createJob,
  editable,
  find,
  humanSchedule,
  kindAndCommand,
  labels,
  llm,
  logPaths,
  normaliseTiming,
  openDetached,
  readCache,
  remove,
  runNow,
  slugify,
  timingReadback,
  togglePause,
  type Job,
  type Timing,
} from "./jobs";
import { split as shSplit } from "./py";

const HELP = `timers: view, edit, pause, run and delete your own scheduled jobs (launchd agents + crontab)

Usage: timers [--rows | --preview ID | --run ID | --pause ID | --timing ID | --edit ID | --delete ID [-y] | --new]

  timers               browse: type to filter, the job card beside the list
  timers --rows        every job as TSV: id, then the list line (mark, name, last run, schedule)
  timers --preview ID  the job card for one job
  timers --run ID      run it now                      timers --pause ID   pause or resume it
  timers --timing ID   retime it in plain words        timers --edit ID    edit its command or prompt
  timers --delete ID   delete it (asks; -y to skip)    timers --new        add a job

  -y, --yes            --delete without asking (needed when there is no terminal)
  -h, --help           this help

IDs are the first column of --rows: launchd:<label> or cron:<line index>.

Only bespoke jobs are listed: LaunchAgents with a schedule (StartCalendarInterval,
StartInterval, WatchPaths) minus vendor prefixes, plus crontab lines. Timings are typed
in plain words and rewritten by \`llm\`; list names are predicted by \`llm\` and cached
in ~/.cache/timers/labels.json. New jobs are written to ~/Library/LaunchAgents, or to
$TIMERS_AGENTS_DIR (say, a dotfiles repo) and symlinked in; $TIMERS_LABEL_PREFIX
prefixes their labels (default \`local.\`). Edits open in zed when it is installed
(save and close the tab to apply; the log opens beside it), else in $VISUAL / $EDITOR.

Keys
  enter        run now                             ^e / e      edit the command or prompt
  ^t / t       change the timing, in plain words   ^p / space  pause / resume
  ^n / n       new job                             ^x / d      delete (asks)
  ^r / r       refresh                             type        filter
  esc          clear filter, then keys mode        ?           all keys (keys mode)
  q / ^c       quit
`;

// ── asking: one flow, two front ends (the screen, or a plain terminal) ───────

type UI = {
  input(q: string, initial?: string): Promise<string | null>;
  confirm(q: string, destructive: boolean): Promise<boolean>;
  choose(q: string, options: string[]): Promise<number | null>;
  /** hand the terminal to an editor and come back */
  terminal(argv: string[], announce: string): Promise<number>;
  /** slow work with a spinner; throws on failure */
  work<R>(label: string, p: Promise<R>): Promise<R>;
};

const nonEmpty = (v: string | null) => (v && v.trim() ? v.trim() : null);

const plainUI: UI = {
  input: async (q, initial) => nonEmpty(await ask.input(q, initial)),
  confirm: (q, destructive) => ask.confirm(q, { destructive }),
  choose: (q, options) => ask.choose(q, options),
  terminal: (argv, announce) => (say.arrow(announce), inherit(argv)),
  work: (label, p) => spin(label, p),
};

const screenUI = (app: PickerApp<Job>): UI => ({
  input: async (q, initial) => nonEmpty(await app.prompt(q, initial)),
  confirm: (q, destructive) => app.confirm(q, { destructive }),
  choose: (q, options) => app.choose(q, options),
  terminal: (argv, announce) => app.outside(argv, announce),
  work: (label, p) => app.footer.task(label, p),
});

/** Edit text in a temp file; zed's --wait returns once the tab is closed, so the save can be read back. */
async function editText(ui: UI, text: string, suffix: string): Promise<string> {
  const dir = mkdtempSync(join(tmpdir(), "timers-"));
  const file = join(dir, `edit${suffix}`);
  writeFileSync(file, text);
  try {
    const zed = !!Bun.which("zed");
    const editor = zed ? ["zed", "--new", "--wait"] : shSplit(process.env.VISUAL || process.env.EDITOR || "vi");
    await ui.terminal([...editor, file], zed ? "editing in zed · save and close the tab to apply" : `editing in ${editor[0]}`);
    return readFileSync(file, "utf8");
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
}

async function askTiming(ui: UI, current: string): Promise<Timing | null> {
  const text = await ui.input(`When should it run? (now: ${current}; e.g. weekdays at 8am, every 20 minutes)`);
  if (!text) return null;
  const t = normaliseTiming(await ui.work("rewriting the timing with llm", llm(TIMING_PROMPT + current, text)));
  return (await ui.confirm(timingReadback(t), false)) ? t : null;
}

/** Returns a one-line result, or null when nothing was changed. */
async function editTiming(ui: UI, j: Job): Promise<string | null> {
  const t = await askTiming(ui, humanSchedule(j));
  if (!t) return null;
  await ui.work("saving", applyTiming(j, t));
  return `retimed · ${t.human}`;
}

async function editCommand(ui: UI, j: Job): Promise<string | null> {
  const logs = logPaths(j).filter((p) => existsSync(p));
  if (logs.length && Bun.which("zed")) openDetached(["zed", "--new", ...logs]); // for reading only, not waited on
  const { text, suffix } = editable(j);
  const edited = await editText(ui, text, suffix);
  return (await ui.work("saving", applyCommand(j, edited))) ? `saved ${kindAndCommand(j)[0]}` : null;
}

async function newJob(ui: UI): Promise<string | null> {
  const kinds = ["claude prompt", "shell command"] as const;
  const k = await ui.choose("New job", [...kinds]);
  if (k === null) return null;
  const name = await ui.input("Short name, becomes the label (e.g. weekly-pipeline-digest)");
  if (!name) return null;
  if (!slugify(name)) throw new Error(`"${name}" has no letters or digits for a label`);
  const cwd = await ui.input("Working directory", HOME);
  if (!cwd) return null;
  const timing = await askTiming(ui, "none yet");
  if (!timing) return null;
  const kind = kinds[k]!;
  const body = (await editText(ui, "", kind === "claude prompt" ? ".md" : ".sh")).trim();
  if (!body) return null;
  const label = await ui.work("loading the new job", createJob({ kind, name, cwd, timing, body }));
  return `added ${label}`;
}

// ── the screen ───────────────────────────────────────────────────────────────

const NAME_W = 32;
const WHEN_W = 10;
const markColour = { paused: C.warning, failed: C.negative, ok: C.positive };

/**
 * Kit workaround: PickerApp's modal handler calls preventDefault on every key, and global
 * listeners run before renderable ones, so the text field of app.prompt() never sees a key. While
 * a prompt's field has focus, hand it each key first (the kit's preventDefault then stops the
 * field's own handler, so nothing is typed twice). Escape and enter stay with the modal.
 */
function feedPrompt(app: PickerApp<Job>, k: KeyEvent) {
  const f = app.r.currentFocusedRenderable;
  if (!(f instanceof InputRenderable) || f === app.input) return;
  if (k.name === "escape" || k.name === "return" || k.name === "enter" || (k.ctrl && k.name === "c")) return;
  f.handleKeyPress(k);
}

async function screen() {
  let names = new Map<string, string>();
  const asked = new Set<string>(); // cache keys already sent to llm this session
  let app!: PickerApp<Job>;
  let lastKey: KeyEvent | undefined; // which key fired an action, for the one key that means two things

  /** Name the jobs the cache does not know yet, in the background, then repaint. */
  const nameMissing = (unnamed: Job[]) => {
    const missing = unnamed.filter((j) => !asked.has(cacheKey(j)));
    if (!missing.length || !Bun.which("llm")) return;
    missing.forEach((j) => asked.add(cacheKey(j)));
    void app.task("naming jobs", labels(missing)).then((got) => {
      if (!got) return;
      for (const [id, n] of got) names.set(id, n);
      app.setItems([...app.items]);
    });
  };

  const after = (verb: (ui: UI, j: Job) => Promise<string | null>) => async (j: Job, a: PickerApp<Job>) => {
    const msg = await verb(screenUI(a), j);
    await a.reload();
    if (msg) a.flash(msg);
  };

  const pause = (j: Job, a: PickerApp<Job>) =>
    a.task(j.paused ? "resuming" : "pausing", togglePause(j), `${j.paused ? "resumed" : "paused"} ${names.get(j.id) ?? j.label}`).then(() => a.reload());

  const actions: Action<Job>[] = [
    {
      keys: ["enter"],
      label: "run now",
      run: (j, a) => a.task("starting", runNow(j), `started ${names.get(j.id) ?? j.label}`).then(() => setTimeout(() => void a.reload(), 800)),
    },
    // ^g / alt-g were the old keys (Claude Code's "open in editor"); kept as aliases
    { keys: ["ctrl+e", "e", "ctrl+g", "alt+g"], label: "edit", run: after(editCommand) },
    { keys: ["ctrl+t", "t"], label: "timing", run: after(editTiming) },
    {
      // space types a space while the filter is focused, so it pauses only in keys mode
      keys: ["ctrl+p", "space"],
      label: "pause",
      needsItem: false,
      run: (j, a) => (a.filtering && lastKey?.name === "space" ? a.input!.insertText(" ") : j ? pause(j, a) : undefined),
    },
    { keys: ["ctrl+n", "n"], label: "new", needsItem: false, run: after((ui) => newJob(ui)) },
    {
      keys: ["ctrl+x", "d"],
      label: "delete",
      run: async (j, a) => {
        if (!(await a.confirm(`Delete ${j.label}?`))) return;
        await a.task("deleting", remove(j), `deleted ${names.get(j.id) ?? j.label}${j.src === "launchd" ? " · plist in the Trash" : ""}`);
        await a.reload();
      },
    },
    { keys: ["ctrl+r", "r"], label: "refresh", legend: false, needsItem: false, run: (_j, a) => a.reload() },
  ];

  const row = (j: Job, on: boolean, w: number): TextChunk[] => {
    const m = markOf(j);
    const nameW = Math.max(12, Math.min(NAME_W, w - 2 - WHEN_W - 2 - 16));
    return [
      chunk(MARK_GLYPH[m] + " ", { fg: markColour[m] }),
      chunk(pad(names.get(j.id) ?? j.label, nameW), { attributes: on ? BOLD : 0 }),
      chunk("  " + pad(whenText(j), WHEN_W), { fg: C.muted }),
      chunk("  " + fit(humanSchedule(j), w - 2 - nameW - 2 - WHEN_W - 2), { fg: C.muted }),
    ];
  };

  await PickerApp.run<Job>({
    name: "timers",
    load: async () => {
      const jobs = await allJobs();
      const cache = readCache();
      names = cachedNames(jobs, cache);
      queueMicrotask(() => nameMissing(jobs.filter((j) => !(cacheKey(j) in cache))));
      return jobs;
    },
    id: (j) => j.id,
    row,
    filterText: (j) => {
      const n = names.get(j.id) ?? j.label;
      return { text: `${n} ${j.label} ${humanSchedule(j)} ${kindAndCommand(j)[1].slice(0, 300)}`, primary: n };
    },
    status: (a) => {
      const paused = a.items.filter((j) => j.paused).length;
      const failed = a.items.filter((j) => markOf(j) === "failed").length;
      const out: TextChunk[] = [];
      if (paused) out.push(chunk(`${paused} paused`, { fg: C.warning }));
      if (failed) out.push(chunk(`${out.length ? " · " : ""}${failed} failed`, { fg: C.negative }));
      return out;
    },
    preview: (j) => card(j, ROLES),
    previewSide: "right",
    previewSize: "55%",
    actions,
    empty: "○ no scheduled jobs of your own",
    help:
      "Timings are typed in plain words and rewritten by llm, read back, and applied on enter.\n" +
      "Pause boots out and disables a launchd job, or comments out a cron line.\n" +
      "Delete moves the plist to the Trash. Edit opens zed (close the tab to apply).",
    ready: (a) => {
      app = a;
      a.r.keyInput.prependListener("keypress", (k: KeyEvent) => {
        lastKey = k;
        feedPrompt(a, k);
      });
      a.focusFilter(); // repaints the legend for filter mode
    },
  });
}

// ── main ─────────────────────────────────────────────────────────────────────

async function jobOrDie(id: string): Promise<Job> {
  return (await find(id)) ?? die(`no job ${id}`, EXIT.failed, "the ids are the first column of `timers --rows`");
}

/** An interactive flag needs a terminal: there is nothing to ask without one. */
const needTty = (flag: string) => {
  if (!interactive()) die(`${flag} asks questions and there is no terminal`, EXIT.usage);
};

run(async () => {
  const { values: v } = cli(HELP, {
    rows: { type: "boolean" },
    preview: { type: "string" },
    run: { type: "string" },
    pause: { type: "string" },
    timing: { type: "string" },
    edit: { type: "string" },
    delete: { type: "string" },
    new: { type: "boolean" },
    yes: { type: "boolean", short: "y" },
  });

  if (v.rows) {
    const jobs = await allJobs();
    const names = await labels(jobs);
    process.stdout.write(jobs.map((j) => rowLine(j, names.get(j.id)!) + "\n").join(""));
    return;
  }
  if (v.preview !== undefined) return void process.stdout.write(await card(await jobOrDie(v.preview)));
  if (v.run !== undefined) return runNow(await jobOrDie(v.run));
  if (v.pause !== undefined) return togglePause(await jobOrDie(v.pause));
  if (v.delete !== undefined) {
    const j = await jobOrDie(v.delete);
    if (!v.yes) {
      if (!interactive()) die(`not a tty; pass -y to delete ${j.label}`, EXIT.usage);
      if (!(await ask.confirm(`Delete ${j.label}?`))) process.exit(EXIT.declined);
    }
    const moved = await remove(j);
    if (moved) process.stdout.write(moved + "\n");
    return;
  }
  if (v.timing !== undefined) {
    const j = await jobOrDie(v.timing);
    needTty("--timing");
    const msg = await editTiming(plainUI, j);
    if (msg) say.ok(msg);
    return;
  }
  if (v.edit !== undefined) {
    const j = await jobOrDie(v.edit);
    needTty("--edit");
    const msg = await editCommand(plainUI, j);
    if (msg) say.ok(msg);
    return;
  }
  if (v.new) {
    needTty("--new");
    const msg = await newJob(plainUI);
    if (msg) say.ok(msg);
    return;
  }
  if (!interactive()) die("not a tty; use --rows or --preview ID", EXIT.usage);
  await screen();
});

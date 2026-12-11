#!/usr/bin/env bun
/**
 * rig: one menu over everything this repo puts on the command line.
 */
import { realpathSync, writeFileSync, readFileSync } from "node:fs";
import { dirname, join } from "node:path";
import {
  BOLD,
  C,
  EXIT,
  PickerApp,
  capture,
  chunk,
  cli,
  copy,
  die,
  editorArgv,
  emitJson,
  fit,
  inherit,
  interactive,
  pad,
  paint,
  run,
  say,
  teardown,
  type Action,
} from "tui-kit";
import { entries, entryId, shellEnd, type Entry } from "./discover";

const HELP = `rig: one menu over everything this repo puts on the command line

Usage: rig [--list | --json]

  rig                 browse; enter runs the pick and comes back, alt-enter puts it on the prompt
  rig --list          every entry as TSV: kind, name, caption, source
  rig --json          the same as one JSON object

Nothing is listed by hand. Entries are discovered on every run:

  tool   tools/<name>, installed by a Formula/*.rb: caption is the formula's desc
  bin    bin/<name> executables: caption is the header comment or docstring
  zsh    functions and aliases in home/.zshrc and config/shell/*.zsh that have
         a comment directly above them (or wrap a commented _helper)

So to put something in the menu, give it a one-line comment. To keep it out, don't.

Keys
  enter        run it, then come back here       alt-enter   put it on the prompt and leave
  ^e / e       edit its source                    ^y / y      copy its name
  type         filter                             esc         clear filter, then keys mode
  ?            all keys (keys mode)               q / ^c      quit

An entry that should not come back (it hands the terminal over for good, like an agent
session) carries a \`# rig: once\` comment line: in a bin/ script's header, a Formula, or the
comment block above a zsh function. Enter then runs it in rig's place.

Without the zsh wrapper, alt-enter prints the command on stdout; RIG_OUT=<file> writes it
there instead (the wrapper uses that so the pick lands on the prompt).
`;

// tools/rig/src/main.ts -> repo root
const ROOT = join(dirname(realpathSync(import.meta.path)), "..", "..", "..");

const NAME_WIDTH = 16;

function row(e: Entry, on: boolean, w: number) {
  const tail = e.installed ? "" : "  · not on PATH";
  return [
    chunk(e.kind.padEnd(4), { fg: C.muted }),
    chunk("  "),
    chunk(pad(e.name, NAME_WIDTH), { attributes: on ? BOLD : 0 }),
    chunk("  "),
    chunk(fit(e.caption || "—", w - 4 - 2 - NAME_WIDTH - 2 - tail.length), { fg: C.muted }),
    ...(tail ? [chunk(tail, { fg: C.warning })] : []),
  ];
}

// ── preview: a card, then the definition, --help, or the source ─────────────

async function bat(path: string, lang: string | null, start: number, end: number | null, width: number): Promise<string> {
  if (Bun.which("bat")) {
    const argv = ["bat", "--color=always", "--style=plain", "--paging=never", `--terminal-width=${width}`, "--line-range", `${start}:${end ?? ""}`];
    if (lang) argv.push("-l", lang);
    try {
      return await capture([...argv, path]);
    } catch {}
  }
  return readFileSync(path, "utf8").split("\n").slice(start - 1, end ?? undefined).join("\n");
}

async function preview(e: Entry, width: number): Promise<string> {
  const f = (s: string) => paint.faint(s, process.stdout);
  const path = join(ROOT, e.source);
  const runs = e.kind === "zsh" ? "zsh function or alias" : Bun.which(e.name) ?? "not on PATH";
  const out = [
    paint.bold(e.name, process.stdout),
    f(e.source + (e.kind === "zsh" ? `:${e.line}` : "")),
    "",
    ...(e.caption ? [e.caption, ""] : []),
    `${f("kind   ")}${e.kind}`,
    `${f("runs   ")}${runs}`,
    `${f("enter  ")}${e.once ? "runs it and leaves rig" : "runs it, then back here"}`,
    "",
  ];
  if (e.kind === "zsh") {
    out.push(f("── definition ──"), await bat(path, "zsh", e.line, shellEnd(readFileSync(path, "utf8"), e.line), width));
  } else if (e.kind === "tool" && e.installed) {
    // Every formula's test asserts --help, so it is safe to run; a bin/ script may not parse flags.
    out.push(f(`── ${e.name} --help ──`));
    const p = Bun.spawn([e.name, "--help"], { stdin: "ignore", stdout: "pipe", stderr: "pipe", env: { ...process.env, COLUMNS: String(width) } });
    const timer = setTimeout(() => p.kill(), 5000);
    const [o, er] = await Promise.all([new Response(p.stdout).text(), new Response(p.stderr).text()]);
    clearTimeout(timer);
    out.push(p.signalCode ? f("--help did not return in 5 s") : o + er);
  } else {
    out.push(f("── source ──"), await bat(path, null, 1, 60, width));
  }
  return out.join("\n");
}

// ── running ──────────────────────────────────────────────────────────────────

const argvFor = (e: Entry): string[] | null => (e.kind === "zsh" ? ["zsh", "-ic", e.name] : Bun.which(e.name) ? [e.name] : null);

async function runEntry(e: Entry, app: PickerApp<Entry>) {
  const argv = argvFor(e);
  if (!argv) return app.flash(`${e.name} is not on PATH; run relink or brew install it`, "error");
  if (e.once) {
    // Bun has no exec: leave the screen for good and pass the child's exit code through.
    await teardown(app.r);
    say.arrow(e.name);
    process.exit(await inherit(argv));
  }
  await app.outside(argv, e.name);
  await app.reload(entryId(e));
}

const actions: Action<Entry>[] = [
  { keys: ["enter"], label: "run", run: runEntry },
  { keys: ["alt+enter"], label: "to prompt", run: (e, app) => app.quit(e) },
  {
    keys: ["ctrl+e", "e"],
    label: "edit",
    run: async (e, app) => {
      await app.outside(editorArgv(join(ROOT, e.source), e.line));
      await app.reload(entryId(e));
    },
  },
  { keys: ["ctrl+y", "y"], label: "copy", run: async (e, app) => (await copy(e.name), app.flash(`copied ${e.name}`)) },
  { keys: ["ctrl+r", "r"], label: "refresh", legend: false, needsItem: false, run: (_e, app) => app.reload() },
];

// ── main ─────────────────────────────────────────────────────────────────────

run(async () => {
  const { values } = cli(HELP, { list: { type: "boolean" }, json: { type: "boolean", short: "j" } });
  if (values.list) {
    for (const e of entries(ROOT)) process.stdout.write(`${e.kind}\t${e.name}\t${e.caption}\t${e.source}\n`);
    return;
  }
  if (values.json) {
    const data = entries(ROOT);
    return emitJson("list", data, `${data.length} entries`);
  }
  if (!interactive()) die("not a tty; use --list or --json", EXIT.usage);

  const pick = await PickerApp.run<Entry, Entry>({
    name: "rig",
    load: async () => entries(ROOT),
    id: entryId,
    row,
    filterText: (e) => ({ text: `${e.name} ${e.caption}`, primary: e.name }),
    preview,
    previewSize: "45%",
    actions,
    empty: "○ nothing matches",
  });
  if (!pick) process.exit(EXIT.interrupted);
  if (process.env.RIG_OUT) writeFileSync(process.env.RIG_OUT, pick.name);
  else process.stdout.write(pick.name + "\n");
  say.arrow(pick.name);
});

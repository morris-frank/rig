/**
 * The CLI contract every tool shares, full-screen or not (see README.md):
 * stdout is the result only; messages, prompts and errors go to stderr; exit codes mean one thing.
 */
import { parseArgs, type ParseArgsConfig } from "node:util";

export const EXIT = { ok: 0, failed: 1, usage: 2, declined: 3, missing: 4, conflict: 5, interrupted: 130 } as const;

/** Colour on a stream: NO_COLOR wins, then FORCE_COLOR, then whether it is a terminal. */
export const colorOn = (stream: NodeJS.WriteStream = process.stderr) =>
  !process.env.NO_COLOR && (!!process.env.FORCE_COLOR || !!stream.isTTY);

const sgr = (code: string, s: string, stream: NodeJS.WriteStream = process.stderr) => (colorOn(stream) ? `\x1b[${code}m${s}\x1b[0m` : s);
export const paint = {
  bold: (s: string, stream?: NodeJS.WriteStream) => sgr("1", s, stream),
  faint: (s: string, stream?: NodeJS.WriteStream) => sgr("2", s, stream),
  accent: (s: string, stream?: NodeJS.WriteStream) => sgr("38;2;201;106;82", s, stream),
  positive: (s: string, stream?: NodeJS.WriteStream) => sgr("38;2;15;154;98", s, stream),
  warning: (s: string, stream?: NodeJS.WriteStream) => sgr("38;2;229;157;42", s, stream),
  negative: (s: string, stream?: NodeJS.WriteStream) => sgr("38;2;209;77;65", s, stream),
};

/** One-line messages on stderr, the same words in every tool. */
export const say = {
  line: (msg: string) => void process.stderr.write(msg + "\n"),
  faint: (msg: string) => void process.stderr.write(paint.faint(msg) + "\n"),
  ok: (msg: string) => void process.stderr.write(`${paint.positive("OK")} ${msg}\n`),
  warn: (msg: string) => void process.stderr.write(`${paint.warning("WARN")} ${msg}\n`),
  skip: (msg: string) => void process.stderr.write(paint.faint(`SKIP ${msg}`) + "\n"),
  err: (msg: string) => void process.stderr.write(`${paint.negative("ERR")} ${msg}\n`),
  /** the faint `→ thing` echo of what a picker picked or a tool is working on */
  arrow: (msg: string) => void process.stderr.write(paint.faint(`→ ${msg}`) + "\n"),
};

export class Exit extends Error {
  constructor(readonly code: number, message = "") {
    super(message);
  }
}

/** Print `ERR msg` once and exit. With a hint, it is printed on the next line as the fix. */
export function die(msg: string, code: number = EXIT.failed, hint?: string): never {
  say.err(msg);
  if (hint) say.faint(`  ${hint}`);
  process.exit(code);
}

/**
 * parseArgs with the house behaviour: -h/--help prints `help` on stdout and exits 0; an unknown
 * flag prints `ERR …` and the help on stderr and exits 2.
 */
export function cli<T extends NonNullable<ParseArgsConfig["options"]>>(
  help: string,
  options: T,
  opts: { positionals?: boolean; argv?: string[] } = {},
) {
  try {
    const parsed = parseArgs({
      args: opts.argv ?? process.argv.slice(2),
      options: { help: { type: "boolean", short: "h" }, ...options },
      allowPositionals: opts.positionals ?? false,
      strict: true,
    });
    if ((parsed.values as { help?: boolean }).help) {
      process.stdout.write(help.endsWith("\n") ? help : help + "\n");
      process.exit(EXIT.ok);
    }
    return parsed as unknown as { values: { [K in keyof T]?: T[K]["type"] extends "boolean" ? boolean : T[K]["multiple"] extends true ? string[] : string }; positionals: string[] };
  } catch (err) {
    say.err((err as Error).message);
    process.stderr.write("\n" + help);
    process.exit(EXIT.usage);
  }
}

/** Run `main`, turning thrown errors into one `ERR` line and an exit code. */
export function run(main: () => Promise<unknown> | unknown) {
  process.on("SIGPIPE", () => process.exit(0));
  Promise.resolve()
    .then(main)
    .then(
      () => process.exit(EXIT.ok),
      (err) => {
        if (err instanceof Exit) {
          if (err.message) say.err(err.message);
          process.exit(err.code);
        }
        die(err instanceof Error ? err.message : String(err));
      },
    );
}

/** Both ends a person can type into: stdin and stderr on a terminal. */
export const interactive = () => !!process.stdin.isTTY && !!process.stderr.isTTY;

export function requireTty(hint = "use -y, -n or --json"): void {
  if (!interactive()) die(`not a tty; ${hint}`, EXIT.usage);
}

/** The versioned --json envelope. */
export function emitJson(operation: string, data: unknown, summary: string, status: "ok" | "partial" = "ok") {
  process.stdout.write(JSON.stringify({ schema_version: 1, operation, status, summary, data }, null, 2) + "\n");
}

// ── the sprout spinner, for plain (non-full-screen) runs ─────────────────────

export const SPROUT = [".", ",", "·", "˒", "ᵕ", "ʋ", "ψ", "Ψ", "ψ", "ʋ", "ᵕ", "˒"];

/**
 * Show `label` with the sprout spinner on stderr while `work` runs; only past 200 ms, only on a
 * terminal. Piped, it prints one plain line per phase instead.
 */
export async function spin<T>(label: string, work: Promise<T> | (() => Promise<T>)): Promise<T> {
  const p = typeof work === "function" ? work() : work;
  if (!process.stderr.isTTY) {
    say.faint(label);
    return p;
  }
  let i = 0;
  let shown = false;
  const draw = () => {
    shown = true;
    process.stderr.write(`\r\x1b[2K${paint.accent(SPROUT[i++ % SPROUT.length]!)} ${paint.faint(label)}`);
  };
  const start = setTimeout(() => {
    draw();
    timer = setInterval(draw, 100);
  }, 200);
  let timer: Timer | undefined;
  try {
    return await p;
  } finally {
    clearTimeout(start);
    clearInterval(timer);
    if (shown) process.stderr.write("\r\x1b[2K");
  }
}

/** Run a command quietly and return stdout; throws with its stderr on a non-zero exit. */
export async function capture(
  argv: string[],
  opts: { cwd?: string; env?: Record<string, string | undefined>; input?: string } = {},
): Promise<string> {
  const p = Bun.spawn(argv, {
    cwd: opts.cwd,
    stdin: opts.input === undefined ? "ignore" : new Blob([opts.input]),
    stdout: "pipe",
    stderr: "pipe",
    env: { ...process.env, ...opts.env },
  });
  const [out, err] = await Promise.all([new Response(p.stdout).text(), new Response(p.stderr).text()]);
  const code = await p.exited;
  if (code !== 0) throw Object.assign(new Error(err.trim() || `${argv[0]} exited ${code}`), { code, stdout: out });
  return out;
}

/** Like capture, but returns the exit code and both streams instead of throwing. */
export async function exec(argv: string[], opts: { cwd?: string; env?: Record<string, string | undefined>; input?: string } = {}) {
  const p = Bun.spawn(argv, {
    cwd: opts.cwd,
    stdin: opts.input === undefined ? "ignore" : new Blob([opts.input]),
    stdout: "pipe",
    stderr: "pipe",
    env: { ...process.env, ...opts.env },
  });
  const [stdout, stderr] = await Promise.all([new Response(p.stdout).text(), new Response(p.stderr).text()]);
  return { code: await p.exited, stdout, stderr };
}

/** Run with the terminal inherited (for editors, pagers, interactive children). Returns the exit code. */
export async function inherit(argv: string[], opts: { cwd?: string; env?: Record<string, string | undefined> } = {}) {
  const onInt = () => {}; // ^C belongs to the child; we only wait
  process.on("SIGINT", onInt);
  try {
    return await Bun.spawn(argv, { cwd: opts.cwd, env: { ...process.env, ...opts.env }, stdio: ["inherit", "inherit", "inherit"] }).exited;
  } finally {
    process.off("SIGINT", onInt);
  }
}

/** Copy to the clipboard: pbcopy, wl-copy, xclip, else OSC 52. */
export async function copy(text: string) {
  for (const argv of [["pbcopy"], ["wl-copy"], ["xclip", "-selection", "clipboard"]]) {
    if (Bun.which(argv[0]!)) {
      await capture(argv, { input: text });
      return;
    }
  }
  process.stderr.write(`\x1b]52;c;${Buffer.from(text).toString("base64")}\x07`);
}

/** The editor argv for a file (and line): $VISUAL, $EDITOR, else vi; GUI editors get file:line. */
export function editorArgv(path: string, line = 1): string[] {
  const editor = (process.env.VISUAL || process.env.EDITOR || "vi").split(/\s+/).filter(Boolean);
  const base = editor[0]!.split("/").pop()!;
  return ["zed", "code", "cursor", "subl"].includes(base) ? [...editor, `${path}:${line}`] : [...editor, `+${line}`, path];
}

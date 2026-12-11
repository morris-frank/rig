/**
 * Inline prompts for linear tools (git-prune, git-auto-commit, setup flows): drawn in a footer under
 * the scrollback, not full screen, with the same look and keys as the PickerApp modals. Each one
 * leaves a single answered line behind (`? question › answer`) so the transcript stays readable.
 *
 * All of them need a terminal: check `interactive()` first and take the non-interactive path
 * (a flag, a safe default, or `die`) when there is none. None of them ever auto-accepts.
 */
import { BoxRenderable, InputRenderable, StyledText, TextRenderable, createCliRenderer, type KeyEvent, type TextChunk } from "@opentui/core";
import { EXIT, paint } from "./cli";
import { teardown } from "./proc";
import { BOLD, C, chunk, isEnter } from "./theme";

type Draw = { lines: TextChunk[][]; input?: InputRenderable };

async function footer<R>(
  height: number,
  build: (r: Awaited<ReturnType<typeof createCliRenderer>>) => Draw,
  onKey: (k: KeyEvent, redraw: (lines: TextChunk[][]) => void) => { done: R } | undefined,
): Promise<R> {
  // Drawn on stderr: stdout is the result and may be a pipe while the user still answers prompts.
  const r = await createCliRenderer({
    stdout: process.stderr as unknown as NodeJS.WriteStream,
    screenMode: "split-footer",
    footerHeight: height,
    exitOnCtrlC: false,
    useMouse: false,
  });
  const box = new BoxRenderable(r, { flexDirection: "column", paddingLeft: 0 });
  const draw = build(r);
  const texts = draw.lines.map((l) => new TextRenderable(r, { height: 1, content: new StyledText(l) }));
  texts.forEach((t, i) => {
    box.add(t);
    if (i === 0 && draw.input) box.add(draw.input);
  });
  r.root.add(box);
  draw.input?.focus();
  const redraw = (lines: TextChunk[][]) => lines.forEach((l, i) => texts[i] && (texts[i]!.content = new StyledText(l)));
  try {
    return await new Promise<R>((res) => {
      r.keyInput.on("keypress", (k: KeyEvent) => {
        if (k.ctrl && k.name === "c") {
          void teardown(r).then(() => process.exit(EXIT.interrupted));
          return;
        }
        const out = onKey(k, redraw);
        if (out) res(out.done);
      });
    });
  } finally {
    await teardown(r);
  }
}

const q = (question: string) => [chunk("? ", { fg: C.accent, attributes: BOLD }), chunk(question, { attributes: BOLD })];
// The split-footer renderer leaves one empty row behind on teardown; the answer line takes it.
const answered = (question: string, answer: string) =>
  process.stderr.write(`\x1b[1A\r\x1b[2K${paint.accent("?")} ${paint.bold(question)} ${paint.faint("›")} ${answer}\n`);

/**
 * One-key yes/no. `destructive` (the default) is [y/N]: only y confirms. Otherwise [Y/n]: enter
 * or y confirms. Esc declines.
 */
export async function confirm(question: string, opts: { destructive?: boolean } = {}): Promise<boolean> {
  const destructive = opts.destructive ?? true;
  const hint = destructive ? "[y/N]" : "[Y/n]";
  const yes = await footer(1, () => ({ lines: [[...q(question), chunk(`  ${hint}`, { fg: C.muted })]] }), (k) => {
    if (k.name === "y") return { done: true };
    if (!destructive && isEnter(k)) return { done: true };
    return { done: false };
  });
  answered(question, yes ? "yes" : "no");
  return yes;
}

/** Arrow-key menu (↑/↓ or 1–9, enter picks, esc cancels → null); the default starts highlighted. */
export async function choose(question: string, options: string[], initial = 0): Promise<number | null> {
  let at = initial;
  const render = () => [
    [...q(question), chunk("  ↑↓ enter · esc cancel", { fg: C.muted })],
    ...options.map((o, i) => [
      chunk(i === at ? "▌ " : "  ", { fg: C.accent, bg: i === at ? C.tint : undefined }),
      chunk(`${i + 1}  ${o}`, { attributes: i === at ? BOLD : 0, bg: i === at ? C.tint : undefined }),
    ]),
  ];
  const pick = await footer<number | null>(options.length + 1, () => ({ lines: render() }), (k, redraw) => {
    if (k.name === "escape") return { done: null };
    if (isEnter(k)) return { done: at };
    if (/^[1-9]$/.test(k.name) && +k.name <= options.length) return { done: +k.name - 1 };
    if (k.name === "up" || k.name === "k") at = (at + options.length - 1) % options.length;
    else if (k.name === "down" || k.name === "j") at = (at + 1) % options.length;
    redraw(render());
    return undefined;
  });
  answered(question, pick === null ? paint.faint("cancelled") : options[pick]!);
  return pick;
}

/** One line of text with a prefilled default; enter submits, esc cancels → null. */
export async function input(question: string, initial = ""): Promise<string | null> {
  let field!: InputRenderable;
  const value = await footer<string | null>(2, (r) => {
    field = new InputRenderable(r, { value: initial, width: "100%" });
    return { lines: [[...q(question), chunk("  enter ok · esc cancel", { fg: C.muted })]], input: field };
  }, (k) => {
    if (k.name === "escape") return { done: null };
    if (isEnter(k)) return { done: field.value };
    return undefined;
  });
  answered(question, value === null ? paint.faint("cancelled") : value);
  return value;
}

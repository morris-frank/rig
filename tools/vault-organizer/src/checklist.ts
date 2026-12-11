/**
 * ask.checklist: a multi-select in the same inline footer as ask.choose (the kit has no
 * multi-select yet; proposed for tools/tui-kit/src/inline.ts). Every row starts kept; space
 * toggles the row under the cursor, enter continues, esc keeps everything (null).
 *
 * A last row, `all`, is the explicit way to select nothing: enter with every row toggled off is
 * refused, so an empty keep list is never reached by toggling alone.
 */
import {
  BOLD,
  BoxRenderable,
  C,
  EXIT,
  StyledText,
  TextRenderable,
  chunk,
  createCliRenderer,
  isEnter,
  paint,
  teardown,
  type KeyEvent,
  type TextChunk,
} from "tui-kit";

export type ChecklistLabels = { on: string; off: string; all: string; empty: string };

/** Resolves to the indexes toggled off (the ones to act on), or null on esc. */
export async function checklist(question: string, options: string[], labels: ChecklistLabels): Promise<number[] | null> {
  const kept = new Set(options.map((_, i) => i));
  const rows = [...options, labels.all];
  let at = 0;
  let message = "";
  const hint = "↑↓ move · space toggle · enter continue · esc keep all";
  const lines = (): TextChunk[][] => [
    [chunk("? ", { fg: C.accent, attributes: BOLD }), chunk(question, { attributes: BOLD }), chunk(`  ${message || hint}`, { fg: message ? C.warning : C.muted })],
    ...rows.map((o, i) => {
      const on = i === at;
      const bg = on ? C.tint : undefined;
      const mark = i === options.length ? chunk("      ", { bg }) : kept.has(i) ? chunk(labels.on.padEnd(6), { fg: C.positive, bg }) : chunk(labels.off.padEnd(6), { fg: C.negative, bg, attributes: BOLD });
      return [chunk(on ? "▌ " : "  ", { fg: C.accent, bg }), chunk(i < 9 ? `${i + 1}  ` : "   ", { fg: C.muted, bg }), mark, chunk(o, { attributes: on ? BOLD : 0, bg })];
    }),
  ];

  const r = await createCliRenderer({ screenMode: "split-footer", footerHeight: rows.length + 1, exitOnCtrlC: false, useMouse: false });
  const box = new BoxRenderable(r, { flexDirection: "column" });
  const texts = lines().map((l) => new TextRenderable(r, { height: 1, content: new StyledText(l) }));
  texts.forEach((t) => box.add(t));
  r.root.add(box);
  const redraw = () => lines().forEach((l, i) => (texts[i]!.content = new StyledText(l)));
  let result: number[] | null;
  try {
    result = await new Promise<number[] | null>((res) => {
      r.keyInput.on("keypress", (k: KeyEvent) => {
        if (k.ctrl && k.name === "c") {
          void teardown(r).then(() => process.exit(EXIT.interrupted));
          return;
        }
        message = "";
        const toggle = (i: number) => (kept.has(i) ? kept.delete(i) : kept.add(i));
        if (k.name === "escape") return res(null);
        if (k.name === "up" || k.name === "k") at = (at + rows.length - 1) % rows.length;
        else if (k.name === "down" || k.name === "j") at = (at + 1) % rows.length;
        else if (k.name === "space" && at < options.length) toggle(at);
        else if (/^[1-9]$/.test(k.name) && +k.name <= options.length) toggle((at = +k.name - 1));
        else if (isEnter(k)) {
          if (at === options.length) return res(options.map((_, i) => i));
          if (kept.size) return res(options.map((_, i) => i).filter((i) => !kept.has(i)));
          message = labels.empty;
        }
        redraw();
      });
    });
  } finally {
    await teardown(r);
  }
  const answer =
    result === null ? paint.faint("cancelled") : result.length ? `${labels.off} ${result.map((i) => i + 1).join(", ")}` : `${labels.on} all`;
  process.stderr.write(`${paint.accent("?")} ${paint.bold(question)} ${paint.faint("›")} ${answer}\n`);
  return result;
}

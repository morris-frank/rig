import type { CliRenderer } from "@opentui/core";
import { inherit, paint } from "./cli";

/**
 * Suspend the screen, run `argv` on the real terminal, resume. ^C belongs to the child while it
 * runs. With `announce`, a faint `→ name` / `← name · ok` pair frames it in the scrollback.
 */
export async function outside(r: CliRenderer, argv: string[], announce?: string, cwd?: string): Promise<number> {
  await r.suspend();
  try {
    if (announce) process.stderr.write(paint.faint(`→ ${announce}`) + "\n");
    const code = await inherit(argv, { cwd });
    if (announce) process.stderr.write(paint.faint(`← ${announce} · ${code === 0 ? "ok" : `exit ${code}`}`) + "\n");
    return code;
  } finally {
    await r.resume();
  }
}

/** Leave the screen for good: destroy, wait until the terminal is restored. */
export async function teardown(r: CliRenderer) {
  r.destroy();
  await r.closed;
}

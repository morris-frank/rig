/**
 * The two plain views: `--rows` (one line per job) and the job card (`--preview`, and the
 * preview pane). Their bytes match the old Python script, ANSI included.
 */
import { capture } from "tui-kit";
import { ago, claudePromptIndex, humanSchedule, kindAndCommand, lastRun, logPaths, tail, type Job } from "./jobs";
import { dumps, join as shJoin } from "./py";

/** How the card colours its parts: plain SGR for --preview, colour roles in the TUI. */
export type Ink = { dim: string; red: string; yel: string; grn: string; off: string };
export const SGR: Ink = { dim: "\x1b[2m", red: "\x1b[31m", grn: "\x1b[32m", yel: "\x1b[33m", off: "\x1b[0m" };
/** the kit's roles (negative, warning, positive) as 24-bit SGR, for the preview pane */
export const ROLES: Ink = { dim: "\x1b[2m", red: "\x1b[38;2;209;77;65m", grn: "\x1b[38;2;15;154;98m", yel: "\x1b[38;2;229;157;42m", off: "\x1b[0m" };

export type Mark = "paused" | "failed" | "ok";
export const markOf = (j: Job): Mark => (j.paused ? "paused" : j.status !== null && j.status !== "0" ? "failed" : "ok");
export const MARK_GLYPH: Record<Mark, string> = { paused: "◌", failed: "✗", ok: "●" };

export const now = () => Date.now() / 1000;
export const whenText = (j: Job) => {
  const t = lastRun(j);
  return t ? ago(now() - t) : "";
};

/** One `--rows` line: id, tab, then what fzf showed. */
export function rowLine(j: Job, name: string, ink: Ink = SGR): string {
  const m = markOf(j);
  const mark = `${m === "paused" ? ink.yel : m === "failed" ? ink.red : ink.grn}${MARK_GLYPH[m]}${ink.off}`;
  return `${j.id}\t${mark} ${name.padEnd(32)} ${ink.dim}${whenText(j).padEnd(10)} ${humanSchedule(j)}${ink.off}`;
}

async function highlight(text: string, lang: string): Promise<string> {
  if (!Bun.which("bat")) return text;
  try {
    return await capture(["bat", "--color=always", "--style=plain", "--paging=never", "-l", lang], { input: text });
  } catch {
    return text;
  }
}

const p2 = (n: number) => String(n).padStart(2, "0");
const stamp = (t: number) => {
  const d = new Date(t * 1000);
  return `${d.getFullYear()}-${p2(d.getMonth() + 1)}-${p2(d.getDate())} ${p2(d.getHours())}:${p2(d.getMinutes())}`;
};

/** The job card: state, schedule, kind, last run, raw schedule, the log tails, the command. */
export async function card(j: Job, ink: Ink = SGR): Promise<string> {
  const [kind, cmd] = kindAndCommand(j);
  let state = j.paused ? "paused" : j.src === "launchd" && j.running ? "running now" : "scheduled";
  if (j.status !== null && j.status !== "0") state += `  ${ink.red}last exit ${j.status}${ink.off}`;
  const out: string[] = [];
  out.push(`${j.label}\n${ink.dim}${j.src === "launchd" ? j.path : "crontab"}${ink.off}\n`);
  out.push(`state     ${state}\nwhen      ${humanSchedule(j)}\nkind      ${kind}`);
  const t = lastRun(j);
  if (t) out.push(`last run  ${stamp(t)}  ${ink.dim}(${ago(now() - t)})${ink.off}`);
  if (j.src === "launchd") {
    const d = j.plist;
    const raw = Object.fromEntries(["StartInterval", "StartCalendarInterval", "WatchPaths"].filter((k) => k in d).map((k) => [k, d[k]]));
    out.push(`${ink.dim}raw       ${dumps(raw)}${ink.off}`);
    if ("WorkingDirectory" in d) out.push(`cwd       ${d.WorkingDirectory}`);
    const args = Array.isArray(d.ProgramArguments) ? (d.ProgramArguments as string[]) : [];
    const i = claudePromptIndex(args);
    if (i !== null && args.slice(i + 1).length) out.push(`flags     ${shJoin(args.slice(i + 1))}`);
  }
  const md = kind === "claude prompt";
  for (const p of logPaths(j)) {
    const lines = tail(p, 40);
    // a claude job's log is its responses, so render it as markdown
    if (lines) out.push(`\n${ink.yel}── ${p} ──${ink.off}\n${md ? await highlight(lines, "md") : ink.dim + lines + ink.off}`);
  }
  out.push(`\n${ink.yel}── ${md ? "prompt" : "command"} ──${ink.off}\n${await highlight(cmd, md ? "md" : "sh")}`);
  return out.join("\n") + "\n";
}

/**
 * The jobs: launchd agents with a schedule and crontab lines, how their schedules read, the names
 * `llm` gives them, and every change timers makes to them. No screen code here.
 */
import { spawn } from "node:child_process";
import { createHash } from "node:crypto";
import { mkdirSync, openSync, readdirSync, readFileSync, realpathSync, renameSync, statSync, symlinkSync, unlinkSync, writeFileSync } from "node:fs";
import { homedir } from "node:os";
import { basename, dirname, join, resolve } from "node:path";
import { exec } from "tui-kit";
import { dumpPlist, isDict, readPlist, type PDict, type PValue } from "./plist";
import { dumps, join as shJoin, pathName, pysplit, split as shSplit, splitlines } from "./py";

export const HOME = process.env.HOME || homedir();
export const AGENTS = join(HOME, "Library/LaunchAgents");
export const expanduser = (p: string) => (p === "~" ? HOME : p.startsWith("~/") ? HOME + p.slice(1) : p);
export const agentsDir = () => resolve(expanduser(process.env.TIMERS_AGENTS_DIR || AGENTS));
export const labelPrefix = () => process.env.TIMERS_LABEL_PREFIX ?? "local.";
export const VENDOR = ["com.apple.", "com.google.", "sh.brew.", "com.barco.", "sh.atuin."];
export const CACHE = join(HOME, ".cache/timers/labels.json");
export const PAUSED = "#paused# ";
export const DOMAIN = `gui/${process.getuid?.() ?? 501}`;
const WEEKDAYS = ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun"];
const MONTHS = ["", "Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"];

type Base = { id: string; label: string; paused: boolean; loaded: boolean; status: string | null };
export type LaunchdJob = Base & { src: "launchd"; path: string; plist: PDict; running: boolean };
export type CronJob = Base & { src: "cron"; line: number; spec: string; cmd: string };
export type Job = LaunchdJob | CronJob;

/** Run quietly, never throw: what the old script's `sh()` was. */
const sh = (...argv: string[]) => exec(argv).catch(() => ({ code: 127, stdout: "", stderr: `${argv[0]} not found` }));

// ── reading ──────────────────────────────────────────────────────────────────

export async function launchdJobs(): Promise<LaunchdJob[]> {
  const [list, disabledOut] = await Promise.all([sh("launchctl", "list"), sh("launchctl", "print-disabled", DOMAIN)]);
  const listed = new Map<string, [string, string]>();
  for (const line of splitlines(list.stdout).slice(1)) {
    const [pid = "", status = "", label = ""] = line.split("\t");
    listed.set(label, [pid, status]);
  }
  const disabled = new Set([...disabledOut.stdout.matchAll(/"([^"]+)" => (?:disabled|true)/g)].map((m) => m[1]!));
  let names: string[] = [];
  try {
    names = readdirSync(AGENTS).filter((n) => n.endsWith(".plist"));
  } catch {}
  const jobs: LaunchdJob[] = [];
  for (const name of names.sort()) {
    const path = join(AGENTS, name);
    let d: PValue;
    try {
      d = readPlist(path);
    } catch {
      continue;
    }
    if (!isDict(d)) continue;
    const label = typeof d.Label === "string" ? d.Label : name.slice(0, -".plist".length);
    if (VENDOR.some((v) => label.startsWith(v)) || !["StartCalendarInterval", "StartInterval", "WatchPaths"].some((k) => k in d)) continue;
    const [pid, status] = listed.get(label) ?? [null, null];
    jobs.push({
      id: `launchd:${label}`,
      src: "launchd",
      label,
      path,
      plist: d,
      loaded: listed.has(label),
      paused: disabled.has(label) || !listed.has(label),
      running: pid !== null && pid !== "-",
      status,
    });
  }
  return jobs;
}

export async function crontabLines(): Promise<string[]> {
  const r = await sh("crontab", "-l");
  return r.code === 0 ? splitlines(r.stdout) : [];
}

/** Parse crontab lines into jobs; `#paused# ` lines are paused jobs, comments and VAR= lines are skipped. */
export function parseCron(lines: string[]): CronJob[] {
  const jobs: CronJob[] = [];
  lines.forEach((line, i) => {
    const paused = line.startsWith(PAUSED);
    const body = paused ? line.slice(PAUSED.length) : line;
    if (!body.trim() || body.trimStart().startsWith("#") || /^[\p{L}\p{N}_]+=/u.test(body)) return;
    let spec: string, cmd: string;
    const parts = pysplit(body, 5);
    if (body.startsWith("@")) {
      const p = pysplit(body, 1);
      spec = p[0]!;
      cmd = p[1] ?? "";
    } else if (parts.length === 6) {
      spec = parts.slice(0, 5).join(" ");
      cmd = parts[5]!;
    } else return;
    jobs.push({ id: `cron:${i}`, src: "cron", label: `crontab line ${i + 1}`, line: i, spec, cmd, paused, loaded: !paused, status: null });
  });
  return jobs;
}

export async function allJobs(): Promise<Job[]> {
  const [l, c] = await Promise.all([launchdJobs(), crontabLines()]);
  return [...l, ...parseCron(c)];
}

export async function find(id: string): Promise<Job | undefined> {
  return (await allJobs()).find((j) => j.id === id);
}

// ── what a job runs ──────────────────────────────────────────────────────────

/**
 * Index of the prompt in a `claude -p ... -- PROMPT` (or older `claude -p PROMPT ...`) argv,
 * also behind a wrapper such as `mise exec --`.
 */
export function claudePromptIndex(args: string[]): number | null {
  const c = args.findIndex((a) => pathName(a) === "claude");
  if (c < 0) return null;
  const rest = args.slice(c);
  if (!rest.includes("-p")) return null;
  const i = c + rest.indexOf(rest.includes("--") ? "--" : "-p") + 1;
  return i < args.length ? i : null;
}

export type Kind = "shell (cron)" | "claude prompt" | "shell script" | "command";

export const programArgs = (d: PDict): string[] =>
  Array.isArray(d.ProgramArguments) && d.ProgramArguments.length ? (d.ProgramArguments as string[]) : [typeof d.Program === "string" ? d.Program : ""];

export function kindAndCommand(j: Job): [Kind, string] {
  if (j.src === "cron") return ["shell (cron)", j.cmd];
  const args = programArgs(j.plist);
  const i = claudePromptIndex(args);
  if (i !== null) return ["claude prompt", args[i]!];
  if (args.length === 3 && ["sh", "bash", "zsh"].includes(pathName(args[0]!)) && args[1] === "-c") return ["shell script", args[2]!];
  return ["command", shJoin(args)];
}

// ── schedules ────────────────────────────────────────────────────────────────

const two = (n: unknown) => String(n).padStart(2, "0");

export function fmtCal(c: Record<string, unknown>): string {
  let hm: string;
  if ("Hour" in c) hm = `${two(c.Hour)}:${two(c.Minute ?? 0)}`;
  else if ("Minute" in c) hm = `hourly at :${two(c.Minute)}`;
  else hm = "every minute";
  if ("Month" in c && "Day" in c) return `${MONTHS[c.Month as number]} ${c.Day} ${hm} (yearly)`;
  if ("Day" in c) return `day ${c.Day} of each month, ${hm}`;
  if ("Weekday" in c) return `${WEEKDAYS[c.Weekday as number]} ${hm}`;
  return "Hour" in c ? `daily ${hm}` : hm;
}

type Schedulable = { src: "cron"; spec: string } | { src: "launchd"; plist: PDict };

export function humanSchedule(j: Schedulable): string {
  if (j.src === "cron") return `cron ${j.spec}`;
  const d = j.plist;
  if ("StartInterval" in d) {
    const s = d.StartInterval as number;
    return s % 3600 === 0 ? `every ${Math.floor(s / 3600)} h` : s % 60 === 0 ? `every ${Math.floor(s / 60)} min` : `every ${s} s`;
  }
  if ("StartCalendarInterval" in d) {
    const c = d.StartCalendarInterval;
    return (Array.isArray(c) ? c : [c]).map((x) => fmtCal(x as Record<string, unknown>)).join(" + ");
  }
  if ("WatchPaths" in d) return "on change of " + (d.WatchPaths as string[]).map(pathName).join(", ");
  return "—";
}

export const SCHEDULE_KEYS = ["StartInterval", "StartCalendarInterval", "WatchPaths"] as const;

// ── logs ─────────────────────────────────────────────────────────────────────

export function logPaths(j: Job): string[] {
  const found =
    j.src === "cron"
      ? [...j.cmd.matchAll(/\d?>>?\s*([^\s&|;]+)/g)].map((m) => m[1]!)
      : [j.plist.StandardOutPath, j.plist.StandardErrorPath].filter((p): p is string => typeof p === "string");
  return [...new Set(found.filter(Boolean))].filter((p) => p !== "/dev/null").map(expanduser);
}

const mtime = (p: string) => {
  try {
    return statSync(p).mtimeMs / 1000;
  } catch {
    return null;
  }
};

/** Newest log write, the closest launchd and cron come to a last-run time (epoch seconds). */
export function lastRun(j: Job): number | null {
  const ts = logPaths(j).map(mtime).filter((t): t is number => t !== null);
  return ts.length ? Math.max(...ts) : null;
}

export function ago(secs: number): string {
  for (const [unit, n] of [["d", 86400], ["h", 3600], ["min", 60]] as const) if (secs >= n) return `${Math.floor(secs / n)}${unit} ago`;
  return "just now";
}

/** The last `n` lines of a file, or null when it cannot be read. */
export function tail(path: string, n = 10): string | null {
  try {
    const text = new TextDecoder("utf-8").decode(readFileSync(path));
    return splitlines(text).slice(-n).join("\n");
  } catch {
    return null;
  }
}

// ── llm ──────────────────────────────────────────────────────────────────────

/** Ask `llm` for JSON: the reply's code fences are dropped before parsing. */
export async function llm(system: string, text: string): Promise<any> {
  const p = Bun.spawn(["llm", "--no-log", "-s", system, text], { stdin: "ignore", stdout: "pipe", stderr: "pipe" });
  const timer = setTimeout(() => p.kill(), 60_000);
  const [out, err] = await Promise.all([new Response(p.stdout).text(), new Response(p.stderr).text()]);
  clearTimeout(timer);
  if ((await p.exited) !== 0) throw new Error(`llm failed: ${err.trim() || (p.signalCode ? "timed out after 60 s" : "no reply")}`);
  return JSON.parse(out.trim().replace(/^```(?:json)?\s*|\s*```\n?$/g, ""));
}

export const cacheKey = (j: Job) =>
  createHash("sha1").update(j.label + kindAndCommand(j)[1]).digest("hex").slice(0, 16);

export function readCache(): Record<string, string> {
  try {
    const c = JSON.parse(readFileSync(CACHE, "utf8"));
    return isDict(c) ? (c as Record<string, string>) : {};
  } catch {
    return {};
  }
}

/** Names from the cache alone; jobs without one fall back to their label. */
export function cachedNames(jobs: Job[], cache = readCache()): Map<string, string> {
  return new Map(jobs.map((j) => [j.id, cache[cacheKey(j)] ?? j.label]));
}

const NAMES_PROMPT =
  "For each scheduled job, write a 2-5 word lowercase name saying what it does " +
  "(e.g. 'ai usage report', 'notebooklm sync'). Reply with only a JSON object " +
  "mapping the same keys to the names.";

/**
 * Short names per job, cached by label+command; missing ones are fetched in one llm call. A failed
 * call leaves those jobs on their labels (and is not cached, so the next run asks again).
 */
export async function labels(jobs: Job[]): Promise<Map<string, string>> {
  const cache = readCache();
  const missing = jobs.filter((j) => !(cacheKey(j) in cache));
  if (missing.length && Bun.which("llm")) {
    const payload = Object.fromEntries(
      missing.map((j) => [cacheKey(j), { id: j.label, when: humanSchedule(j), command: Array.from(kindAndCommand(j)[1]).slice(0, 600).join("") }]),
    );
    try {
      Object.assign(cache, await llm(NAMES_PROMPT, dumps(payload)));
      mkdirSync(dirname(CACHE), { recursive: true });
      writeFileSync(CACHE, dumps(cache, 1));
    } catch {}
  }
  return cachedNames(jobs, cache);
}

// ── timing ───────────────────────────────────────────────────────────────────

export type Timing = { human: string; launchd: PDict; cron: string };

export const TIMING_PROMPT = `Convert the user's description of when a job should run into JSON, nothing else:
{"human": "<short readback, e.g. 'weekdays at 08:00'>",
 "launchd": {"StartInterval": <seconds>} OR {"StartCalendarInterval": <dict or list of dicts>},
 "cron": "<5-field cron expression>"}
StartCalendarInterval dicts use integer keys Minute, Hour, Day, Weekday (0=Sun), Month; omitted = any.
Use a list of dicts for several times (e.g. weekdays = five dicts with Weekday 1..5).
Prefer StartCalendarInterval for clock times and StartInterval for "every N minutes/hours".
Current schedule for context: `;

/** The model sometimes hoists StartInterval/StartCalendarInterval to the top level instead of nesting them. */
export function normaliseTiming(t: Record<string, any>): Timing {
  const hoisted: PDict = {};
  for (const k of ["StartInterval", "StartCalendarInterval"]) {
    if (k in t) {
      hoisted[k] = t[k];
      delete t[k];
    }
  }
  if (!("launchd" in t)) t.launchd = hoisted;
  if (typeof t.human !== "string" || !isDict(t.launchd) || typeof t.cron !== "string") throw new Error("llm reply is missing human, launchd or cron");
  return t as Timing;
}

export const timingReadback = (t: Timing) => `→ ${t.human}   (${dumps(t.launchd)} · cron ${t.cron})  Apply?`;

// ── changes ──────────────────────────────────────────────────────────────────

export async function writeCrontab(lines: string[]) {
  const r = await exec(["crontab", "-"], { input: lines.join("\n") + "\n" });
  if (r.code !== 0) throw new Error(`crontab failed: ${r.stderr.trim()}`);
}

/** Write the plist (through a repo symlink) and reload it when it is live. */
export async function savePlist(j: LaunchdJob) {
  writeFileSync(j.path, dumpPlist(j.plist));
  if (!j.paused) {
    await sh("launchctl", "bootout", `${DOMAIN}/${j.label}`);
    await sh("launchctl", "bootstrap", DOMAIN, j.path);
  }
}

/** Start a process in its own session and let it go. */
function detach(argv: string[], opts: { cwd: string; env?: Record<string, string>; out?: number; err?: number }) {
  const p = spawn(argv[0]!, argv.slice(1), {
    cwd: opts.cwd,
    env: { ...process.env, ...opts.env },
    stdio: ["ignore", opts.out ?? "ignore", opts.err ?? "ignore"],
    detached: true,
  });
  p.on("error", () => {});
  p.unref();
}

/** Open something for reading (zed on the logs) without waiting for it. */
export const openDetached = (argv: string[]) => detach(argv, { cwd: HOME });

export async function runNow(j: Job) {
  if (j.src === "cron") return detach(["/bin/sh", "-c", j.cmd], { cwd: HOME });
  if (j.loaded) {
    await sh("launchctl", "kickstart", `${DOMAIN}/${j.label}`);
    return;
  }
  // paused: launchd won't kickstart it, so run its argv the way launchd would
  const d = j.plist;
  const open = (p: unknown) => openSync(typeof p === "string" ? p : "/dev/null", "a");
  const env = isDict(d.EnvironmentVariables) ? (d.EnvironmentVariables as Record<string, string>) : {};
  detach(programArgs(d), { cwd: typeof d.WorkingDirectory === "string" ? d.WorkingDirectory : HOME, env, out: open(d.StandardOutPath), err: open(d.StandardErrorPath) });
}

export async function togglePause(j: Job) {
  if (j.src === "cron") {
    const lines = await crontabLines();
    const line = lines[j.line]!;
    lines[j.line] = j.paused ? line.slice(PAUSED.length) : PAUSED + line;
    return writeCrontab(lines);
  }
  if (j.paused) {
    await sh("launchctl", "enable", `${DOMAIN}/${j.label}`);
    await sh("launchctl", "bootstrap", DOMAIN, j.path);
  } else {
    await sh("launchctl", "bootout", `${DOMAIN}/${j.label}`);
    await sh("launchctl", "disable", `${DOMAIN}/${j.label}`);
  }
}

/** Remove the job: a crontab line is deleted, a plist goes to the Trash. Returns what happened. */
export async function remove(j: Job): Promise<string | null> {
  if (j.src === "cron") {
    const lines = await crontabLines();
    lines.splice(j.line, 1);
    await writeCrontab(lines);
    return null;
  }
  await sh("launchctl", "bootout", `${DOMAIN}/${j.label}`);
  const target = realpathSync(j.path);
  const trash = join(HOME, ".Trash", basename(target));
  try {
    renameSync(target, trash);
  } catch {
    // another volume: copy and remove, as shutil.move does
    writeFileSync(trash, readFileSync(target));
    unlinkSync(target);
  }
  try {
    unlinkSync(j.path);
  } catch {}
  return `moved ${target} → ${trash}`;
}

export async function applyTiming(j: Job, t: Timing) {
  if (j.src === "cron") {
    const lines = await crontabLines();
    lines[j.line] = (j.paused ? PAUSED : "") + `${t.cron} ${j.cmd}`;
    return writeCrontab(lines);
  }
  for (const k of SCHEDULE_KEYS) delete j.plist[k];
  Object.assign(j.plist, t.launchd);
  await savePlist(j);
}

/** Apply an edited command or prompt; false when nothing changed. */
export async function applyCommand(j: Job, edited: string): Promise<boolean> {
  const [kind, cmd] = kindAndCommand(j);
  if (edited.trim() === cmd.trim()) return false;
  if (j.src === "cron") {
    const lines = await crontabLines();
    lines[j.line] = (j.paused ? PAUSED : "") + `${j.spec} ${pysplit(edited).join(" ")}`;
    await writeCrontab(lines);
    return true;
  }
  let args: string[];
  if (Array.isArray(j.plist.ProgramArguments) && j.plist.ProgramArguments.length) args = [...(j.plist.ProgramArguments as string[])];
  else {
    args = [j.plist.Program as string];
    delete j.plist.Program;
  }
  if (kind === "claude prompt") args[claudePromptIndex(args)!] = edited.trim();
  else if (kind === "shell script") args[2] = edited;
  else args = shSplit(edited);
  j.plist.ProgramArguments = args;
  await savePlist(j);
  return true;
}

/** What the editor opens for a job: its command or prompt, and the file suffix that highlights it. */
export function editable(j: Job): { text: string; suffix: string } {
  const [kind, cmd] = kindAndCommand(j);
  return { text: cmd + (kind === "command" ? "\n" : ""), suffix: kind === "claude prompt" ? ".md" : ".sh" };
}

export const slugify = (name: string) => name.toLowerCase().replace(/[^a-z0-9]+/g, "-").replace(/^-+|-+$/g, "");

export type NewJob = { kind: "claude prompt" | "shell command"; name: string; cwd: string; timing: Timing; body: string };

/** The plist for a new job. */
export function newPlist(n: NewJob): { label: string; plist: PDict } {
  const slug = slugify(n.name);
  const label = `${labelPrefix()}${slug}`;
  const args =
    n.kind === "claude prompt"
      ? [Bun.which("claude") ?? join(HOME, ".local/bin/claude"), "-p", "--permission-mode", "acceptEdits", "--allowedTools", "Read Glob Grep Write Edit Skill", "--", n.body]
      : ["/bin/zsh", "-c", n.body];
  const log = join(HOME, `Library/Logs/${slug}.log`);
  return {
    label,
    plist: {
      Label: label,
      ProgramArguments: args,
      WorkingDirectory: expanduser(n.cwd || HOME),
      EnvironmentVariables: {
        PATH: `${HOME}/.local/bin:${HOME}/bin:/opt/homebrew/bin:/usr/bin:/bin:/usr/sbin:/sbin`,
        HOME,
      },
      RunAtLoad: false,
      ProcessType: "Background",
      StandardOutPath: log,
      StandardErrorPath: log,
      ...n.timing.launchd,
    },
  };
}

/**
 * Write a new job's plist to $TIMERS_AGENTS_DIR, link it into ~/Library/LaunchAgents when it lives
 * elsewhere (launchd only reads that folder), and load it. `load: false` skips launchctl (tests).
 */
export async function createJob(n: NewJob, opts: { load?: boolean } = {}): Promise<string> {
  const { label, plist } = newPlist(n);
  const dir = agentsDir();
  mkdirSync(dir, { recursive: true });
  const src = join(dir, `${label}.plist`);
  writeFileSync(src, dumpPlist(plist));
  const link = join(AGENTS, basename(src));
  if (link !== src) {
    mkdirSync(AGENTS, { recursive: true });
    try {
      unlinkSync(link);
    } catch {}
    symlinkSync(src, link);
  }
  if (opts.load !== false) await sh("launchctl", "bootstrap", DOMAIN, link);
  return label;
}

#!/usr/bin/env bun
/**
 * git-prune: cross-check local branches and worktrees against GitHub, then prune.
 *
 * Linear, top to bottom: back to the primary branch, fetch --prune, worktree prune, then every
 * branch and every detached worktree in turn. Only merged/closed PRs, gone upstreams and clean,
 * already-merged detached worktrees go without asking; a locked worktree always asks; without a
 * terminal nothing that would have been asked about is touched.
 */
import { existsSync, rmSync } from "node:fs";
import { homedir } from "node:os";
import { EXIT, ask, cli, die, exec, interactive, paint, run, say, spin } from "tui-kit";
import {
  STALE_AFTER,
  cwdInside,
  guessSource,
  mainWorktreeOf,
  parsePr,
  parseWorktrees,
  pool,
  relativeTime,
  type Pr,
  type Worktree,
} from "./lib";

const HELP = `git-prune: cross-check local branches and worktrees against GitHub, then prune

Usage: git-prune [-y] [-n] [--no-fetch]

  git-prune              triage and prune, asking where it is not sure
  git-prune -n           dry run: every action it would take, nothing changed
  git-prune -y           no questions: the safe cleanup, plus clean no-PR work idle 2+ days

  -y, --yes          non-interactive: the safe automatic cleanup (merged/closed PRs,
                     upstream gone), plus clean unknown-origin branches/worktrees idle
                     for 2+ days; open PRs, dirty, recent and locked ones are kept
  -n, --dry-run      show what would happen, change nothing
      --no-fetch     skip 'git fetch --prune' before scanning
  -h, --help         this help

Without -y, open-PR and unknown-origin ones are asked about interactively, or left alone when
there is no tty. Merged/closed PRs and gone upstreams are deleted without asking; a locked
worktree is never removed without asking first.

Keys
  y            yes (delete, unlock, remove lock)      n / esc   no, keep it
  ↑ ↓ 1 2      pick keep / remove for a detached worktree    enter     take the highlighted one
  ^c           quit
`;

const { values } = cli(HELP, {
  yes: { type: "boolean", short: "y" },
  "dry-run": { type: "boolean", short: "n" },
  "no-fetch": { type: "boolean" },
});
const yes = !!values.yes;
const dryRun = !!values["dry-run"];
const fetch = !values["no-fetch"];

// ── small helpers ────────────────────────────────────────────────────────────

const git = (...args: string[]) => exec(["git", ...args]);
const gitOk = async (...args: string[]) => (await git(...args)).code === 0;
const gitOut = async (...args: string[]) => {
  const r = await git(...args);
  return r.code === 0 ? r.stdout : "";
};
/** The sprout spinner on a terminal; piped, nothing at all, so the transcript stays as it was. */
const quietly = <T>(label: string, work: Promise<T>) => (process.stderr.isTTY ? spin(label, work) : work);

/** Run quietly; on failure, `WARN <title> failed` and whatever it printed. */
async function runQuiet(title: string, argv: string[]): Promise<boolean> {
  const r = await quietly(title, exec(argv));
  if (r.code === 0) return true;
  say.warn(`${title} failed`);
  const log = r.stdout + r.stderr;
  if (log) process.stderr.write(log.endsWith("\n") ? log : log + "\n");
  return false;
}

/** A tracked change, a staged change or an untracked file. A missing path is not dirty. */
async function isDirty(path: string): Promise<boolean> {
  if (!existsSync(path)) return false;
  if (!(await gitOk("-C", path, "diff", "--quiet"))) return true;
  if (!(await gitOk("-C", path, "diff", "--cached", "--quiet"))) return true;
  return (await gitOut("-C", path, "ls-files", "-o", "--exclude-standard")) !== "";
}

/** Unix time of the last commit; 0 when there is none to read. */
const commitTime = async (pre: string[], rev: string[] = []) =>
  Number((await gitOut(...pre, "log", "-1", "--format=%ct", ...rev)).trim()) || 0;

// ── state ────────────────────────────────────────────────────────────────────

const now = Math.floor(Date.now() / 1000);
const tty = interactive();
let deleted = 0;
let kept = 0;
let primary = "";
let mainWorktree = "";
let haveGh = false;
let ghRepo = "";
let liveCwds: string[] = [];
const fenceRoot = `${process.env.MARIO_WORKSPACE_ROOT || homedir() + "/code"}/fences/`;

/** A crashed git leaves index.lock behind and every later git call fails; offer to remove it. */
async function clearStaleIndexLock() {
  const lock = (await gitOut("rev-parse", "--path-format=absolute", "--git-path", "index.lock")).trim();
  if (!lock || !existsSync(lock)) return;
  say.warn(`index lock exists: ${lock} (another git process may be running)`);
  if (!tty) die(`remove ${lock} and retry`);
  if (!(await ask.confirm("Remove the lock file and continue?"))) die(`aborted: ${lock} still present`);
  rmSync(lock, { force: true });
}

/**
 * A worktree mario's work loop fenced (its integrator removes those, after checking the lane's
 * ledger), or one some process has its cwd in (an agent or shell working there), is never
 * removed: a merged PR does not mean nobody is working on that branch name again.
 */
function inUse(path: string): boolean {
  if ((path + "/").startsWith(fenceRoot)) {
    say.warn(`  worktree ${path} is a mario fence; the work loop cleans it`);
    return true;
  }
  if (cwdInside(liveCwds, path)) {
    say.warn(`  worktree ${path} has a process working in it; leaving it alone`);
    return true;
  }
  return false;
}

/**
 * A locked worktree is often an active agent session, so it is never force-removed silently:
 * with a terminal (and no -y), ask before unlocking; otherwise, or if declined, leave it alone.
 * True when removal may go ahead.
 */
async function maybeUnlock(path: string, locked: boolean): Promise<boolean> {
  if (!locked) return true;
  if (!yes && tty && (await ask.confirm(`Worktree ${path} is locked (often an active agent session) — unlock and remove anyway?`))) {
    await git("worktree", "unlock", path);
    return true;
  }
  say.warn(`  worktree ${path} is locked; leaving it alone`);
  return false;
}

async function deleteBranchAndWorktree(branch: string, path: string, locked: boolean, reason: string) {
  if (path && inUse(path)) {
    kept++;
    return;
  }
  if (dryRun) {
    say.line(`  ${paint.faint(path ? `[dry-run] would remove worktree ${path} and delete branch ${branch}` : `[dry-run] would delete branch ${branch}`)}`);
    return;
  }
  if (path) {
    if (!(await maybeUnlock(path, locked))) {
      say.warn(`  leaving ${branch} alone too`);
      return;
    }
    if (!(await runQuiet(`removing worktree ${path}`, ["git", "worktree", "remove", "--force", path]))) {
      say.warn(`  could not remove worktree ${path}; leaving ${branch} alone`);
      return;
    }
  }
  if (await gitOk("branch", "-D", branch)) say.ok(`  deleted ${branch} (${reason})`);
  deleted++; // counted even if branch -D failed, as the shell version did
}

/** Remove a detached worktree (after the lock check); `note` goes in the OK line. */
async function removeDetached(path: string, locked: boolean, note: string) {
  if (!(await maybeUnlock(path, locked))) return;
  if (await runQuiet(`removing worktree ${path}`, ["git", "worktree", "remove", "--force", path])) {
    say.ok(`  removed ${path}${note}`);
    deleted++;
  } else say.warn(`  could not remove worktree ${path}`);
}

// ── the run ──────────────────────────────────────────────────────────────────

async function main() {
  if (!Bun.which("git")) die("required command not found: git", EXIT.missing);
  if (!(await gitOk("rev-parse", "--git-dir"))) die("not a git repository");

  // locate the main worktree and switch to it
  mainWorktree = mainWorktreeOf(await gitOut("worktree", "list", "--porcelain"));
  if (!mainWorktree) die("could not determine main worktree");
  process.chdir(mainWorktree);
  if (!dryRun) await clearStaleIndexLock();

  const remoteHead = await git("symbolic-ref", "--quiet", "--short", "refs/remotes/origin/HEAD");
  if (remoteHead.code === 0) primary = remoteHead.stdout.trim().replace(/^origin\//, "");
  if (!primary) {
    for (const candidate of ["main", "master"]) {
      if (await gitOk("show-ref", "--verify", "--quiet", `refs/heads/${candidate}`)) {
        primary = candidate;
        break;
      }
    }
  }
  if (!primary) say.warn("could not determine primary branch (no origin/HEAD, no main/master)");

  const cur = await git("-C", mainWorktree, "rev-parse", "--abbrev-ref", "HEAD");
  const current = cur.code === 0 ? cur.stdout.trim() : "HEAD";
  if (primary && current !== primary) {
    if ((await gitOk("-C", mainWorktree, "diff", "--quiet")) && (await gitOk("-C", mainWorktree, "diff", "--cached", "--quiet"))) {
      if (dryRun) say.faint(`[dry-run] would switch ${mainWorktree} to ${primary}`);
      else if (!(await runQuiet(`switching to ${primary}`, ["git", "-C", mainWorktree, "checkout", primary])))
        say.warn(`could not switch to ${primary}`);
    } else say.warn(`main worktree is dirty; staying on ${current} instead of ${primary}`);
  } else if (primary) say.ok(`already on ${primary}`);

  // fetch + prune stale worktree admin entries
  if (fetch) {
    const remote = (await gitOut("remote")).split("\n")[0]?.trim() ?? "";
    if (remote && !(await runQuiet("fetch --prune", ["git", "fetch", "--prune", "--no-write-fetch-head", remote])))
      say.warn("fetch failed; continuing with local state");
  }
  if (dryRun) {
    // stdout only, as before: git prints the --verbose lines on stderr, so this is usually empty
    const stale = (await gitOut("worktree", "prune", "--dry-run", "--verbose")).replace(/\n+$/, "");
    if (stale) {
      say.faint("[dry-run] would prune stale worktree entries:");
      say.line(stale);
    }
  } else await git("worktree", "prune");

  // GitHub cross-check availability (repo view fails unauthenticated too)
  if (Bun.which("gh")) {
    const r = await exec(["gh", "repo", "view", "--json", "nameWithOwner", "-q", ".nameWithOwner"]);
    ghRepo = r.code === 0 ? r.stdout.trim() : "";
    haveGh = !!ghRepo;
  }
  if (!haveGh) say.warn("gh not available/authenticated; every non-primary branch will be treated as best-guess");

  const worktrees = parseWorktrees(await gitOut("worktree", "list", "--porcelain"), mainWorktree);
  const branches = (await gitOut("for-each-ref", "refs/heads", "--format=%(refname:short)"))
    .split("\n")
    .filter((b) => b && b !== primary);

  // one gh call per branch is ~0.5s, so look them all up up front, 8 at a time
  const prs: (Pr | null)[] =
    haveGh && branches.length
      ? await quietly(
          `looking up ${branches.length} pull request${branches.length === 1 ? "" : "s"}`,
          pool(branches, 8, async (b) => {
            const r = await exec(["gh", "pr", "list", "--repo", ghRepo, "--head", b, "--state", "all", "--json", "state,title,url", "--limit", "1"]);
            return r.code === 0 ? parsePr(r.stdout) : null;
          }),
        )
      : branches.map(() => null);

  const lsof = await exec(["lsof", "-a", "-d", "cwd", "-Fn"]).catch(() => ({ stdout: "" }));
  liveCwds = lsof.stdout.split("\n").filter((l) => l.startsWith("n")).map((l) => l.slice(1));

  say.line(paint.bold("Branches and worktrees") + paint.faint(` — ${mainWorktree}`));
  say.line("");
  if (!branches.length) {
    say.faint(`No branches besides ${primary || "HEAD"}.`);
    say.line("");
  }

  for (const [i, branch] of branches.entries()) await triageBranch(branch, worktrees.find((w) => w.branch === branch), prs[i] ?? null);

  const detached = worktrees.filter((w) => !w.branch);
  if (detached.length) {
    say.line(paint.bold("Detached worktrees") + paint.faint("  — no local branch, not covered by GitHub PR lookup"));
    say.line("");
    for (const w of detached) await triageDetached(w);
  }

  say.faint(`${deleted} deleted · ${kept} kept`);
}

async function triageBranch(branch: string, wt: Worktree | undefined, pr: Pr | null) {
  const path = wt?.path ?? "";
  const locked = !!wt?.locked;
  const ts = await commitTime([], [branch]);
  const age = relativeTime(now - ts);
  const dirty = path ? ((await isDirty(path)) ? "dirty" : "clean") : "no worktree";
  let head = paint.bold(branch) + paint.faint(`  ${age} · ${dirty} · ${guessSource(branch, path)}`);
  if (path) head += paint.faint(`  worktree=${path}`);
  if (locked) head += paint.warning("  locked");
  const del = (reason: string) => deleteBranchAndWorktree(branch, path, locked, reason);
  const keep = (msg: string) => {
    say.skip(msg);
    kept++;
  };

  if (pr?.state === "MERGED" || pr?.state === "CLOSED") {
    say.line(head);
    say.line(`  ${paint.faint(`PR ${pr.state}: ${pr.title} (${pr.url})`)}`);
    await del(`PR ${pr.state}`);
  } else if (pr?.state === "OPEN") {
    say.line(head);
    say.line(`  ${paint.warning(`PR OPEN: ${pr.title} (${pr.url})`)}`);
    if (yes) keep(`  kept ${branch} (-y in use; PR still open)`);
    else if (tty) {
      if (await ask.confirm(`Delete branch ${branch} (and its worktree)?`)) await del("PR open, confirmed");
      else keep(`  kept ${branch}`);
    } else keep(`  no tty; leaving ${branch} alone (PR still open)`);
  } else if ((await gitOut("for-each-ref", "--format=%(upstream:track)", `refs/heads/${branch}`)).includes("gone")) {
    // no PR found (or no gh): fall back to the upstream being gone, only reliable after fetch --prune
    say.line(head);
    say.line(`  ${paint.faint("no open PR; upstream branch is gone")}`);
    await del("upstream gone");
  } else {
    say.line(head);
    say.line(`  ${paint.faint("no PR found; best guess only")}`);
    // -y: a clean unknown-origin branch idle for STALE_AFTER is dropped unasked; dirty or recent
    // ones are kept, so -y never blocks and never loses edits
    if (yes && dirty !== "dirty" && now - ts >= STALE_AFTER) await del(`no PR, clean, last commit ${age}`);
    else if (yes || !tty) keep(`  kept ${branch} (unknown origin, no tty/-y in use)`);
    else if (dryRun) say.line(`  ${paint.faint(`[dry-run] would ask what to do with ${branch}`)}`);
    else if (await ask.confirm(`Delete branch ${branch} (and its worktree)?`)) await del("manual choice");
    else keep(`  kept ${branch}`);
  }
  say.line("");
}

/**
 * A worktree on a detached HEAD has no local branch and no PR to check: it goes unasked only when
 * clean and already contained in the primary branch, otherwise it gets the best-guess triage.
 */
async function triageDetached(w: Worktree) {
  const ts = await commitTime(["-C", w.path]);
  const age = relativeTime(now - ts);
  const dirty = await isDirty(w.path);
  let head =
    paint.bold(w.path.replace(/\/+$/, "").split("/").pop() ?? w.path) +
    paint.faint(`  detached@${w.head.slice(0, 8)} · ${age} · ${dirty ? "dirty" : "clean"} · ${guessSource("", w.path)}  worktree=${w.path}`);
  if (w.locked) head += paint.warning("  locked");

  const merged = !!primary && !!w.head && (await gitOk("-C", mainWorktree, "merge-base", "--is-ancestor", w.head, `refs/heads/${primary}`));

  say.line(head);
  if (inUse(w.path)) kept++;
  else if (!dirty && merged) {
    say.line(`  ${paint.faint(`clean; HEAD already merged into ${primary}`)}`);
    if (dryRun) say.line(`  ${paint.faint(`[dry-run] would remove worktree ${w.path}`)}`);
    else await removeDetached(w.path, w.locked, ` (merged into ${primary})`);
  } else if (yes && !dirty && now - ts >= STALE_AFTER) {
    if (dryRun) say.line(`  ${paint.faint(`[dry-run] would remove worktree ${w.path} (clean, last commit ${age})`)}`);
    else await removeDetached(w.path, w.locked, ` (clean, last commit ${age})`);
  } else if (yes || !tty) {
    say.skip(`  kept ${w.path} (detached worktree, no tty/-y in use)`);
    kept++;
  } else if (dryRun) say.line(`  ${paint.faint(`[dry-run] would ask what to do with ${w.path}`)}`);
  else if ((await ask.choose(`Detached worktree ${w.path}`, ["Keep", "Remove worktree"], 0)) === 1) await removeDetached(w.path, w.locked, "");
  else {
    say.skip(`  kept ${w.path}`);
    kept++;
  }
  say.line("");
}

run(main);

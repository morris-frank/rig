#!/usr/bin/env bun
/**
 * git-auto-commit: gate the change, have llm write a Conventional Commit message for it, commit,
 * push. Linear: it asks at most a split menu, Commit/Edit/Cancel and a push or PR confirmation.
 * The repo AGENTS.md ("git tools") is the spec; this file follows it.
 */
import { existsSync, mkdtempSync, openSync, closeSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { Exit, ask, cli, die, editorArgv, exec, inherit, interactive, paint, run, say, spin } from "tui-kit";
import { buildPlan, describeGroup, filterPlan, parsePlanSig, planChoices, planSig, type Plan } from "./plan";
import { bashRandom, localIso, smoothedCommitEpoch } from "./smooth";
import {
  branchNameFromMessage,
  buildDiffContext,
  chompAll,
  cleanMessage,
  failedHooks,
  formatCommand,
  pickHeader,
  pluralize,
  preCommitFixedFiles,
  preCommitRealFailure,
  scrubUtf8,
} from "./text";

const HELP = `git-auto-commit: run the hooks, have llm write a Conventional Commit message from the diff, commit and push

Usage: git-auto-commit [-y] [-n] [-b|-pr] [--no-push] [--no-test] [-f] [-h]

  git-auto-commit              gate, propose, commit, push
  git-auto-commit -y           commit the proposal without asking
  git-auto-commit -pr          commit onto a new branch and open a pull request

  -y, --yes          commit without prompt (and push, and open the PR under -pr)
  -n, --print        print the message only (stdout)
  -b, --branch       commit onto a new branch named from the message, no pull request
  -pr, --pr          the same branch, and open a pull request from it
  --no-pr            commit onto the current branch (the default)
  --no-push          skip pushing
  --no-test          skip the pre-push + test gate (still run pre-commit hooks)
  -f, --force        skip all hooks and tests
  -h, --help         this help

Default: commit onto the current branch (straight to main, where that is it). With staged,
unstaged and new files present, a terminal run asks how to split them into commits; each later
group re-runs the tool and the last one pushes. A commit made 00:30-07:00 gets a daytime
timestamp; one that lands in the future stays local.

Environment
  GIT_AUTO_COMMIT_MODEL              llm model (llm -m); default: llm's default model
  GIT_AUTO_COMMIT_MAX_FILE_LINES     per-file diff lines sent to llm (300)
  GIT_AUTO_COMMIT_MAX_FILE_BYTES     per-file diff bytes (50000)
  GIT_AUTO_COMMIT_MAX_TOTAL_BYTES    total diff bytes (150000)
  GIT_AUTO_COMMIT_PUSH_BRANCH        branch to push on a detached HEAD

Keys
  ↑ ↓ or 1-9   move / pick in a menu       enter   pick, or yes on a [Y/n] question
  y / n        answer a question           esc     cancel
  ^c           interrupt
`;

const PROMPT = `Generate a Conventional Commit message for this staged diff.
Format: type(scope): subject
- type: one of feat|fix|docs|style|refactor|perf|test|build|ci|chore|revert
- scope: required, single short token (e.g. ci, db, lab, query-server)
- subject: imperative, lowercase, no trailing period
Return only the commit message. No markdown.`;

// ── processes ────────────────────────────────────────────────────────────────

/** git, quietly; throws (→ one ERR line) on failure, like a failed command under `set -e`. */
async function git(...args: string[]): Promise<string> {
  const r = await exec(["git", ...args]);
  if (r.code !== 0) throw new Error(r.stderr.trim() || `git ${args[0]} exited ${r.code}`);
  return r.stdout;
}
/** git, for its exit code only. */
const gitOk = async (...args: string[]) => (await exec(["git", ...args])).code === 0;
const gitZ = async (...args: string[]) => (await git(...args)).split("\0").filter(Boolean);

/** Run with stdout and stderr interleaved into one log, as `cmd >log 2>&1`. */
async function logged(argv: string[], opts: { env?: Record<string, string>; input?: Uint8Array } = {}) {
  const dir = mkdtempSync(join(process.env.TMPDIR || tmpdir(), "git-auto-commit-run."));
  const path = join(dir, "log");
  const fd = openSync(path, "w");
  try {
    const p = Bun.spawn(argv, {
      stdin: opts.input ? opts.input : "ignore",
      stdout: fd,
      stderr: fd,
      env: { ...process.env, ...opts.env },
    });
    const code = await p.exited;
    return { code, log: readFileSync(path, "utf8") };
  } catch (err) {
    return { code: 127, log: `${(err as Error).message}\n` };
  } finally {
    closeSync(fd);
    rmSync(dir, { recursive: true, force: true });
  }
}

/** A quiet step: nothing on success; `WARN <title> failed: <command>` and its output otherwise. */
function showFailure(title: string, log: string, argv: string[]) {
  say.warn(`${title} failed: ${formatCommand(argv)}`);
  if (log) process.stderr.write(log);
  else say.warn(`${title} produced no output`);
}

async function quiet(title: string, argv: string[], env?: Record<string, string>): Promise<boolean> {
  const r = await logged(argv, { env });
  if (r.code !== 0) showFailure(title, r.log, argv);
  return r.code === 0;
}

/** The spinner on a terminal; piped, nothing extra (the bash version printed no phase lines). */
const busy = <T>(label: string, work: Promise<T>) => (process.stderr.isTTY ? spin(label, work) : work);

const has = (cmd: string) => !!Bun.which(cmd);

/** [Y/n]; without a terminal it answers yes, as the bash `confirm` did. */
const confirm = async (question: string) => (interactive() ? ask.confirm(question, { destructive: false }) : true);

const bold = (s: string) => paint.bold(s);
const faint = (s: string) => paint.faint(s);
const faintPathTail = (path: string) => {
  const slash = path.lastIndexOf("/");
  return slash < 0 ? bold(path) : faint(path.slice(0, slash + 1)) + bold(path.slice(slash + 1));
};
const indent = (msg: string) => process.stderr.write(msg.split("\n").map((l) => `  ${l}\n`).join(""));

// ── repo state ───────────────────────────────────────────────────────────────

async function remoteName(): Promise<string> {
  if (await gitOk("remote", "get-url", "origin")) return "origin";
  const r = await exec(["git", "remote"]);
  return r.stdout.split("\n")[0] ?? "";
}

async function upstreamOf(): Promise<string> {
  if (!(await gitOk("rev-parse", "--verify", "--quiet", "@{u}"))) return "";
  return (await git("rev-parse", "--abbrev-ref", "@{u}")).trim();
}

async function behindAhead(upstream: string): Promise<[number, number]> {
  const [b = "0", a = "0"] = (await git("rev-list", "--left-right", "--count", `${upstream}...HEAD`)).trim().split(/\s+/);
  return [+b, +a];
}

async function statusSummary(detail: string) {
  const branch = (await exec(["git", "rev-parse", "--abbrev-ref", "HEAD"])).stdout.trim() || "HEAD";
  const upstream = await upstreamOf();
  const remote = await remoteName();
  let line = `branch ${branch}`;
  if (upstream) {
    const [behind, ahead] = await behindAhead(upstream);
    line += ` tracking ${upstream}` + (ahead > 0 || behind > 0 ? ` (ahead ${ahead}, behind ${behind})` : " (up to date)");
  } else if (remote) line += ` with remote ${remote} (no upstream)`;
  else line += " with no remote";
  say.line(faint(detail));
  say.line(bold(line));

  const lines = (s: string) => s.split("\n").filter((l) => l.trim());
  const staged = lines(await git("diff", "--cached", "--name-only"));
  const modified = lines(await git("diff", "--name-only", "--diff-filter=M"));
  const untracked = lines(await git("ls-files", "--others", "--exclude-standard"));
  if (!staged.length && !modified.length && !untracked.length) {
    say.ok("working tree clean");
    return;
  }
  say.line(`${bold("Status:")} staged=${staged.length} modified=${modified.length} untracked=${untracked.length}`);
  for (const [label, paths] of [["Staged", staged], ["Modified", modified], ["Untracked", untracked]] as const) {
    if (!paths.length) continue;
    say.line(bold(`${label}:`));
    for (const p of paths) say.line(`  ${faintPathTail(p)}`);
  }
}

/** A crashed git leaves index.lock behind and every later git call fails; offer to remove it. */
async function clearStaleIndexLock() {
  const lock = (await git("rev-parse", "--path-format=absolute", "--git-path", "index.lock")).trim();
  if (!existsSync(lock)) return;
  say.warn(`index lock exists: ${lock} (another git process may be running)`);
  if (!interactive()) die(`remove ${lock} and retry`);
  if (!(await confirm("Remove the lock file and continue?"))) die(`aborted: ${lock} still present`);
  rmSync(lock, { force: true });
}

/** Export the repo's .env into this process (and so every child), as `set -a; source .env`. */
async function sourceDotenv() {
  if (!existsSync(".env")) return;
  const r = await exec(["bash", "-c", "set -a; source ./.env >/dev/null 2>&1; env -0"]);
  for (const kv of r.stdout.split("\0")) {
    const eq = kv.indexOf("=");
    if (eq <= 0) continue;
    const k = kv.slice(0, eq);
    if (k === "_" || k === "SHLVL") continue;
    process.env[k] = kv.slice(eq + 1);
  }
}

async function miseTasks(): Promise<string[]> {
  if (!has("mise")) return [];
  return (await exec(["mise", "tasks"])).stdout.split("\n");
}

// ── gates ────────────────────────────────────────────────────────────────────

/**
 * In mise-scaffolded repos the `language: system` hooks exec mise-managed binaries; running
 * pre-commit through `mise exec` puts them on PATH even from a shell without `mise activate`.
 */
const preCommitCmd = () =>
  has("mise") && (existsSync("mise.toml") || existsSync(".mise.toml")) ? ["mise", "exec", "--", "pre-commit"] : ["pre-commit"];

function showPreCommitFailure(log: string) {
  const hooks = failedHooks(log);
  if (hooks.length) say.warn(`pre-commit failed: ${hooks.join(", ")}`);
  if (log) process.stderr.write(log);
}

/** pre-commit stashes unstaged changes; hook auto-fixes on the same file roll back on conflict. */
async function fixupUnstagedOverlap(autoStage: boolean, preserveStagedOnly: boolean) {
  const overlap: string[] = [];
  for (const path of await gitZ("diff", "--cached", "--name-only", "-z"))
    if (!(await gitOk("diff", "--quiet", "--", path))) overlap.push(path);
  if (!overlap.length) return;
  if (preserveStagedOnly) {
    say.warn("leaving overlapping unstaged changes for the next commit run");
    for (const p of overlap) say.line(`  ${p}`);
    return;
  }
  if (autoStage) say.ok("staging unstaged changes in files being committed");
  else {
    say.warn("unstaged changes overlap with staged files:");
    for (const p of overlap) say.line(`  ${p}`);
    if (!(await confirm("Stage overlapping changes and continue?"))) die("pre-commit aborted");
  }
  for (const p of overlap) await exec(["git", "add", "--", p]);
}

async function preCommitOnStaged(autoStage: boolean, preserveStagedOnly: boolean): Promise<boolean> {
  if (!existsSync(".pre-commit-config.yaml")) return true;
  if (!has("pre-commit")) {
    say.skip("pre-commit config present but pre-commit is not on PATH");
    return true;
  }
  const cmd = preCommitCmd();
  await fixupUnstagedOverlap(autoStage, preserveStagedOnly);
  for (let attempt = 0; attempt < 5; attempt++) {
    const r = await busy("pre-commit", logged([...cmd, "run"]));
    if (r.code === 0) return true;
    if (preCommitRealFailure(r.log)) {
      showPreCommitFailure(r.log);
      return false;
    }
    if (preCommitFixedFiles(r.log) || !(await gitOk("diff", "--quiet"))) {
      say.ok("pre-commit applied fixes; re-staging");
      for (const p of await gitZ("diff", "--cached", "--name-only", "-z")) await exec(["git", "add", "--", p]);
      await exec(["git", "add", "-u"]);
      continue;
    }
    showPreCommitFailure(r.log);
    return false;
  }
  die("pre-commit kept modifying files; review changes and try again");
}

/**
 * The repo's pre-push hooks own its test policy; `mise run test` runs directly only when no
 * pre-push hook ran, so a pre-push hook that already runs the suite doesn't run it twice.
 */
async function fullFlowGate(): Promise<boolean> {
  let prePushRan = false;
  if (existsSync(".pre-commit-config.yaml")) {
    if (!has("pre-commit")) say.skip("pre-push skipped; pre-commit is not on PATH");
    else {
      const r = await busy("pre-push", logged([...preCommitCmd(), "run", "--hook-stage", "pre-push", "--all-files"]));
      if (r.code !== 0) {
        showPreCommitFailure(r.log);
        return false;
      }
      prePushRan = true;
    }
  }
  if (!prePushRan && (await miseTasks()).some((l) => l.split(/\s+/)[0] === "test")) {
    if (!(await busy("tests", quiet("tests", ["mise", "run", "test"])))) die("tests failed");
  }
  return true;
}

// ── push ─────────────────────────────────────────────────────────────────────

type Protected = { remote: string; upstream: string; branch: string };

/** Fetch, push when ahead, else show where the branch stands. Returns the branch when it is protected. */
async function pushIfRemote(confirmPush: boolean, noVerify: boolean): Promise<Protected | undefined> {
  const verify = noVerify ? ["--no-verify"] : [];
  const remote = await remoteName();
  if (!remote) {
    await statusSummary("no remote configured");
    return;
  }
  const branch = (await exec(["git", "symbolic-ref", "--quiet", "--short", "HEAD"])).stdout.trim() || process.env.GIT_AUTO_COMMIT_PUSH_BRANCH || "";
  if (!branch) die("detached HEAD; create a branch or set GIT_AUTO_COMMIT_PUSH_BRANCH before pushing");
  const upstream = await upstreamOf();

  if (!(await busy("fetch", quiet("fetch", ["git", "fetch", "--prune", "--no-write-fetch-head", remote])))) die("fetch failed");

  let ahead = 0;
  let behind = 0;
  if (upstream) [behind, ahead] = await behindAhead(upstream);
  else if (await gitOk("rev-parse", "--verify", "HEAD")) ahead = +(await exec(["git", "rev-list", "--count", "HEAD"])).stdout.trim() || 0;

  if (ahead === 0) {
    await statusSummary("nothing to push");
    return;
  }
  if (confirmPush) {
    if (!(await confirm(`Push to ${remote}?`))) {
      say.skip("not pushed");
      return;
    }
  } else say.line(bold(`pushing ${branch} to ${remote}`));

  if (upstream) {
    if (behind > 0 && !(await quiet("rebase", ["git", "rebase", "--autostash", upstream]))) die("rebase failed");
    // A branch protected by a "changes must go through a pull request" rule rejects the push;
    // hand the commits to a PR instead of dying.
    const r = await busy("push", logged(["git", "push", ...verify]));
    if (r.code !== 0) {
      if (/GH013|protected branch|through a pull request/.test(r.log)) {
        say.warn(`${branch} is protected; moving the commits to a pull request`);
        return { remote, upstream, branch };
      }
      showFailure("push", r.log, ["git", "push"]);
      die("push failed");
    }
  } else if (!(await busy("push", quiet("push", ["git", "push", ...verify, "-u", remote, `HEAD:refs/heads/${branch}`])))) die("push failed");
  say.ok(`pushed to ${remote}`);
}

// ── main ─────────────────────────────────────────────────────────────────────

/** -b, -pr and --no-pr each set the destination; the last one given wins. */
function destination(argv: string[]): { newBranch: boolean; openPr: boolean } {
  let d = { newBranch: false, openPr: false };
  for (const a of argv) {
    if (a === "-b" || a === "--branch" || /^-[a-z]*b[a-z]*$/.test(a)) d = { newBranch: true, openPr: false };
    else if (a === "--pr") d = { newBranch: true, openPr: true };
    else if (a === "--no-pr") d = { newBranch: false, openPr: false };
  }
  return d;
}

/**
 * Bun loads ./.env (and .env.local, …) from the cwd at startup. This tool's contract is the repo
 * root's .env, sourced as shell, and none at all on a GIT_AUTO_COMMIT_RUNTIME_READY continuation.
 * The formula and the re-exec pass --no-env-file; started without it next to such a file, start
 * again with it, minus the keys Bun loaded (a key the caller had set to the same name is lost too).
 */
const BUN_ENV_FILES = [".env", ".env.local", ".env.development", ".env.production", ".env.test", ".env.development.local", ".env.production.local", ".env.test.local"];
async function relaunchWithoutBunEnv() {
  const files = BUN_ENV_FILES.filter((f) => existsSync(f));
  if (process.execArgv.includes("--no-env-file") || !files.length) return;
  const loaded = new Set(files.flatMap((f) => [...readFileSync(f, "utf8").matchAll(/^\s*(?:export\s+)?([A-Za-z_][A-Za-z0-9_.-]*)\s*[=:]/gm)].map((m) => m[1]!)));
  const env = Object.fromEntries(Object.entries(process.env).filter(([k]) => !loaded.has(k)));
  process.on("SIGINT", () => {}); // ^C belongs to the child
  const p = Bun.spawn([process.execPath, "--no-env-file", ...process.execArgv, Bun.main, ...process.argv.slice(2)], { env, stdio: ["inherit", "inherit", "inherit"] });
  throw new Exit(await p.exited);
}

async function main() {
  await relaunchWithoutBunEnv();
  const argv = process.argv.slice(2).map((a) => (a === "-pr" ? "--pr" : a)); // -pr is one flag, not -p -r
  const { values: o } = cli(HELP, {
    yes: { type: "boolean", short: "y" },
    print: { type: "boolean", short: "n" },
    branch: { type: "boolean", short: "b" },
    pr: { type: "boolean" },
    "no-pr": { type: "boolean" },
    "no-push": { type: "boolean" },
    "no-test": { type: "boolean" },
    "skip-test": { type: "boolean" },
    "skip-tests": { type: "boolean" },
    force: { type: "boolean", short: "f" },
  }, { argv });
  const yes = !!o.yes;
  const printOnly = !!o.print;
  const noPush = !!o["no-push"];
  const noTest = !!(o["no-test"] || o["skip-test"] || o["skip-tests"]);
  const force = !!o.force;
  let { newBranch, openPr } = destination(argv);

  if (!has("llm")) die("required command not found: llm");
  if (openPr && !has("gh")) die("required command not found: gh");
  if (!(await gitOk("rev-parse", "--git-dir"))) die("not a git repository");
  process.chdir((await git("rev-parse", "--show-toplevel")).trim());
  await clearStaleIndexLock();
  if (process.env.GIT_AUTO_COMMIT_RUNTIME_READY !== "1") await sourceDotenv();

  if ((await miseTasks()).some((l) => /^format\b/.test(l)) && !(await busy("formatting", quiet("formatting", ["mise", "run", "format"]))))
    throw new Exit(1);

  // ── plan how staged / unstaged / new changes map onto commits ─────────────
  const stagedPresent = !(await gitOk("diff", "--cached", "--quiet"));
  const unstaged = await gitZ("diff", "--name-only", "-z");
  const newFiles = await gitZ("ls-files", "--others", "--exclude-standard", "-z");
  const present = (stagedPresent ? "S" : "") + (unstaged.length ? "U" : "") + (newFiles.length ? "N" : "");
  if (!present) {
    // say where the branch stands, so a clean tree doesn't read as a dead end
    await statusSummary("nothing to stage or commit");
    if (has("gh")) {
      const r = await exec(["gh", "pr", "view", "--json", "number,state,url", "-q", '"#\\(.number) \\(.state | ascii_downcase) \\(.url)"']);
      if (r.code === 0) say.line(`${bold("PR:")} ${chompAll(r.stdout)}`);
    }
    die("nothing to stage or commit");
  }

  let plan: Plan;
  if (process.env.GIT_AUTO_COMMIT_PLAN) plan = parsePlanSig(process.env.GIT_AUTO_COMMIT_PLAN); // a split's continuation
  else if (printOnly) plan = stagedPresent ? ["S"] : buildPlan("all", present); // reflect what is staged, else everything
  else if (present.length >= 2 && interactive()) {
    const choices = planChoices(present);
    if (choices.length <= 1) plan = buildPlan("all", present);
    else {
      const pick = await ask.choose("How should these changes be committed?", choices.map((c) => c.label));
      if (pick === null) die("no commit split selected");
      plan = choices[pick]!.plan;
    }
  } else plan = buildPlan("all", present);

  plan = filterPlan(plan, present);
  if (!plan.length) die("nothing to commit");
  const [thisGroup, ...remaining] = plan as [string, ...string[]];

  if (thisGroup.includes("U") && unstaged.length) await git("add", "-A", "--", ...unstaged);
  if (thisGroup.includes("N") && newFiles.length) await git("add", "--", ...newFiles);
  const stagedNow = await gitZ("diff", "--cached", "--name-only", "-z");
  if (!stagedNow.length) die("nothing staged");
  say.line(bold(`Staging ${describeGroup(thisGroup)} (${pluralize(stagedNow.length, "file")}):`));
  for (const p of stagedNow) say.line(`  ${faintPathTail(p)}`);

  // ── gates, before anything reaches the model ──────────────────────────────
  if (force) say.warn("skipping pre-commit hooks (--force)");
  else if (!(await preCommitOnStaged(yes, remaining.length > 0))) die("pre-commit failed");

  if (force || noTest) say.warn(`skipping pre-push and test gate (${force ? "--force" : "--no-test"})`);
  else if (!(await fullFlowGate())) die("full-flow gate failed");

  // ── the message ───────────────────────────────────────────────────────────
  const num = (v: string | undefined, d: number) => (v && /^\d+$/.test(v) ? +v : d);
  const lim = {
    fileLines: num(process.env.GIT_AUTO_COMMIT_MAX_FILE_LINES, 300),
    fileBytes: num(process.env.GIT_AUTO_COMMIT_MAX_FILE_BYTES, 50000),
    totalBytes: num(process.env.GIT_AUTO_COMMIT_MAX_TOTAL_BYTES, 150000),
  };
  const files = await gitZ("diff", "--cached", "--name-only", "-z");
  const diff = buildDiffContext(files, (f) => Buffer.from(Bun.spawnSync(["git", "diff", "--cached", "--", f]).stdout), lim);
  const stat = chompAll(await git("diff", "--cached", "--stat"));
  // a stray non-UTF-8 byte (or a binary blob) would crash llm's stdin decode
  const input = scrubUtf8(Buffer.concat([Buffer.from(`--- Diff Stat ---\n${stat}\n\n--- Diff ---\n`), diff, Buffer.from("\n")]));

  // llm's default model unless GIT_AUTO_COMMIT_MODEL names one; a reasoning model's thinking
  // can eat a small token cap and leave no answer, so the cap is raised
  const model = process.env.GIT_AUTO_COMMIT_MODEL ? ["-m", process.env.GIT_AUTO_COMMIT_MODEL] : [];
  const llmArgv = ["llm", ...model, "-o", "max_tokens", "4096", PROMPT];
  const r = await busy("writing the message", logged(llmArgv, { input }));
  if (r.code !== 0) {
    showFailure("suggest", r.log, llmArgv);
    throw new Exit(1);
  }
  let msg = cleanMessage(r.log);
  if (!msg) die("empty commit message from llm");
  msg = pickHeader(msg);

  if (printOnly) {
    process.stdout.write(msg + "\n");
    return;
  }

  say.line(bold("Proposed:"));
  indent(msg);

  if (!yes) {
    if (!interactive()) die("not a tty; use -y or -n");
    const pick = await ask.choose("Commit message action", ["Commit", "Edit", "Cancel"]);
    if (pick === null || pick === 2) {
      say.line("aborted");
      return;
    }
    if (pick === 1) {
      const dir = mkdtempSync(join(process.env.TMPDIR || tmpdir(), "git-auto-commit."));
      const path = join(dir, "COMMIT_MESSAGE");
      writeFileSync(path, msg + "\n");
      try {
        await inherit(editorArgv(path));
        msg = cleanMessage(readFileSync(path, "utf8"));
      } finally {
        rmSync(dir, { recursive: true, force: true });
      }
      if (!msg) die("empty message");
      say.line(bold("Using:"));
      indent(msg);
    }
  }

  // ── -b / -pr: a new branch named from the message ─────────────────────────
  // Cut here, not at startup, because the name does not exist until the message does. A split
  // plan cuts it once, on the first run, and hands it forward.
  let prBranch = "";
  if (newBranch && process.env.GIT_AUTO_COMMIT_ON_BRANCH !== "1") {
    const base = branchNameFromMessage(msg);
    if (!base) die(`could not derive a branch name from: ${msg}`);
    let candidate = base;
    for (let n = 2; await gitOk("show-ref", "--verify", "--quiet", `refs/heads/${candidate}`); n++) candidate = `${base}-${n}`;
    prBranch = candidate;
    if (!(await quiet(`branch ${prBranch}`, ["git", "switch", "-c", prBranch]))) die(`could not create branch ${prBranch}`);
    say.ok(`on new branch ${prBranch}`);
  } else if (newBranch) {
    prBranch = (await exec(["git", "symbolic-ref", "--quiet", "--short", "HEAD"])).stdout.trim();
  }

  // ── commit, with an off-hours timestamp smoothed onto the day ─────────────
  const head = (await exec(["git", "log", "-1", "--format=%ct"])).stdout.trim();
  const smoothed = smoothedCommitEpoch(Math.floor(Date.now() / 1000), /^\d+$/.test(head) ? +head : null, bashRandom);
  const dateEnv: Record<string, string> = smoothed === null ? {} : { GIT_AUTHOR_DATE: localIso(smoothed), GIT_COMMITTER_DATE: localIso(smoothed) };
  const commitArgv = ["git", "commit", "--no-verify", "-m", msg];
  const c = await logged(commitArgv, { env: dateEnv });
  if (c.code !== 0) {
    showFailure("committing", c.log, smoothed === null ? commitArgv : ["env", ...Object.entries(dateEnv).map(([k, v]) => `${k}=${v}`), ...commitArgv]);
    throw new Exit(1);
  }
  say.ok("committed");

  if (remaining.length) {
    // The destination forwards explicitly rather than being re-derived, so a split plan neither
    // acquires a pull request mid-chain nor loses one. Any branch exists by now, so
    // GIT_AUTO_COMMIT_ON_BRANCH makes the next run commit onto it; the last run opens the PR.
    const next = [
      ...(yes ? ["-y"] : []),
      ...(noPush ? ["--no-push"] : []),
      ...(noTest ? ["--no-test"] : []),
      ...(force ? ["--force"] : []),
      openPr ? "-pr" : newBranch ? "-b" : "--no-pr",
    ];
    const code = await inherit([process.execPath, "--no-env-file", Bun.main, ...next], {
      env: { GIT_AUTO_COMMIT_RUNTIME_READY: "1", GIT_AUTO_COMMIT_PLAN: planSig(remaining), GIT_AUTO_COMMIT_ON_BRANCH: newBranch ? "1" : "0" },
    });
    throw new Exit(code);
  }

  // A commit the smoother rolled into tomorrow morning is in the future; pushing it would
  // publish a timestamp that has not happened yet, so it stays local.
  const committed = +(await exec(["git", "log", "-1", "--format=%ct"])).stdout.trim() || 0;
  let prot: Protected | undefined;
  if (committed > Math.floor(Date.now() / 1000)) say.skip("commit timestamp is in the future; keeping this local (not pushing)");
  else if (noPush) say.skip("push skipped (--no-push)");
  // the pre-push gate already ran (or was skipped on purpose), so the real push skips the hooks
  else prot = await pushIfRemote(!yes, true);

  // ── protected branch: move the unpushed commits onto a PR branch ──────────
  if (prot) {
    prBranch = branchNameFromMessage(msg);
    if (!prBranch) die(`could not derive a branch name from: ${msg}`);
    if (!(await quiet(`branch ${prBranch}`, ["git", "switch", "-c", prBranch]))) die(`could not create branch ${prBranch}`);
    await git("branch", "-f", prot.branch, prot.upstream);
    if (!(await quiet("push", ["git", "push", "--no-verify", "-u", prot.remote, `HEAD:refs/heads/${prBranch}`]))) die("push failed");
    say.ok(`pushed ${prBranch}; ${prot.branch} reset to ${prot.upstream}`);
    openPr = true;
  }

  // ── the pull request, only once the branch reached the remote ─────────────
  if (openPr) {
    if (!(await gitOk("rev-parse", "--verify", "--quiet", "@{u}"))) say.skip("branch not pushed; no pull request opened");
    else {
      const title = msg.split("\n")[0]!;
      const body = msg.slice(title.length).replace(/^\n/, "");
      if (yes || (await confirm(`Open a pull request for ${prBranch}?`))) {
        const prArgv = ["gh", "pr", "create", "--head", prBranch, "--title", title, "--body", body];
        const p = await busy("pull request", logged(prArgv));
        if (p.code !== 0) {
          showFailure("pull request", p.log, prArgv);
          die("gh pr create failed");
        }
        say.ok("pull request opened");
        say.line(`  ${bold(p.log.match(/https:\/\/\S*/g)?.pop() ?? "")}`);
      } else say.skip("no pull request opened");
    }
  }
}

run(main);

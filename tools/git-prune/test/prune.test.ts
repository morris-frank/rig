/**
 * git-prune end to end on throwaway repos, without a terminal, with a fake `gh` first on PATH.
 * Nothing here touches a real repo: every repo lives under a fresh temp dir.
 */
import { afterAll, describe, expect, test } from "bun:test";
import { chmodSync, existsSync, mkdtempSync, realpathSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";

const MAIN = join(import.meta.dir, "../src/main.ts");
const roots: string[] = [];
afterAll(() => roots.forEach((r) => rmSync(r, { recursive: true, force: true })));

/**
 * The environment without any GIT_* variable: under a git hook GIT_DIR, GIT_INDEX_FILE and
 * friends point at the repo being committed, and would aim both the fixture and the tool at it.
 */
const clean = Object.fromEntries(Object.entries(process.env).filter(([k]) => !k.startsWith("GIT_")));
const ID = { GIT_AUTHOR_NAME: "t", GIT_AUTHOR_EMAIL: "t@t", GIT_COMMITTER_NAME: "t", GIT_COMMITTER_EMAIL: "t@t" };

const now = Math.floor(Date.now() / 1000);
const OLD = now - 5 * 86400;

function sh(cwd: string, ...argv: string[]) {
  const p = Bun.spawnSync(argv, { cwd, env: { ...clean, ...ID } });
  if (p.exitCode !== 0) throw new Error(`${argv.join(" ")}: ${p.stderr.toString()}`);
  return p.stdout.toString();
}
const git = (cwd: string, ...args: string[]) => sh(cwd, "git", ...args);
function commit(cwd: string, msg: string, when = now) {
  const p = Bun.spawnSync(["git", "commit", "-q", "--allow-empty", "-m", msg], {
    cwd,
    env: { ...clean, ...ID, GIT_AUTHOR_DATE: `@${when}`, GIT_COMMITTER_DATE: `@${when}` },
  });
  if (p.exitCode !== 0) throw new Error(p.stderr.toString());
}

/**
 * origin + clone, the main worktree parked on a feature branch, and one of everything:
 * merged/closed/open PRs, a gone upstream, unknown-origin branches (old clean, recent dirty),
 * a locked worktree on a merged PR, and detached worktrees (merged, old diverged, dirty, locked).
 */
function fixture(prs: Record<string, string> = { "merged-pr": "MERGED", "closed-pr": "CLOSED", "open-pr": "OPEN", "locked-merged": "MERGED" }) {
  const root = realpathSync(mkdtempSync(join(tmpdir(), "git-prune-test-")));
  roots.push(root);
  const repo = join(root, "repo");
  git(root, "init", "-q", "--bare", "-b", "main", "origin.git");
  git(root, "clone", "-q", "origin.git", "repo");
  commit(repo, "init", OLD);
  git(repo, "push", "-q", "origin", "main");
  git(repo, "remote", "set-head", "origin", "main");
  for (const [b, when] of [["merged-pr", now], ["closed-pr", OLD], ["open-pr", now], ["gone-upstream", now], ["claude/old-clean", OLD], ["recent-dirty", now], ["locked-merged", now], ["parked", now]] as const) {
    git(repo, "checkout", "-q", "-b", b, "main");
    commit(repo, b, when);
    git(repo, "checkout", "-q", "main");
  }
  git(repo, "push", "-q", "-u", "origin", "gone-upstream");
  git(repo, "push", "-q", "origin", "--delete", "gone-upstream");
  const wt = (name: string, ...args: string[]) => (git(repo, "worktree", "add", "-q", join(root, name), ...args), join(root, name));
  wt("wt-merged", "merged-pr");
  wt("wt-old", "claude/old-clean");
  writeFileSync(join(wt("wt-dirty", "recent-dirty"), "new.txt"), "x");
  git(repo, "worktree", "lock", wt("wt-locked", "locked-merged"));
  wt("det-merged", "--detach", "main");
  commit(wt("det-old", "--detach", "main"), "diverged", OLD);
  writeFileSync(join(wt("det-dirty", "--detach", "main"), "u.txt"), "y");
  git(repo, "worktree", "lock", wt("det-locked", "--detach", "main"));
  git(repo, "checkout", "-q", "parked");

  const bin = join(root, "bin");
  sh(root, "mkdir", "bin");
  writeFileSync(join(bin, "prs.json"), JSON.stringify(prs));
  writeFileSync(
    join(bin, "gh"),
    `#!/usr/bin/env bun
const [a, b, ...rest] = process.argv.slice(2);
if (a === "repo" && b === "view") { console.log("me/repo"); process.exit(0); }
if (a === "pr" && b === "list") {
  const head = rest[rest.indexOf("--head") + 1];
  const state = (await Bun.file(${JSON.stringify(join(bin, "prs.json"))}).json())[head];
  console.log(JSON.stringify(state ? [{ state, title: head + " title", url: "https://example.test/" + head }] : []));
  process.exit(0);
}
process.exit(1);
`,
  );
  chmodSync(join(bin, "gh"), 0o755);
  return { root, repo, bin };
}

function prune(fx: { root: string; repo: string; bin: string }, ...flags: string[]) {
  const p = Bun.spawnSync(["bun", MAIN, ...flags], {
    cwd: fx.repo,
    stdin: "ignore",
    env: { ...clean, NO_COLOR: "1", PATH: `${fx.bin}:${process.env.PATH}`, MARIO_WORKSPACE_ROOT: join(fx.root, "nofences") },
  });
  return { code: p.exitCode, out: p.stdout.toString(), err: p.stderr.toString() };
}
const branches = (repo: string) => git(repo, "for-each-ref", "refs/heads", "--format=%(refname:short)").split("\n").filter(Boolean).sort();

describe("git-prune", () => {
  test("-n changes nothing and says what it would do", () => {
    const fx = fixture();
    const before = branches(fx.repo);
    const r = prune(fx, "-n");
    expect(r.code).toBe(0);
    expect(r.out).toBe("");
    expect(branches(fx.repo)).toEqual(before);
    expect(git(fx.repo, "rev-parse", "--abbrev-ref", "HEAD").trim()).toBe("parked");
    for (const d of ["wt-merged", "det-merged", "det-locked"]) expect(existsSync(join(fx.root, d))).toBe(true);
    expect(r.err).toContain(`[dry-run] would switch ${fx.repo} to main`);
    expect(r.err).toContain(`[dry-run] would remove worktree ${join(fx.root, "wt-merged")} and delete branch merged-pr`);
    expect(r.err).toContain("[dry-run] would delete branch closed-pr");
    expect(r.err).toContain("[dry-run] would delete branch gone-upstream");
    expect(r.err).toContain("SKIP   no tty; leaving open-pr alone (PR still open)");
    expect(r.err).toContain("SKIP   kept claude/old-clean (unknown origin, no tty/-y in use)");
    expect(r.err).toContain(`[dry-run] would remove worktree ${join(fx.root, "det-merged")}`);
    expect(r.err.trim().split("\n").at(-1)).toBe("0 deleted · 6 kept");
  });

  test("-y does the safe cleanup and keeps open, dirty, recent and locked work", () => {
    const fx = fixture();
    const r = prune(fx, "-y");
    expect(r.code).toBe(0);
    expect(git(fx.repo, "rev-parse", "--abbrev-ref", "HEAD").trim()).toBe("main");
    expect(branches(fx.repo)).toEqual(["locked-merged", "main", "open-pr", "parked", "recent-dirty"]);
    expect(r.err).toContain("OK   deleted merged-pr (PR MERGED)");
    expect(r.err).toContain("OK   deleted closed-pr (PR CLOSED)");
    expect(r.err).toContain("OK   deleted gone-upstream (upstream gone)");
    expect(r.err).toContain("OK   deleted claude/old-clean (no PR, clean, last commit 5d ago)");
    expect(r.err).toContain("SKIP   kept open-pr (-y in use; PR still open)");
    expect(r.err).toContain(`WARN   worktree ${join(fx.root, "wt-locked")} is locked; leaving it alone`);
    expect(r.err).toContain("WARN   leaving locked-merged alone too");
    expect(existsSync(join(fx.root, "wt-merged"))).toBe(false);
    expect(existsSync(join(fx.root, "det-merged"))).toBe(false);
    expect(existsSync(join(fx.root, "det-old"))).toBe(false); // clean, diverged, idle 5 days
    expect(existsSync(join(fx.root, "det-dirty"))).toBe(true);
    expect(existsSync(join(fx.root, "det-locked"))).toBe(true);
    expect(existsSync(join(fx.root, "wt-dirty", "new.txt"))).toBe(true);
  });

  test("without a terminal and without -y it asks nothing and keeps anything it would have asked about", () => {
    const fx = fixture();
    const r = prune(fx);
    expect(r.code).toBe(0);
    expect(r.err).not.toContain("? ");
    expect(branches(fx.repo)).toEqual(["claude/old-clean", "locked-merged", "main", "open-pr", "parked", "recent-dirty"]);
    expect(existsSync(join(fx.root, "det-old"))).toBe(true);
    expect(existsSync(join(fx.root, "det-locked"))).toBe(true);
    expect(r.err).toContain(`SKIP   kept ${join(fx.root, "det-old")} (detached worktree, no tty/-y in use)`);
  });

  test("a worktree some process works in is never removed, merged PR or not", async () => {
    const fx = fixture();
    const busy = Bun.spawn(["sleep", "30"], { cwd: join(fx.root, "wt-merged") });
    try {
      await Bun.sleep(200);
      const r = prune(fx, "-y");
      expect(r.err).toContain(`WARN   worktree ${join(fx.root, "wt-merged")} has a process working in it; leaving it alone`);
      expect(branches(fx.repo)).toContain("merged-pr");
      expect(existsSync(join(fx.root, "wt-merged"))).toBe(true);
    } finally {
      busy.kill();
    }
  });

  test("without gh every branch is a best guess", () => {
    const fx = fixture();
    writeFileSync(join(fx.bin, "gh"), "#!/bin/sh\nexit 1\n");
    const r = prune(fx, "-n");
    expect(r.err).toContain("WARN gh not available/authenticated; every non-primary branch will be treated as best-guess");
    expect(r.err).not.toContain("PR MERGED");
    expect(r.err).toContain("no open PR; upstream branch is gone"); // still found without gh
  });

  test("a stale index.lock without a terminal stops the run", () => {
    const fx = fixture();
    writeFileSync(join(fx.repo, ".git", "index.lock"), "");
    const r = prune(fx);
    expect(r.code).toBe(1);
    expect(r.err).toContain(`ERR remove ${join(fx.repo, ".git", "index.lock")} and retry`);
    expect(branches(fx.repo)).toContain("merged-pr");
  });

  test("bad invocations: unknown flag is 2, not a repo is 1, -h is usage on stdout", () => {
    const fx = fixture();
    expect(prune(fx, "--frobnicate").code).toBe(2);
    const help = prune(fx, "-h");
    expect(help.code).toBe(0);
    expect(help.out).toContain("Usage: git-prune");
    const p = Bun.spawnSync(["bun", MAIN], { cwd: fx.root, stdin: "ignore", env: { ...clean, NO_COLOR: "1" } });
    expect(p.exitCode).toBe(1);
    expect(p.stderr.toString()).toContain("ERR not a git repository");
  });
});

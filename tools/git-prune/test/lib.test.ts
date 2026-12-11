import { describe, expect, test } from "bun:test";
import { cwdInside, guessSource, mainWorktreeOf, parsePr, parseWorktrees, pool, relativeTime } from "../src/lib";

describe("relativeTime", () => {
  test("each unit boundary, truncating", () => {
    expect(relativeTime(-5)).toBe("0s ago");
    expect(relativeTime(59)).toBe("59s ago");
    expect(relativeTime(60)).toBe("1m ago");
    expect(relativeTime(3599)).toBe("59m ago");
    expect(relativeTime(3600)).toBe("1h ago");
    expect(relativeTime(86400 * 2 + 5)).toBe("2d ago");
    expect(relativeTime(604800 * 3)).toBe("3w ago");
    expect(relativeTime(2629800 * 4)).toBe("4mo ago");
  });
});

describe("guessSource", () => {
  test("matches the branch name or the worktree directory, case-insensitively", () => {
    expect(guessSource("Claude/fix-thing")).toBe("claude");
    expect(guessSource("feature", "/tmp/wt/codex-123")).toBe("codex");
    expect(guessSource("feature", "/tmp/claude/plain")).toBe("unknown"); // only the last path part counts
    expect(guessSource("feature")).toBe("unknown");
  });
});

describe("parseWorktrees", () => {
  const porcelain = [
    "worktree /r", "HEAD aaa", "branch refs/heads/main", "",
    "worktree /w1", "HEAD bbb", "branch refs/heads/feat/x", "locked agent session", "",
    "worktree /w2", "HEAD ccc", "detached", "",
  ].join("\n");
  test("drops the main worktree, keeps detached ones with an empty branch", () => {
    expect(mainWorktreeOf(porcelain)).toBe("/r");
    expect(parseWorktrees(porcelain, "/r")).toEqual([
      { path: "/w1", branch: "feat/x", locked: true, head: "bbb" },
      { path: "/w2", branch: "", locked: false, head: "ccc" },
    ]);
  });
});

test("cwdInside matches the path itself and anything below it, not a sibling prefix", () => {
  expect(cwdInside(["/a/wt"], "/a/wt")).toBe(true);
  expect(cwdInside(["/a/wt/src"], "/a/wt")).toBe(true);
  expect(cwdInside(["/a/wt-2"], "/a/wt")).toBe(false);
});

test("parsePr takes the first PR, null for none or junk", () => {
  expect(parsePr('[{"state":"MERGED","title":"t","url":"u"}]')).toEqual({ state: "MERGED", title: "t", url: "u" });
  expect(parsePr("[]")).toBeNull();
  expect(parsePr("not json")).toBeNull();
});

test("pool keeps input order and bounds concurrency", async () => {
  let live = 0, peak = 0;
  const out = await pool([5, 1, 3, 2, 4], 2, async (n) => {
    peak = Math.max(peak, ++live);
    await Bun.sleep(n);
    live--;
    return n * 10;
  });
  expect(out).toEqual([50, 10, 30, 20, 40]);
  expect(peak).toBe(2);
});

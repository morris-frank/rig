/**
 * The pure parts of git-prune: time labels, the agent guess, parsing git's porcelain output.
 * Everything that touches a repo lives in main.ts.
 */

/** A clean unknown-origin branch or detached worktree idle this long is dropped under -y. */
export const STALE_AFTER = 2 * 86400;

/** `42s ago`, `5m ago`, `3h ago`, `2d ago`, `1w ago`, `4mo ago` (integer division, like the shell did). */
export function relativeTime(diff: number): string {
  const d = Math.max(0, Math.trunc(diff));
  if (d < 60) return `${d}s ago`;
  if (d < 3600) return `${Math.trunc(d / 60)}m ago`;
  if (d < 86400) return `${Math.trunc(d / 3600)}h ago`;
  if (d < 604800) return `${Math.trunc(d / 86400)}d ago`;
  if (d < 2629800) return `${Math.trunc(d / 604800)}w ago`;
  return `${Math.trunc(d / 2629800)}mo ago`;
}

const AGENTS = [
  "claude", "codex", "cursor", "copilot", "devin", "aider", "windsurf", "cody", "gemini",
  "jules", "replit", "cline", "amp", "sourcegraph", "opencode", "chatgpt",
];

/** Crude guess at which coding agent made a branch, from its name and its worktree's directory. */
export function guessSource(branch: string, path = ""): string {
  const hay = `${branch} ${path ? (path.replace(/\/+$/, "").split("/").pop() ?? "") : ""}`.toLowerCase();
  return AGENTS.find((a) => hay.includes(a)) ?? "unknown";
}

export type Worktree = { path: string; branch: string; locked: boolean; head: string };

/**
 * `git worktree list --porcelain` → every worktree except the main one (the first entry).
 * Detached worktrees are kept, with an empty branch, so they can be triaged on their own.
 */
export function parseWorktrees(porcelain: string, mainWorktree: string): Worktree[] {
  const out: Worktree[] = [];
  let cur: Worktree | null = null;
  const flush = () => {
    if (cur && cur.path && cur.path !== mainWorktree) out.push(cur);
    cur = null;
  };
  for (const line of porcelain.split("\n")) {
    if (line.startsWith("worktree ")) {
      flush();
      cur = { path: line.slice("worktree ".length), branch: "", locked: false, head: "" };
    } else if (!cur) continue;
    else if (line.startsWith("HEAD ")) cur.head = line.slice(5);
    else if (line.startsWith("branch ")) cur.branch = line.slice(7).replace(/^refs\/heads\//, "");
    else if (line.startsWith("locked")) cur.locked = true;
  }
  flush();
  return out;
}

/** The first `worktree` line of the porcelain listing: the main worktree. */
export const mainWorktreeOf = (porcelain: string) =>
  porcelain.split("\n").find((l) => l.startsWith("worktree "))?.slice("worktree ".length) ?? "";

/** A path is in use when a process has its cwd at or below it. */
export const cwdInside = (cwds: string[], path: string) => cwds.some((c) => c === path || c.startsWith(path + "/"));

export type Pr = { state: string; title: string; url: string };

/** The first PR of `gh pr list --json state,title,url`, or null for none / unreadable output. */
export function parsePr(json: string): Pr | null {
  try {
    const list = JSON.parse(json);
    const pr = Array.isArray(list) ? list[0] : null;
    if (!pr) return null;
    return { state: String(pr.state ?? ""), title: String(pr.title ?? "null"), url: String(pr.url ?? "null") };
  } catch {
    return null;
  }
}

/** Run `fn` over `items` with at most `limit` in flight, results in input order. */
export async function pool<T, R>(items: T[], limit: number, fn: (item: T) => Promise<R>): Promise<R[]> {
  const out = new Array<R>(items.length);
  let next = 0;
  const worker = async () => {
    while (next < items.length) {
      const i = next++;
      out[i] = await fn(items[i]!);
    }
  };
  await Promise.all(Array.from({ length: Math.min(limit, items.length) }, worker));
  return out;
}

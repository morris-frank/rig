#!/usr/bin/env bun
/**
 * git-changes: browse a local repo's commits or GitHub PRs by changed line counts.
 */
import { basename, resolve } from "node:path";
import {
  BOLD,
  C,
  EXIT,
  PickerApp,
  capture,
  chunk,
  cli,
  die,
  fit,
  pad,
  run,
  spin,
  type Action,
  type TextChunk,
} from "tui-kit";

const HELP = `git-changes: browse a local repo's commits or GitHub PRs by changed line counts

Usage: git-changes [repo] [--mode commits|prs] [--sort additions|deletions|changes] [--all] [--print]

  git-changes [repo] --mode commits --sort changes
  git-changes [repo] --mode prs --sort deletions

  --mode MODE        commits (default) or prs
  --sort METRIC      additions, deletions or changes (default)
  --all              include commits reachable from every local ref, not just HEAD
  --print            print a plain table instead of the TUI (also when piped)
  -h, --help         this help

Commits default to HEAD; merge commits are compared to their first parent; binary files
contribute no line counts. PRs include every state and are fully paginated (needs an
authenticated gh), which is slow on a big repo: the screen stays usable while they load.
No files are written.

Keys
  enter        show it in full (git show, gh pr view)    o     open on GitHub
  c / p        commits / PRs                             a d t sort by additions, deletions, total
  r            reverse the order                         /     filter by id, author or title
  esc          close · clear filter · leave filter       ?     all keys
  q / ^c       quit
`;

type Mode = "commits" | "prs";
type Metric = "additions" | "deletions" | "changes";
type Entry = { id: string; date: string; author: string; title: string; additions: number; deletions: number; state: string };
const changes = (e: Entry) => e.additions + e.deletions;
const metricOf = (e: Entry, m: Metric) => (m === "changes" ? changes(e) : e[m]);

// ── data ─────────────────────────────────────────────────────────────────────

const git = (repo: string, ...args: string[]) => capture(["git", ...args], { cwd: repo });

async function commits(repo: string, all: boolean): Promise<Entry[]> {
  const log = await git(repo, "log", "--format=%x1e%H%x00%as%x00%an%x00%s", "--numstat", "--no-renames",
    "--no-ext-diff", "--no-textconv", "--diff-merges=first-parent", "--root", all ? "--all" : "HEAD", "--");
  return log.split("\x1e").slice(1).map((record) => {
    const nl = record.indexOf("\n");
    const [id = "", date = "", author = "", title = ""] = (nl < 0 ? record : record.slice(0, nl)).split("\x00");
    const e: Entry = { id, date, author, title, additions: 0, deletions: 0, state: "" };
    for (const line of nl < 0 ? [] : record.slice(nl + 1).split("\n")) {
      const [a, d] = line.split("\t");
      if (a && d && /^\d+$/.test(a) && /^\d+$/.test(d)) {
        e.additions += +a;
        e.deletions += +d;
      }
    }
    return e;
  });
}

async function prs(repo: string): Promise<Entry[]> {
  const [owner, name] = (await capture(["gh", "repo", "view", "--json", "nameWithOwner", "--jq", ".nameWithOwner"], { cwd: repo }))
    .trim().split("/", 2);
  const query = `query($owner:String!, $name:String!, $endCursor:String) {
    repository(owner:$owner, name:$name) {
      pullRequests(first:100, after:$endCursor) {
        nodes { number title createdAt author { login } additions deletions state }
        pageInfo { hasNextPage endCursor }
      }
    }
  }`;
  const out = await capture(["gh", "api", "graphql", "--paginate", "-f", `query=${query}`, "-f", `owner=${owner}`,
    "-f", `name=${name}`, "--jq", ".data.repository.pullRequests.nodes[] | @json"], { cwd: repo });
  return out.split("\n").filter(Boolean).map((line) => {
    const r = JSON.parse(line);
    return { id: `#${r.number}`, date: r.createdAt.slice(0, 10), author: r.author?.login ?? "deleted", title: r.title,
      additions: r.additions, deletions: r.deletions, state: r.state };
  });
}

/** Biggest first; `reverse` flips to smallest first. Ties by date, then id, the same way. */
function ordered(entries: Entry[], m: Metric, reverse: boolean): Entry[] {
  const cmp = (a: Entry, b: Entry) =>
    metricOf(a, m) - metricOf(b, m) || a.date.localeCompare(b.date) || a.id.localeCompare(b.id);
  return [...entries].sort((a, b) => (reverse ? cmp(a, b) : cmp(b, a)));
}

const clean = (s: string) => s.replace(/[\x00-\x1f\x7f]/g, " ");
const n = (x: number) => x.toLocaleString("en-US");

// the plain table: byte-for-byte what the curses version printed
const HEADER = `${"ID".padEnd(12)} ${"DATE".padEnd(10)} ${"ADDITIONS".padStart(10)} ${"DELETIONS".padStart(10)} ${"CHANGES".padStart(10)}  TITLE`;
const rowText = (e: Entry) =>
  `${e.id.slice(0, 12).padEnd(12)} ${e.date} ${n(e.additions).padStart(10)} ${n(e.deletions).padStart(10)} ${n(changes(e)).padStart(10)}  ${clean(e.title)}`;

// ── screen ───────────────────────────────────────────────────────────────────

const NUM = 9;
const FIXED = 12 + 1 + 10 + 3 * (1 + NUM) + 2;

function row(e: Entry, on: boolean, w: number): TextChunk[] {
  return [
    chunk(e.id.slice(0, 12).padEnd(12), { fg: C.muted }),
    chunk(" " + e.date, { fg: C.muted }),
    chunk(" " + pad(n(e.additions), NUM, true), { fg: C.positive }),
    chunk(" " + pad(n(e.deletions), NUM, true), { fg: C.negative }),
    chunk(" " + pad(n(changes(e)), NUM, true), { attributes: BOLD }),
    chunk("  " + fit(clean(e.title), w - FIXED), { attributes: on ? BOLD : 0 }),
  ];
}

function columns(): TextChunk[] {
  const h = (s: string, w: number, right = false) => chunk((right ? s.padStart(w) : s.padEnd(w)) + " ", { fg: C.muted, attributes: BOLD });
  return [h("ID", 12), h("DATE", 10), h("ADDED", NUM, true), h("DELETED", NUM, true), h("TOTAL", NUM, true), chunk(" TITLE", { fg: C.muted, attributes: BOLD })];
}

type State = { repo: string; mode: Mode; metric: Metric; reverse: boolean; all: boolean };

function app(s: State) {
  const cache = new Map<Mode, Promise<Entry[]>>();
  const load = (mode: Mode) => {
    let p = cache.get(mode);
    if (!p) {
      p = mode === "commits" ? commits(s.repo, s.all) : prs(s.repo);
      cache.set(mode, p);
      p.catch(() => cache.delete(mode)); // a failed load is retried next time
    }
    return p;
  };
  const resort = async (a: PickerApp<Entry>) => a.setItems(ordered(await load(s.mode), s.metric, s.reverse), undefined);
  const switchTo = (mode: Mode) => (_e: Entry, a: PickerApp<Entry>) => {
    if (mode === s.mode) return;
    s.mode = mode;
    return a.reload(undefined, { clear: true, label: `loading ${mode}` });
  };
  const sortBy = (m: Metric) => (_e: Entry, a: PickerApp<Entry>) => {
    s.metric = m;
    return resort(a);
  };
  const ghArg = (e: Entry) => e.id.slice(1);

  const actions: Action<Entry>[] = [
    {
      keys: ["enter"],
      label: "show",
      run: (e, a) => a.outside(s.mode === "commits" ? ["git", "show", e.id] : ["gh", "pr", "view", ghArg(e)], undefined, s.repo),
    },
    {
      keys: ["ctrl+o", "o"],
      label: "open",
      run: (e, a) =>
        a.task("opening", capture(s.mode === "commits" ? ["gh", "browse", e.id] : ["gh", "pr", "view", ghArg(e), "--web"], { cwd: s.repo }), `opened ${e.id.slice(0, 12)}`),
    },
    { keys: ["c"], label: "commits", legend: false, needsItem: false, run: switchTo("commits") },
    { keys: ["p"], label: "PRs", legend: false, needsItem: false, run: switchTo("prs") },
    { keys: ["a"], label: "sort by additions", legend: false, needsItem: false, run: sortBy("additions") },
    { keys: ["d"], label: "sort by deletions", legend: false, needsItem: false, run: sortBy("deletions") },
    { keys: ["t"], label: "sort by total", legend: false, needsItem: false, run: sortBy("changes") },
    { keys: ["r"], label: "reverse", legend: false, needsItem: false, run: (_e, a) => ((s.reverse = !s.reverse), resort(a)) },
  ];

  return PickerApp.run<Entry>({
    name: basename(s.repo),
    load: async () => ordered(await load(s.mode), s.metric, s.reverse),
    id: (e) => e.id,
    row,
    columns,
    filterText: (e) => ({ text: `${e.id} ${e.author} ${e.title}`, primary: e.title }),
    rank: false, // filtering hides rows; the sort stays the one you chose
    status: () => {
      const scope = s.mode === "prs" ? "all states" : s.all ? "all refs" : "HEAD";
      return [chunk(`${s.mode} (${scope}) · ${s.metric} ${s.reverse ? "ascending" : "descending"}`, { fg: C.muted })];
    },
    preview: async (e, width) =>
      s.mode === "commits"
        ? capture(["git", "show", "--stat", "--color=always", `--stat-width=${width}`,
            "--format=%C(bold)%s%C(reset)%n%C(dim)%h · %an · %as%C(reset)%n", e.id], { cwd: s.repo })
        : capture(["gh", "pr", "view", ghArg(e)], { cwd: s.repo, env: { GH_FORCE_TTY: String(width), GH_PAGER: "cat" } }),
    previewSide: "bottom",
    previewSize: "40%",
    actions,
    help: "c p a d t r work in keys mode, which is where this tool starts: it is a table to read,\nnot a list to type into. / filters by id, author or title.",
    // a table to read, not a list to type into: start in keys mode
    ready: (a) => a.leaveFilter(),
  });
}

// ── main ─────────────────────────────────────────────────────────────────────

run(async () => {
  const { values: v, positionals } = cli(HELP, {
    mode: { type: "string", default: "commits" },
    sort: { type: "string", default: "changes" },
    all: { type: "boolean", default: false },
    print: { type: "boolean", default: false },
  }, { positionals: true });
  if (v.mode !== "commits" && v.mode !== "prs") die(`--mode must be commits or prs, not ${v.mode}`, EXIT.usage);
  if (!["additions", "deletions", "changes"].includes(v.sort!)) die(`--sort must be additions, deletions or changes, not ${v.sort}`, EXIT.usage);
  if (positionals.length > 1) die("one repo at most", EXIT.usage);

  let repo: string;
  try {
    repo = (await git(resolve(positionals[0] ?? "."), "rev-parse", "--show-toplevel")).trim();
  } catch (err) {
    die((err as Error).message);
  }
  const s: State = { repo, mode: v.mode as Mode, metric: v.sort as Metric, reverse: false, all: !!v.all };

  if (v.print || !process.stdin.isTTY || !process.stdout.isTTY) {
    const rows = await spin(`loading ${s.mode}…`, s.mode === "commits" ? commits(repo, s.all) : prs(repo));
    process.stdout.write([HEADER, ...ordered(rows, s.metric, false).map(rowText)].join("\n") + "\n");
    return;
  }
  await app(s);
});

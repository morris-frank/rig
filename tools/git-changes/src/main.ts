#!/usr/bin/env bun
/**
 * git-changes: browse a local repo's commits or GitHub PRs by changed line counts (OpenTUI).
 * Port of the curses version: same flags, same keys, same plain table when piped.
 */
import { parseArgs } from "node:util";
import { basename, resolve } from "node:path";
import {
  BOLD,
  BoxRenderable,
  C,
  Footer,
  ListView,
  ScrollBoxRenderable,
  TextRenderable,
  ansiToStyled,
  capture,
  chunk,
  createCliRenderer,
  fit,
  isEnter,
  outside,
  pad,
  styled,
  teardown,
  type CliRenderer,
  type KeyEvent,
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
authenticated gh). No files are written.

Keys
  ↑ ↓ pgup pgdn home end   move (j/k, g/G also work)     wheel, click   scroll, select
  c / p                    commits / PRs                  enter          show it in full (git show, gh pr view)
  a / d / t                sort by additions, deletions, total            r   reverse
  o                        open on GitHub                 q, esc         quit
`;
const LEGEND = "enter show · o open · c/p mode · a/d/t sort · r reverse · q quit";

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
  const key = (e: Entry): [number, string, string] => [metricOf(e, m), e.date, e.id];
  const cmp = (a: Entry, b: Entry) => {
    const [x, y] = [key(a), key(b)];
    return x[0] - y[0] || x[1].localeCompare(y[1]) || x[2].localeCompare(y[2]);
  };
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

function paintRow(e: Entry, on: boolean, w: number) {
  const fixed = 12 + 1 + 10 + 3 * (1 + NUM) + 2;
  return [
    chunk(e.id.slice(0, 12).padEnd(12), { fg: C.muted }),
    chunk(" " + e.date, { fg: C.muted }),
    chunk(" " + pad(n(e.additions), NUM, true), { fg: C.positive }),
    chunk(" " + pad(n(e.deletions), NUM, true), { fg: C.negative }),
    chunk(" " + pad(n(changes(e)), NUM, true), { attributes: BOLD }),
    chunk("  " + fit(clean(e.title), w - fixed), { attributes: on ? BOLD : 0 }),
  ];
}

type Args = { repo: string; mode: Mode; metric: Metric; all: boolean };

class App {
  cache = new Map<Mode, Entry[] | Promise<Entry[]>>();
  mode: Mode;
  metric: Metric;
  reverse = false;
  busy = false;
  detailSeq = 0;
  detailTimer: Timer | undefined;

  title: TextRenderable;
  list: ListView<Entry>;
  detail: TextRenderable;
  detailBox: ScrollBoxRenderable;
  footer: Footer;

  constructor(readonly r: CliRenderer, readonly a: Args, readonly quit: () => void) {
    this.mode = a.mode;
    this.metric = a.metric;
    const root = new BoxRenderable(r, { flexDirection: "column", width: "100%", height: "100%" });
    r.root.add(root);

    this.title = new TextRenderable(r, { height: 1, paddingLeft: 1 });
    root.add(this.title);
    const fixed = (s: string, w: number, right = false) => chunk((right ? s.padStart(w) : s.padEnd(w)) + " ", { fg: C.muted, attributes: BOLD });
    root.add(new TextRenderable(r, {
      height: 1,
      paddingLeft: 3,
      content: styled(fixed("ID", 12), fixed("DATE", 10), fixed("ADDED", NUM, true), fixed("DELETED", NUM, true),
        fixed("TOTAL", NUM, true), chunk(" TITLE", { fg: C.muted, attributes: BOLD })),
    }));

    this.list = new ListView(r, paintRow);
    this.list.onChange = () => this.scheduleDetail();
    root.add(this.list.box);

    this.detailBox = new ScrollBoxRenderable(r, { height: "40%", border: ["top"], borderColor: C.muted, paddingLeft: 1 });
    this.detail = new TextRenderable(r, { content: "", wrapMode: "none", width: "100%" });
    this.detailBox.add(this.detail);
    root.add(this.detailBox);

    this.footer = new Footer(r, LEGEND);
    root.add(this.footer.text);
    r.keyInput.on("keypress", (k: KeyEvent) => this.key(k));
  }

  paintTitle(note = "") {
    const scope = (this.wanted ?? this.mode) === "prs" ? "all states" : this.a.all ? "all refs" : "HEAD";
    const order = `${this.metric} ${this.reverse ? "ascending" : "descending"}`;
    this.title.content = styled(
      chunk(basename(this.a.repo), { fg: C.accent, attributes: BOLD }),
      chunk(`  ${this.wanted ?? this.mode} (${scope})  ·  ${order}`, { fg: C.muted }),
      chunk(note ? `  ·  ${note}` : `  ·  ${this.list.items.length ? this.list.cursor + 1 : 0}/${this.list.items.length}`, { fg: C.muted }),
    );
  }

  load(mode: Mode): Promise<Entry[]> {
    let got = this.cache.get(mode);
    if (!got) {
      got = mode === "commits" ? commits(this.a.repo, this.a.all) : prs(this.a.repo);
      this.cache.set(mode, got);
      got.then((rows) => this.cache.set(mode, rows), () => this.cache.delete(mode));
    }
    return Promise.resolve(got);
  }

  wanted: Mode | undefined;

  /** Switch to `mode`, loading it behind the screen; a later switch wins over a slower earlier one. */
  async show(mode: Mode): Promise<void> {
    this.wanted = mode;
    if (!Array.isArray(this.cache.get(mode))) {
      this.list.empty = `loading ${mode}…`;
      this.list.set([]);
      this.paintTitle(`loading ${mode}…`);
    }
    try {
      const rows = await this.load(mode);
      if (this.wanted !== mode) return;
      this.mode = mode;
      this.list.empty = "○ nothing";
      this.list.set(ordered(rows, this.metric, this.reverse));
    } catch (err) {
      if (this.wanted !== mode) return;
      this.footer.flash(`${mode} failed · ${(err as Error).message.split("\n")[0]}`, "error", 8000);
      if (this.mode !== mode) return this.show(this.mode);
      this.list.empty = `○ ${mode} failed`;
      this.list.set([]);
    }
    this.paintTitle();
  }

  resort() {
    const rows = this.cache.get(this.mode);
    if (Array.isArray(rows) && this.wanted === this.mode) this.list.set(ordered(rows, this.metric, this.reverse));
    this.paintTitle();
  }

  scheduleDetail() {
    this.paintTitle();
    clearTimeout(this.detailTimer);
    this.detailTimer = setTimeout(() => this.loadDetail(), 80);
  }

  async loadDetail() {
    const e = this.list.current;
    const seq = ++this.detailSeq;
    if (!e) return void (this.detail.content = "");
    const cols = String(Math.max(40, this.detailBox.width - 2));
    try {
      const out = this.mode === "commits"
        ? await capture(["git", "show", "--stat", "--color=always", `--stat-width=${cols}`,
            "--format=%C(bold)%s%C(reset)%n%C(dim)%h · %an · %as%C(reset)%n", e.id], { cwd: this.a.repo })
        : await capture(["gh", "pr", "view", e.id.slice(1)], { cwd: this.a.repo, env: { GH_FORCE_TTY: cols, GH_PAGER: "cat" } });
      if (seq !== this.detailSeq) return;
      this.detail.content = ansiToStyled(out);
      this.detailBox.scrollTop = 0;
    } catch (err) {
      if (seq === this.detailSeq) this.detail.content = styled(chunk((err as Error).message, { fg: C.warning }));
    }
  }

  async around(task: () => Promise<unknown>) {
    this.busy = true;
    try {
      await task();
    } finally {
      this.busy = false;
    }
  }

  key(k: KeyEvent) {
    if (this.busy) return;
    const e = this.list.current;
    if (this.list.key(k, true)) {
      // moved
    } else if (k.name === "q" || k.name === "escape") this.quit();
    else if (k.name === "c" || k.name === "p") void this.show(k.name === "c" ? "commits" : "prs");
    else if (k.name === "a" || k.name === "d" || k.name === "t") {
      this.metric = ({ a: "additions", d: "deletions", t: "changes" } as const)[k.name];
      this.resort();
    } else if (k.name === "r") {
      this.reverse = !this.reverse;
      this.resort();
    } else if (isEnter(k) && e) {
      const argv = this.mode === "commits" ? ["git", "show", e.id] : ["gh", "pr", "view", e.id.slice(1)];
      void this.around(() => outside(this.r, argv, undefined, this.a.repo));
    } else if (k.name === "o" && e) {
      const argv = this.mode === "commits" ? ["gh", "browse", e.id] : ["gh", "pr", "view", e.id.slice(1), "--web"];
      capture(argv, { cwd: this.a.repo }).then(
        () => this.footer.flash(`opened ${e.id.slice(0, 12)}`),
        (err) => this.footer.flash(`open failed · ${(err as Error).message.split("\n")[0]}`, "error"),
      );
    } else return;
    k.preventDefault();
  }
}

// ── main ─────────────────────────────────────────────────────────────────────

function die(msg: string, code = 1, usage = false): never {
  process.stderr.write(`ERR ${msg}\n${usage ? "\n" + HELP : ""}`);
  process.exit(code);
}

async function main() {
  let p;
  try {
    p = parseArgs({
      allowPositionals: true,
      options: {
        mode: { type: "string", default: "commits" },
        sort: { type: "string", default: "changes" },
        all: { type: "boolean", default: false },
        print: { type: "boolean", default: false },
        help: { type: "boolean", short: "h" },
      },
    });
  } catch (err) {
    die((err as Error).message, 2, true);
  }
  const v = p.values;
  if (v.help) return void process.stdout.write(HELP);
  if (v.mode !== "commits" && v.mode !== "prs") die(`--mode must be commits or prs, not ${v.mode}`, 2);
  if (!["additions", "deletions", "changes"].includes(v.sort!)) die(`--sort must be additions, deletions or changes, not ${v.sort}`, 2);
  if (p.positionals.length > 1) die("one repo at most", 2, true);

  let repo: string;
  try {
    repo = (await git(resolve(p.positionals[0] ?? "."), "rev-parse", "--show-toplevel")).trim();
  } catch (err) {
    die((err as Error).message);
  }
  const a: Args = { repo, mode: v.mode as Mode, metric: v.sort as Metric, all: !!v.all };

  if (v.print || !process.stdin.isTTY || !process.stdout.isTTY) {
    process.stderr.write(`Loading ${a.mode}…\n`);
    try {
      const rows = a.mode === "commits" ? await commits(repo, a.all) : await prs(repo);
      process.stdout.write([HEADER, ...ordered(rows, a.metric, false).map(rowText)].join("\n") + "\n");
    } catch (err) {
      die((err as Error).message);
    }
    return;
  }

  // first frame now; the log loads behind it
  const r = await createCliRenderer({ exitOnCtrlC: false, useMouse: true, screenMode: "alternate-screen" });
  let quit!: () => void;
  const done = new Promise<void>((res) => (quit = res));
  r.keyInput.on("keypress", (k: KeyEvent) => {
    if (k.ctrl && k.name === "c") quit();
  });
  const app = new App(r, a, quit);
  void app.show(a.mode);
  await done;
  await teardown(r);
  // a PR fetch or preview may still be in flight; its late result must not touch a torn-down screen
  process.exit(0);
}

main().catch((err) => die(err instanceof Error ? err.message : String(err)));

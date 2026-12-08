#!/usr/bin/env python3
"""Browse a local repo's commits or GitHub PRs by changed line counts.

    git-changes [repo] --mode commits --sort changes
    git-changes [repo] --mode prs --sort deletions

Commits default to HEAD; --all includes every local ref. Merge commits are
compared to their first parent; binary files contribute no line counts.
PRs include every state and are fully paginated (requires authenticated gh).
Keys: c/p mode, a/d/t sort, r reverse, j/k or arrows move, q quit.
Piped output, or --print, produces a plain table instead. No files are written.
"""
import argparse
import curses
import json
import subprocess
import sys
from dataclasses import dataclass
from pathlib import Path

@dataclass
class Entry:
    id: str
    date: str
    author: str
    title: str
    additions: int = 0
    deletions: int = 0
    state: str = ""

    @property
    def changes(self):
        return self.additions + self.deletions


def run(repo, *args):
    result = subprocess.run(args, cwd=repo, capture_output=True, text=True)
    if result.returncode:
        raise RuntimeError(result.stderr.strip() or f"{args[0]} failed")
    return result.stdout


def commits(repo, all_refs):
    log = run(repo, "git", "log", "--format=%x1e%H%x00%as%x00%an%x00%s",
              "--numstat", "--no-renames", "--no-ext-diff", "--no-textconv",
              "--diff-merges=first-parent", "--root", "--all" if all_refs else "HEAD", "--")
    entries = []
    for record in log.split("\x1e")[1:]:
        header, _, stats = record.partition("\n")
        entry = Entry(*header.split("\x00", 3))
        for line in stats.splitlines():
            fields = line.split("\t", 2)
            if len(fields) == 3 and fields[0].isdigit() and fields[1].isdigit():
                entry.additions += int(fields[0])
                entry.deletions += int(fields[1])
        entries.append(entry)
    return entries


def prs(repo):
    owner, name = run(repo, "gh", "repo", "view", "--json", "nameWithOwner",
                      "--jq", ".nameWithOwner").strip().split("/", 1)
    query = """query($owner:String!, $name:String!, $endCursor:String) {
      repository(owner:$owner, name:$name) {
        pullRequests(first:100, after:$endCursor) {
          nodes { number title createdAt author { login } additions deletions state }
          pageInfo { hasNextPage endCursor }
        }
      }
    }"""
    data = run(repo, "gh", "api", "graphql", "--paginate", "-f", f"query={query}",
               "-f", f"owner={owner}", "-f", f"name={name}", "--jq",
               ".data.repository.pullRequests.nodes[] | @json")
    entries = []
    for line in data.splitlines():
        row = json.loads(line)
        entries.append(Entry(f"#{row['number']}", row["createdAt"][:10],
                             (row["author"] or {}).get("login", "deleted"), row["title"],
                             row["additions"], row["deletions"], row["state"]))
    return entries


def ordered(entries, metric, reverse):
    return sorted(entries, key=lambda row: (getattr(row, metric), row.date, row.id),
                  reverse=not reverse)


def clean(text):
    return "".join(c if c.isprintable() else " " for c in text)


def row_text(row):
    return (f"{row.id[:12]:<12} {row.date} {row.additions:>10,} "
            f"{row.deletions:>10,} {row.changes:>10,}  {clean(row.title)}")


HEADER = f"{'ID':<12} {'DATE':<10} {'ADDITIONS':>10} {'DELETIONS':>10} {'CHANGES':>10}  TITLE"


def browse(screen, args, cache):
    curses.curs_set(0)
    screen.timeout(200)  # repaint on terminal resize, even without a keypress
    accent = 0
    if curses.has_colors():
        curses.start_color()
        background = curses.COLOR_BLACK
        try:
            curses.use_default_colors()
            background = -1
        except curses.error:
            pass
        color = curses.COLOR_GREEN
        if curses.can_change_color() and curses.COLORS > 16:
            color = 16
            seed = "8EDE3D"
            curses.init_color(color, *(int(seed[i:i + 2], 16) * 1000 // 255 for i in (0, 2, 4)))
        curses.init_pair(1, color, background)
        accent = curses.color_pair(1)

    mode, metric, reverse = args.mode, args.sort, False
    selected, top, message = 0, 0, ""
    rows = ordered(cache[mode], metric, reverse)
    while True:
        height, width = screen.getmaxyx()
        page = max(1, height - 6)
        selected = min(selected, max(0, len(rows) - 1))
        top = max(0, min(top, selected, max(0, len(rows) - page)))
        if selected >= top + page:
            top = selected - page + 1
        screen.erase()

        def put(y, text, style=0):
            if 0 <= y < height and width > 1:
                try:
                    screen.addnstr(y, 0, clean(text), width - 1, style)
                except curses.error:
                    pass  # a wide glyph can reach the terminal's last column

        scope = "all refs" if args.all else "HEAD"
        if mode == "prs":
            scope = "all states"
        put(0, f"{args.repo.name} | {mode} ({scope}) | {metric} {'ascending' if reverse else 'descending'}",
            accent | curses.A_BOLD)
        put(1, HEADER, curses.A_BOLD)
        for y, row in enumerate(rows[top:top + page], 2):
            put(y, row_text(row), curses.A_REVERSE if top + y - 2 == selected else 0)
        put(height - 4, f"{selected + 1 if rows else 0}/{len(rows)} | "
            + (f"{rows[selected].author} {rows[selected].state}" if rows else "No entries"))
        put(height - 3, rows[selected].title if rows else "")
        put(height - 2, message, accent)
        put(height - 1, "c commits | p PRs | a additions | d deletions | t total | r reverse | j/k move | q quit")
        screen.refresh()
        key = screen.getch()
        if key in (ord("q"), 27):
            return
        if key in (ord("j"), curses.KEY_DOWN):
            selected += 1
        elif key in (ord("k"), curses.KEY_UP):
            selected = max(0, selected - 1)
        elif key == curses.KEY_NPAGE:
            selected += page
        elif key == curses.KEY_PPAGE:
            selected = max(0, selected - page)
        elif key in (ord("g"), curses.KEY_HOME):
            selected = 0
        elif key in (ord("G"), curses.KEY_END):
            selected = max(0, len(rows) - 1)
        elif key in map(ord, "adtrcp"):
            if key in (ord("c"), ord("p")):
                next_mode = "commits" if key == ord("c") else "prs"
                if next_mode not in cache:
                    put(height - 2, f"Loading {next_mode}…", accent)
                    screen.refresh()
                    try:
                        cache[next_mode] = commits(args.repo, args.all) if next_mode == "commits" else prs(args.repo)
                    except (OSError, RuntimeError) as error:
                        message = str(error)
                        continue
                mode = next_mode
            elif key == ord("r"):
                reverse = not reverse
            else:
                metric = {ord("a"): "additions", ord("d"): "deletions", ord("t"): "changes"}[key]
            rows = ordered(cache[mode], metric, reverse)
            selected, top, message = 0, 0, ""


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("repo", nargs="?", type=Path, default=Path.cwd())
    parser.add_argument("--mode", choices=("commits", "prs"), default="commits")
    parser.add_argument("--sort", choices=("additions", "deletions", "changes"), default="changes")
    parser.add_argument("--all", action="store_true", help="include commits reachable from all local refs")
    parser.add_argument("--print", action="store_true", dest="plain", help="print a table without the TUI")
    args = parser.parse_args()
    args.repo = args.repo.resolve()
    try:
        args.repo = Path(run(args.repo, "git", "rev-parse", "--show-toplevel").strip())
        print(f"Loading {args.mode}…", file=sys.stderr)
        entries = commits(args.repo, args.all) if args.mode == "commits" else prs(args.repo)
        if args.plain or not (sys.stdin.isatty() and sys.stdout.isatty()):
            print(HEADER)
            for row in ordered(entries, args.sort, False):
                print(row_text(row))
        else:
            curses.wrapper(browse, args, {args.mode: entries})
    except (OSError, RuntimeError, curses.error) as error:
        parser.exit(1, f"{error}\n")
    except KeyboardInterrupt:
        pass


if __name__ == "__main__":
    main()

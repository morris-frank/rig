#!/usr/bin/env python3
"""git-go-retime — detect and realign a botched last-night commit chain.

The `git-go-commit` timestamp smoother places each off-hours commit on a plausible
daytime anchor. It guards each commit on its own, but a burst of commits can still
leave the unpushed chain out of order, so `git-go-commit` runs this tool as a
safety net after every off-hours commit (and you can run it by hand any time).

It looks at the last night's *unpushed* commits, detects disorder (night-window,
non-monotonic, or future timestamps), and re-lays the whole chain backward from
now across daytime windows with realistic 15-70 min gaps, using the same sampling
rules as the smoother in git-go-commit.sh.

Rewriting is surgical: commits are replayed with `git commit-tree` (trees and
messages untouched, only dates change) and the branch ref is moved. The old tip
stays in the reflog, so an undo is always `git reset --hard <old-HEAD>`.
"""

from __future__ import annotations

import os
import random
import subprocess
from datetime import datetime, timedelta
from pathlib import Path
from zoneinfo import ZoneInfo

import ui
from ui import C, confirm, die, faint, ok, say, spin, warn

# ── sampling rules (mirror the smoother in git-go-commit.sh) ─────────────────
# Night window is [NIGHT_START:00, NIGHT_END:00); commits are spaced MIN..MAX
# minutes apart and never left inside the night window or in the future.
NIGHT_START = 22
NIGHT_END = 7
MIN_GAP_S = 15 * 60
MAX_GAP_S = 70 * 60
# How far back "last night" reaches. Commits older than this are treated as the
# fixed base the chain is realigned against, never rewritten.
LOOKBACK_H = 30
NUL = "\x00"


def git(repo: Path, *args: str, check: bool = True, stdin: str | None = None) -> str:
    proc = subprocess.run(
        ["git", *args],
        cwd=repo,
        capture_output=True,
        text=True,
        input=stdin,
    )
    if check and proc.returncode != 0:
        die(f"git {' '.join(args)} failed:\n{proc.stderr.strip()}")
    return proc.stdout


def local_dt(epoch: int, tz: ZoneInfo) -> datetime:
    return datetime.fromtimestamp(epoch, tz)


def in_night(epoch: int, tz: ZoneInfo) -> bool:
    h = local_dt(epoch, tz).hour
    return h >= NIGHT_START or h < NIGHT_END


def git_date(epoch: int, tz: ZoneInfo) -> str:
    # Unambiguous "unix-epoch +offset" form git accepts for *_DATE env vars.
    return f"{epoch} {local_dt(epoch, tz).strftime('%z')}"


class Commit:
    __slots__ = ("sha", "tree", "author_epoch", "an", "ae", "cn", "ce", "subject", "new_epoch")

    def __init__(self, sha, tree, author_epoch, an, ae, cn, ce, subject):
        self.sha = sha
        self.tree = tree
        self.author_epoch = int(author_epoch)
        self.an, self.ae, self.cn, self.ce = an, ae, cn, ce
        self.subject = subject
        self.new_epoch: int | None = None


def upstream_ref(repo: Path) -> str | None:
    """The ref the current branch is pushed to, so we only ever rewrite unpushed commits."""
    out = git(repo, "rev-parse", "--abbrev-ref", "--symbolic-full-name", "@{u}", check=False).strip()
    if out and "fatal" not in out:
        return out
    for candidate in ("origin/main", "origin/master"):
        if git(repo, "rev-parse", "--verify", "--quiet", candidate, check=False).strip():
            return candidate
    return None


def collect_batch(repo: Path, tz: ZoneInfo, now_epoch: int) -> tuple[list[Commit], str | None]:
    """Return (batch oldest->newest, base_sha). Batch = most recent contiguous run of
    unpushed commits within the lookback window; base = the commit just before it."""
    upstream = upstream_ref(repo)
    rng = f"{upstream}..HEAD" if upstream else "HEAD"
    fmt = "%x00".join(["%H", "%T", "%at", "%an", "%ae", "%cn", "%ce", "%P", "%s"])
    raw = git(repo, "log", "--first-parent", f"--format={fmt}", rng)

    cutoff = now_epoch - LOOKBACK_H * 3600
    batch: list[Commit] = []
    oldest_sha: str | None = None
    for line in raw.splitlines():  # newest -> oldest
        if not line:
            continue
        sha, tree, at, an, ae, cn, ce, parents, subject = line.split(NUL)
        if len(parents.split()) > 1:
            die(f"merge commit {sha[:9]} in range; realigning merges is not supported")
        if int(at) < cutoff:
            break  # older than last night -> this is the base, stop
        batch.append(Commit(sha, tree, at, an, ae, cn, ce, subject))
        oldest_sha = sha

    batch.reverse()  # oldest -> newest
    base_sha = None
    if oldest_sha:
        base_sha = git(repo, "rev-parse", "--verify", "--quiet", f"{oldest_sha}^", check=False).strip() or None
    return batch, base_sha


def base_epoch_of(repo: Path, base_sha: str | None) -> int | None:
    if not base_sha:
        return None
    return int(git(repo, "log", "-1", "--format=%at", base_sha).strip())


def diagnose(batch: list[Commit], base_epoch: int | None, tz: ZoneInfo, now_epoch: int) -> list[str]:
    """Return human-readable reasons the chain needs realigning; empty if it's fine."""
    reasons: list[str] = []
    prev = base_epoch
    for c in batch:
        if in_night(c.author_epoch, tz):
            reasons.append(f"{c.sha[:9]} lands in the night window ({local_dt(c.author_epoch, tz):%H:%M})")
        if prev is not None and c.author_epoch <= prev:
            reasons.append(f"{c.sha[:9]} is not after its parent (out of order)")
        if c.author_epoch > now_epoch:
            reasons.append(f"{c.sha[:9]} is in the future")
        prev = c.author_epoch
    return reasons


def _day_bounds(dt: datetime) -> tuple[datetime, datetime]:
    start = dt.replace(hour=NIGHT_END, minute=0, second=0, microsecond=0)
    end = dt.replace(hour=NIGHT_START, minute=0, second=0, microsecond=0)
    return start, end


def skip_night_back(epoch: int, tz: ZoneInfo) -> int:
    """Walking backward in time, if epoch is in the night window, continuously shift it
    to the end of the preceding daytime block (07:00 <-> 22:00) without losing the gap."""
    night_len = timedelta(hours=NIGHT_END + 24 - NIGHT_START)  # 09:00 across the night
    dt = local_dt(epoch, tz)
    for _ in range(3):  # at most one wrap in practice; bounded for safety
        h = dt.hour
        if NIGHT_END <= h < NIGHT_START:
            break
        if h < NIGHT_END:  # early morning -> land the same offset in the previous evening
            dt = dt - night_len
        else:  # 22:00-23:59 -> just before the night started that day
            dt = dt.replace(hour=NIGHT_START - 1)
    return int(dt.timestamp())


def daytime_seconds(a_epoch: int, b_epoch: int, tz: ZoneInfo) -> int:
    """Count seconds inside the daytime window [07:00, 22:00) that fall in (a, b]."""
    if b_epoch <= a_epoch:
        return 0
    a, b = local_dt(a_epoch, tz), local_dt(b_epoch, tz)
    total = 0
    day = a.replace(hour=0, minute=0, second=0, microsecond=0)
    while day <= b:
        s, e = _day_bounds(day)
        lo, hi = max(s, a), min(e, b)
        if hi > lo:
            total += int((hi - lo).total_seconds())
        day += timedelta(days=1)
    return total


def daytime_sub(epoch: int, secs: int, tz: ZoneInfo) -> int:
    """Go backward `secs` daytime-seconds from a daytime epoch, skipping night windows."""
    dt = local_dt(skip_night_back(epoch, tz), tz)
    remaining = secs
    for _ in range(3660):  # safety bound (~10 years of day-hops)
        start, _end = _day_bounds(dt)
        avail = (dt - start).total_seconds()
        if remaining <= avail:
            return int((dt - timedelta(seconds=remaining)).timestamp())
        remaining -= avail
        dt = (start - timedelta(days=1)).replace(hour=NIGHT_START)  # end of previous daytime block
    return int(dt.timestamp())


def realign(batch: list[Commit], base_epoch: int | None, tz: ZoneInfo, now_epoch: int) -> None:
    """Assign new_epoch to each commit: strictly increasing, daytime, <= now, > base.

    Commits are laid backward from ~now across daytime windows with 15-70 min gaps. If
    the daytime room above the fixed base is too small, the gaps shrink to fit; only when
    there is essentially no daytime room at all do we spread across the night as a last resort.
    """
    n = len(batch)
    end = skip_night_back(now_epoch - random.randint(120, 900), tz)  # newest, a few min ago
    gaps = [random.randint(MIN_GAP_S, MAX_GAP_S) for _ in range(n - 1)]

    if base_epoch is not None:
        cap = daytime_seconds(base_epoch, end, tz)
        room = cap - max(MIN_GAP_S, cap // 50)  # leave a little headroom above the base
        if room < n:
            warn("no daytime room above base; spreading across the night")
            span = max(now_epoch - base_epoch, n + 1)
            step = span / (n + 1)
            for i, c in enumerate(batch):
                c.new_epoch = int(base_epoch + step * (i + 1))
            return
        if sum(gaps) > room:
            warn("batch dense for the daytime window above base; tightening gaps")
            factor = room / sum(gaps)
            gaps = [max(60, int(g * factor)) for g in gaps]
            if sum(gaps) > room:  # 60s floor still overflows: distribute evenly
                gaps = [max(1, room // (n - 1))] * (n - 1)

    cum, offsets = 0, [0]
    for g in gaps:
        cum += g
        offsets.append(cum)
    times = [daytime_sub(end, off, tz) for off in reversed(offsets)]  # oldest -> newest
    for i in range(1, n):  # repair any collision introduced by flooring
        if times[i] <= times[i - 1]:
            times[i] = times[i - 1] + 1
    for c, t in zip(batch, times):
        c.new_epoch = t


def preview(batch: list[Commit], tz: ZoneInfo) -> None:
    say(f"{C.b}Plan{C.x}  realign {len(batch)} commit(s)")
    for c in batch:
        old = local_dt(c.author_epoch, tz)
        new = local_dt(c.new_epoch, tz)
        say(f"  {faint(c.sha[:9])}  {old:%a %H:%M}  →  {C.g}{new:%a %H:%M}{C.x}  {c.subject[:48]}")


def apply(repo: Path, batch: list[Commit], base_sha: str | None, tz: ZoneInfo) -> None:
    branch = git(repo, "rev-parse", "--abbrev-ref", "HEAD").strip()
    if branch == "HEAD":
        die("detached HEAD; check out a branch first")
    old_head = git(repo, "rev-parse", "HEAD").strip()

    parent = base_sha
    for c in batch:
        env = os.environ.copy()
        date = git_date(c.new_epoch, tz)
        env.update(
            GIT_AUTHOR_NAME=c.an,
            GIT_AUTHOR_EMAIL=c.ae,
            GIT_AUTHOR_DATE=date,
            GIT_COMMITTER_NAME=c.cn,
            GIT_COMMITTER_EMAIL=c.ce,
            GIT_COMMITTER_DATE=date,
        )
        msg = git(repo, "log", "-1", "--format=%B", c.sha)
        args = ["commit-tree", c.tree]
        if parent:
            args += ["-p", parent]
        proc = subprocess.run(
            ["git", *args], cwd=repo, capture_output=True, text=True, input=msg, env=env
        )
        if proc.returncode != 0:
            die(f"git commit-tree failed:\n{proc.stderr.strip()}")
        parent = proc.stdout.strip()

    git(repo, "update-ref", "-m", "git-go-retime: realign timestamps",
        f"refs/heads/{branch}", parent, old_head)
    ok(f"realigned {len(batch)} commit(s) on {branch}")
    say(faint(f"  undo: git reset --hard {old_head[:9]}"))


def main() -> int:
    p = ui.parser(
        prog="git-go-retime",
        banner_command="git-go-retime",
        banner_subtitle="Detect and realign a botched last-night commit chain",
        description=__doc__.strip(),
    )
    p.add_argument("repo", type=Path, nargs="?", default=Path.cwd(), help="path to git repository (default: cwd)")
    p.add_argument("-n", "--dry-run", action="store_true", help="show the plan without rewriting")
    p.add_argument("-y", "--yes", action="store_true", help="skip confirmation")
    p.add_argument("-q", "--quiet", action="store_true", help="suppress banner and no-op output; used for auto-invocation")
    args = p.parse_args()
    if not args.quiet and ui.should_show_banner():
        ui.print_banner("git-go-retime", "Detect and realign a botched last-night commit chain")

    repo = args.repo.resolve()
    if not (repo / ".git").exists():
        die(f"not a git repo: {repo}")
    # commit-tree never touches the working tree, so uncommitted tracked changes are safe
    # to leave in place; only refuse if git itself is mid-operation. Untracked files are fine.
    if git(repo, "status", "--porcelain", "--untracked-files=no", check=False).strip() and not args.yes:
        die("tracked changes present; commit or stash first (or pass -y)")

    tz = ZoneInfo(os.environ.get("LOCAL_TZ", "Europe/Amsterdam"))
    now_epoch = int(datetime.now(tz).timestamp())

    batch, base_sha = collect_batch(repo, tz, now_epoch)
    if not batch:
        if not args.quiet:
            ok("no unpushed commits from the last night; nothing to fix")
        return 0

    base_epoch = base_epoch_of(repo, base_sha)
    reasons = diagnose(batch, base_epoch, tz, now_epoch)
    if not reasons:
        if not args.quiet:
            ok(f"{len(batch)} recent commit(s) already well-ordered; nothing to fix")
        return 0

    if not args.quiet:
        say(f"{C.y}Detected{C.x}  {len(reasons)} issue(s) in the last night's commits:")
        for r in reasons:
            say(f"  {faint('•')} {r}")

    realign(batch, base_epoch, tz, now_epoch)
    if not args.quiet:
        preview(batch, tz)

    if args.dry_run:
        say(faint("dry run; nothing rewritten"))
        return 0
    if not args.yes and not confirm("Rewrite these timestamps?"):
        say("cancelled")
        return 0

    if args.quiet:
        apply(repo, batch, base_sha, tz)
    else:
        with spin("rewriting"):
            apply(repo, batch, base_sha, tz)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())

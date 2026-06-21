#!/usr/bin/env python3
"""git fix-all-nighter — retime last-24h commits out of local night window."""

from __future__ import annotations

import os
import subprocess
import sys
import tempfile
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import _cli_ui as ui  # noqa: E402
from _cli_ui import C, confirm, die, ok, say, spin  # noqa: E402

FILTER_REPO_CALLBACK = r"""
from datetime import datetime, timedelta
from zoneinfo import ZoneInfo
import os

LOCAL_TZ = ZoneInfo(os.environ.get("LOCAL_TZ", "Europe/Amsterdam"))
NOW = datetime.now(LOCAL_TZ)
WINDOW = timedelta(hours=24)

NIGHT_START = 22
NIGHT_END = 7

def parse_git_internal(raw: bytes):
    ts_s, off_s = raw.split()
    return int(ts_s), off_s

def fmt_git_internal(ts: int, dt_local: datetime) -> bytes:
    off = dt_local.strftime("%z")
    return f"{ts} {off}".encode()

def rewrite_one(raw: bytes) -> bytes:
    ts, _old_off = parse_git_internal(raw)
    dt_local = datetime.fromtimestamp(ts, LOCAL_TZ)

    age = NOW - dt_local
    if age < timedelta(0) or age > WINDOW:
        return raw

    h = dt_local.hour
    in_night = (h >= NIGHT_START) or (h < NIGHT_END)
    if not in_night:
        return raw

    if h < NIGHT_END:
        new_hour = h + NIGHT_END
    else:
        new_hour = h - (24 - NIGHT_START)

    new_dt = dt_local.replace(hour=new_hour)
    new_ts = int(new_dt.timestamp())
    return fmt_git_internal(new_ts, new_dt)

commit.author_date = rewrite_one(commit.author_date)
commit.committer_date = rewrite_one(commit.committer_date)
""".strip()


def confirm_yes(yes: bool) -> None:
    if yes:
        return
    if not confirm("Proceed?"):
        say("cancelled")
        raise SystemExit(0)


def main() -> int:
    p = ui.parser(
        prog="git-fix-all-nighter",
        banner_command="git-fix-all-nighter",
        banner_subtitle="Retimestamp recent night-window commits",
        description=__doc__.strip(),
    )
    p.add_argument("repo", type=Path, help="path to git repository")
    p.add_argument("-v", "--verbose", action="store_true", help="show git-filter-repo output")
    p.add_argument("-y", "--yes", action="store_true", help="skip confirmation")
    args = p.parse_args()
    if ui.should_show_banner():
        ui.print_banner("git-fix-all-nighter", "Retimestamp recent night-window commits")

    repo = args.repo.resolve()
    if not (repo / ".git").exists():
        die(f"not a git repo: {repo}")

    tz = os.environ.get("LOCAL_TZ", "Europe/Amsterdam")
    say(f"{C.b}Plan{C.x}  rewrite last 24h night commits in {repo}")
    say(f"  tz={tz}  night=[22:00,07:00)")
    confirm_yes(args.yes)

    status = subprocess.run(
        ["git", "status", "--porcelain"],
        cwd=repo,
        capture_output=True,
        text=True,
        check=True,
    )
    if status.stdout.strip():
        die("working tree not clean; commit or stash first")

    try:
        subprocess.run(
            ["git-filter-repo", "--help"],
            cwd=repo,
            check=True,
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
        )
    except (subprocess.CalledProcessError, FileNotFoundError):
        die("git-filter-repo not in PATH")

    env = os.environ.copy()
    env.setdefault("LOCAL_TZ", tz)
    cmd = [
        "git-filter-repo",
        "--force",
        "--commit-callback",
        FILTER_REPO_CALLBACK,
    ]

    with spin("git-filter-repo"):
        if args.verbose:
            subprocess.run(cmd, cwd=repo, env=env, check=True)
        else:
            proc = subprocess.run(cmd, cwd=repo, env=env, capture_output=True, text=True)
            if proc.returncode != 0:
                if proc.stdout:
                    say(proc.stdout.rstrip())
                if proc.stderr:
                    say(proc.stderr.rstrip())
                die("git-filter-repo failed")

    ok("done")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())

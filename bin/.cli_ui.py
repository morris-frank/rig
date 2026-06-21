#!/usr/bin/env python3
"""Shared gum-backed UI helpers for personal Python CLIs."""

from __future__ import annotations

import os
import shutil
import subprocess
import sys
import tempfile
import time
from contextlib import contextmanager
from pathlib import Path


class C:
    if sys.stderr.isatty():
        b = "\033[1m"
        d = "\033[2m"
        g = "\033[32m"
        y = "\033[33m"
        r = "\033[31m"
        x = "\033[0m"
    else:
        b = d = g = y = r = x = ""


GUM_BIN = os.environ.get("GUM_BIN") or shutil.which("gum")


def _can_gum() -> bool:
    return bool(GUM_BIN) and sys.stderr.isatty()


def _gum_env() -> dict[str, str]:
    env = os.environ.copy()
    env.update(
        {
            "GUM_CONFIRM_PROMPT_FOREGROUND": "214",
            "GUM_CONFIRM_SELECTED_FOREGROUND": "16",
            "GUM_CONFIRM_SELECTED_BACKGROUND": "214",
            "GUM_CONFIRM_UNSELECTED_FOREGROUND": "252",
            "GUM_CONFIRM_UNSELECTED_BACKGROUND": "236",
            "GUM_CONFIRM_SHOW_HELP": "false",
            "GUM_SPIN_SPINNER": "minidot",
            "GUM_SPIN_SPINNER_FOREGROUND": "214",
            "GUM_SPIN_TITLE_FOREGROUND": "252",
        }
    )
    return env


def _style(kind: str, text: str) -> str:
    if _can_gum():
        args = [GUM_BIN, "style"]
        if kind == "strong":
            args += ["--bold", "--foreground", "252"]
        elif kind == "success":
            args += ["--bold", "--foreground", "42"]
        elif kind == "warning":
            args += ["--bold", "--foreground", "214"]
        elif kind == "danger":
            args += ["--bold", "--foreground", "196"]
        elif kind == "faint":
            args += ["--faint", "--foreground", "245"]
        else:
            args += ["--foreground", "252"]
        proc = subprocess.run(args + [text], capture_output=True, text=True, env=_gum_env(), check=True)
        return proc.stdout.rstrip("\n")

    if kind == "strong":
        return f"{C.b}{text}{C.x}"
    if kind == "success":
        return f"{C.g}{text}{C.x}"
    if kind == "warning":
        return f"{C.y}{text}{C.x}"
    if kind == "danger":
        return f"{C.r}{text}{C.x}"
    if kind == "faint":
        return f"{C.d}{text}{C.x}"
    return text


def say(message: str) -> None:
    print(message, file=sys.stderr)


def ok(message: str) -> None:
    say(_style("success", f"✓ {message}"))


def warn(message: str) -> None:
    say(_style("warning", f"! {message}"))


def die(message: str, code: int = 1) -> None:
    say(_style("danger", f"✗ {message}"))
    raise SystemExit(code)


def confirm(prompt: str = "Proceed?") -> bool:
    if not sys.stdin.isatty():
        return True
    if _can_gum():
        proc = subprocess.run(
            [GUM_BIN, "confirm", "--affirmative", "Yes", "--negative", "No", prompt],
            env=_gum_env(),
        )
        return proc.returncode == 0
    try:
        sys.stderr.write(f"{C.y}?{C.x} {prompt} [Y/n] ")
        sys.stderr.flush()
        with open("/dev/tty", "r", encoding="utf-8") as tty:
            ans = tty.readline().strip()
        return not ans.lower().startswith("n")
    except Exception:
        return False


@contextmanager
def spin(title: str):
    if not _can_gum():
        yield
        return

    with tempfile.TemporaryDirectory(prefix="gum-spin-") as temp_dir:
        done_file = Path(temp_dir) / "done"
        proc = subprocess.Popen(
            [
                GUM_BIN,
                "spin",
                "--title",
                title,
                "--",
                "sh",
                "-c",
                'while [ ! -f "$1" ]; do sleep 0.1; done',
                "sh",
                str(done_file),
            ],
            env=_gum_env(),
        )
        try:
            yield
        finally:
            done_file.touch()
            try:
                proc.wait(timeout=2)
            except subprocess.TimeoutExpired:
                proc.terminate()
                proc.wait(timeout=2)
            time.sleep(0.05)

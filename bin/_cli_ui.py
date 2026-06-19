"""Shared TTY helpers for ~/.local/bin Python scripts."""

from __future__ import annotations

import sys
import threading
import time
from contextlib import contextmanager
from dataclasses import dataclass

_tty = sys.stderr.isatty()


class _Colors:
    pass


C = _Colors()
if _tty:
    C.b = "\033[1m"
    C.d = "\033[2m"
    C.g = "\033[32m"
    C.y = "\033[33m"
    C.r = "\033[31m"
    C.x = "\033[0m"
else:
    C.b = C.d = C.g = C.y = C.r = C.x = ""


def say(msg: str = "") -> None:
    print(msg, file=sys.stderr)


def die(msg: str, code: int = 1) -> None:
    say(f"{C.r}✗{C.x} {msg}")
    raise SystemExit(code)


def ok(msg: str) -> None:
    say(f"{C.g}✓{C.x} {msg}")


def info(msg: str) -> None:
    say(f"{C.d}…{C.x} {msg}")


def step(msg: str, current: int | None = None, total: int | None = None) -> None:
    if current is not None and total is not None:
        say(f"{C.b}[{current}/{total}]{C.x} {msg}")
        return
    say(f"{C.b}→{C.x} {msg}")


def stage(name: str, detail: str | None = None) -> None:
    if detail:
        say(f"{C.b}Stage:{C.x} {name}  {C.d}{detail}{C.x}")
        return
    say(f"{C.b}Stage:{C.x} {name}")


def progress(label: str, current: int, total: int, detail: str | None = None) -> None:
    total = max(total, 1)
    pct = int((current / total) * 100)
    suffix = f"  {C.d}{detail}{C.x}" if detail else ""
    say(f"{C.b}[{current}/{total} {pct:>3}%]{C.x} {label}{suffix}")


def read_answer(prompt: str, default: str) -> str:
    if not _tty:
        return default
    sys.stderr.write(prompt)
    sys.stderr.flush()
    try:
        with open("/dev/tty", "r", encoding="utf-8") as tty:
            answer = tty.readline().strip()
    except OSError:
        answer = sys.stdin.readline().strip()
    return answer or default


@dataclass(slots=True)
class _SpinState:
    detail: str = ""

    def set_detail(self, detail: str) -> None:
        self.detail = detail

    def clear_detail(self) -> None:
        self.detail = ""


@contextmanager
def spin(msg: str, *, detail: str = "", show_elapsed: bool = True, kind: str = "work"):
    if not _tty:
        yield
        return
    stop = threading.Event()
    state = _SpinState(detail=detail)
    started_at = time.monotonic()
    label = f"{kind}: {msg}" if kind else msg

    def _run() -> None:
        frames = "|/-\\"
        i = 0
        while not stop.wait(0.08):
            elapsed = ""
            if show_elapsed:
                seconds = int(time.monotonic() - started_at)
                elapsed = f" {C.d}({seconds}s){C.x}"
            extra = f"  {state.detail}" if state.detail else ""
            print(
                f"\r{C.d}…{C.x}  {label}{extra}{elapsed} {frames[i % 4]}",
                end="",
                file=sys.stderr,
                flush=True,
            )
            i += 1
        print("\r\033[K", end="", file=sys.stderr, flush=True)

    t = threading.Thread(target=_run, daemon=True)
    t.start()
    try:
        yield state
    finally:
        stop.set()
        t.join(timeout=1)


@contextmanager
def llm_wait(model: str | None = None, *, prompt_label: str | None = None):
    detail = f"model={model}" if model else ""
    if prompt_label:
        detail = f"{detail}  prompt={prompt_label}".strip()
    with spin("waiting for LLM response", detail=detail, kind="llm") as state:
        yield state


def confirm(prompt: str = "Proceed?") -> bool:
    if not _tty:
        return True
    try:
        sys.stderr.write(f"{C.y}?{C.x} {prompt} [Y/n] ")
        sys.stderr.flush()
        try:
            with open("/dev/tty", "r") as tty:
                ans = tty.readline().strip().lower()
        except Exception:
            ans = sys.stdin.readline().strip().lower()
        return not ans.startswith("n")
    except (KeyboardInterrupt, EOFError):
        return False


def confirm_default(prompt: str, default: bool) -> bool:
    suffix = "[Y/n]" if default else "[y/N]"
    answer = read_answer(f"{C.y}?{C.x} {prompt} {suffix} ", "y" if default else "n").lower()
    return answer.startswith("y")

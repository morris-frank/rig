#!/usr/bin/env python3
"""Small reusable terminal effects and a standalone demo."""

from __future__ import annotations

import itertools
import shutil
import sys
import time

RESET = "\x1b[0m"
HIDE = "\x1b[?25l"
SHOW = "\x1b[?25h"

flower_frames = ["*", "✱", "✳", "✹", "✸", "✷", "✶", "✺"]
glow_colors = [202, 208, 214, 220, 214, 208]
keyword = "Channelling"


def move(row: int, col: int) -> str:
    return f"\x1b[{row};{col}H"


def fg256(n: int) -> str:
    return f"\x1b[38;5;{n}m"


def style(s: str) -> str:
    return f"\x1b[{s}m"


def glow_text(text: str, tick: int, colors: list[int] | None = None) -> str:
    palette = colors or glow_colors
    rendered = []
    for i, ch in enumerate(text):
        phase = (tick - i) % len(palette)
        color = palette[phase]
        bright = style("1") if phase in (2, 3) else style("22")
        rendered.append(f"{fg256(color)}{bright}{ch}{RESET}")
    return "".join(rendered)


def spinner_frame(tick: int) -> str:
    flower = flower_frames[tick % len(flower_frames)]
    color = glow_colors[tick % len(glow_colors)]
    return f"{fg256(color)}{style('1')}{flower}{RESET}"


def status_line(
    tick: int,
    *,
    stage: str,
    detail: str = "",
    waiting_on_llm: bool = False,
    elapsed_seconds: int | None = None,
    current: int | None = None,
    total: int | None = None,
) -> str:
    status = "waiting for LLM" if waiting_on_llm else "working"
    parts = [f"{spinner_frame(tick)} {glow_text(keyword, tick)}"]
    parts.append(f"{fg256(252)}stage={stage}{RESET}")
    if current is not None and total is not None:
        parts.append(f"{fg256(244)}[{current}/{total}]{RESET}")
    parts.append(f"{fg256(220 if waiting_on_llm else 81)}{status}{RESET}")
    if detail:
        parts.append(f"{fg256(245)}{detail}{RESET}")
    if elapsed_seconds is not None:
        parts.append(f"{fg256(240)}({elapsed_seconds}s){RESET}")
    return " · ".join(parts)


def demo(text: str = keyword) -> None:
    try:
        sys.stdout.write(HIDE)
        for tick in itertools.count():
            width = shutil.get_terminal_size().columns
            progress = (tick % 100) / 100
            filled = int(width * progress)
            pulse_color = [22, 28, 34, 40, 46, 40, 34, 28][tick % 8]

            sys.stdout.write(move(1, 1))
            sys.stdout.write(fg256(pulse_color) + "█" * filled + RESET)
            sys.stdout.write(" " * max(0, width - filled))

            sys.stdout.write(move(3, 1))
            phase = tick % 120
            waiting_on_llm = 40 <= phase < 95
            stage = "extract" if phase < 95 else "rebuild-state"
            detail = "artifact=42/160" if waiting_on_llm else "writing outputs"
            sys.stdout.write(
                status_line(
                    tick,
                    stage=stage,
                    detail=detail,
                    waiting_on_llm=waiting_on_llm,
                    elapsed_seconds=tick // 12,
                    current=42 if waiting_on_llm else 160,
                    total=160,
                )
            )
            sys.stdout.flush()
            time.sleep(0.08)
    except KeyboardInterrupt:
        pass
    finally:
        sys.stdout.write(RESET + SHOW + "\n")
        sys.stdout.flush()


if __name__ == "__main__":
    demo()

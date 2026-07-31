#!/usr/bin/env python3
"""Shared gum-backed UI helpers for personal Python CLIs."""

from __future__ import annotations

import argparse
import os
import shutil
import subprocess
import sys
import tempfile
import time
from contextlib import contextmanager
from pathlib import Path

THEME_FILE = Path(__file__).with_name(".cli-theme.env")


def _load_theme() -> dict[str, str]:
    theme: dict[str, str] = {}
    try:
        for raw_line in THEME_FILE.read_text(encoding="utf-8").splitlines():
            line = raw_line.strip()
            if not line or line.startswith("#") or "=" not in line:
                continue
            key, value = line.split("=", 1)
            theme[key.strip()] = value.strip()
    except FileNotFoundError:
        pass
    return theme


THEME = _load_theme()

BANNER_ART = {
    "script": r"""                               o
  _  _  _    __,          ,_       __   _
 / |/ |/ |  /  |  |   |  /  |  |  /    |/
   |  |  |_/\_/|_/ \\_/|_/   |_|_/\\___/|__/""",
    "mini": """,-,-. ,-. . . ,-. . ,-. ,-.
| | | ,-| | | |   | |   |-'
' ' ' `-^ `-' '   ' `-' `-'""",
    "small-shadow": """                         _)
   ` \\    _` |  |  |   _| |   _|   -_)
 _|_|_| \\__,_| \\_,_| _|  _| \\__| \\___|""",
    "rounded": """┌┬┐┌─┐╷ ╷┌─┐╷┌─╴┌─╴
│││├─┤│ │├┬┘││  ├╴
╵ ╵╵ ╵└─┘╵└╴╵└─╴└─╴""",
    "box": """                   _
 _____ ___ _ _ ___|_|___ ___
|     | .'| | |  _| |  _| -_|
|_|_|_|__,|___|_| |_|___|___|""",
}


def _theme(name: str, default: str) -> str:
    return THEME.get(name, default)


def _stream_supports_style(stream) -> bool:
    return bool(getattr(stream, "isatty", lambda: False)())


def _sgr(*codes: str, stream=sys.stderr) -> str:
    if not _stream_supports_style(stream):
        return ""
    return f"\033[{';'.join(codes)}m"


def _theme_fg(name: str, default: str, *, bold: bool = False, faint: bool = False, stream=sys.stderr) -> str:
    codes: list[str] = []
    if bold:
        codes.append("1")
    if faint:
        codes.append("2")
    codes.extend(["38", "5", _theme(name, default)])
    return _sgr(*codes, stream=stream)


class C:
    b = _sgr("1")
    d = _theme_fg("CLI_COLOR_FAINT", "245", faint=True)
    g = _theme_fg("CLI_COLOR_SUCCESS", "42", bold=True)
    y = _theme_fg("CLI_COLOR_WARNING", "214", bold=True)
    r = _theme_fg("CLI_COLOR_DANGER", "196", bold=True)
    x = _sgr("0")


GUM_BIN = os.environ.get("GUM_BIN") or shutil.which("gum")


def _can_gum() -> bool:
    return bool(GUM_BIN) and sys.stderr.isatty()


def _gum_env() -> dict[str, str]:
    env = os.environ.copy()
    env.update(
        {
            "GUM_STYLE_FOREGROUND": _theme("GUM_STYLE_FOREGROUND", "252"),
            "GUM_CONFIRM_PROMPT_FOREGROUND": _theme("GUM_CONFIRM_PROMPT_FOREGROUND", "214"),
            "GUM_CONFIRM_SELECTED_FOREGROUND": _theme("GUM_CONFIRM_SELECTED_FOREGROUND", "16"),
            "GUM_CONFIRM_SELECTED_BACKGROUND": _theme("GUM_CONFIRM_SELECTED_BACKGROUND", "214"),
            "GUM_CONFIRM_UNSELECTED_FOREGROUND": _theme("GUM_CONFIRM_UNSELECTED_FOREGROUND", "252"),
            "GUM_CONFIRM_UNSELECTED_BACKGROUND": _theme("GUM_CONFIRM_UNSELECTED_BACKGROUND", "236"),
            "GUM_CONFIRM_SHOW_HELP": _theme("GUM_CONFIRM_SHOW_HELP", "false"),
            "GUM_SPIN_SPINNER": _theme("GUM_SPIN_SPINNER", "minidot"),
            "GUM_SPIN_SPINNER_FOREGROUND": _theme("GUM_SPIN_SPINNER_FOREGROUND", "214"),
            "GUM_SPIN_TITLE_FOREGROUND": _theme("GUM_SPIN_TITLE_FOREGROUND", "252"),
            "GUM_FILTER_INDICATOR": _theme("GUM_FILTER_INDICATOR", "•"),
            "GUM_FILTER_INDICATOR_FOREGROUND": _theme("GUM_FILTER_INDICATOR_FOREGROUND", "214"),
            "GUM_FILTER_MATCH_FOREGROUND": _theme("GUM_FILTER_MATCH_FOREGROUND", "214"),
            "GUM_FILTER_PROMPT_FOREGROUND": _theme("GUM_FILTER_PROMPT_FOREGROUND", "214"),
            "GUM_FILTER_HEADER_FOREGROUND": _theme("GUM_FILTER_HEADER_FOREGROUND", "252"),
            "GUM_FILTER_SHOW_HELP": _theme("GUM_FILTER_SHOW_HELP", "false"),
            "GUM_CHOOSE_CURSOR_FOREGROUND": _theme("GUM_CHOOSE_CURSOR_FOREGROUND", "214"),
            "GUM_CHOOSE_SELECTED_FOREGROUND": _theme("GUM_CHOOSE_SELECTED_FOREGROUND", "214"),
            "GUM_CHOOSE_HEADER_FOREGROUND": _theme("GUM_CHOOSE_HEADER_FOREGROUND", "252"),
            "GUM_CHOOSE_SHOW_HELP": _theme("GUM_CHOOSE_SHOW_HELP", "false"),
        }
    )
    return env


def _style(kind: str, text: str) -> str:
    if _can_gum():
        args = [GUM_BIN, "style"]
        if kind == "strong":
            args += ["--bold", "--foreground", _theme("CLI_COLOR_STRONG", "252")]
        elif kind == "success":
            args += ["--bold", "--foreground", _theme("CLI_COLOR_SUCCESS", "42")]
        elif kind == "warning":
            args += ["--bold", "--foreground", _theme("CLI_COLOR_WARNING", "214")]
        elif kind == "danger":
            args += ["--bold", "--foreground", _theme("CLI_COLOR_DANGER", "196")]
        elif kind == "faint":
            args += ["--faint", "--foreground", _theme("CLI_COLOR_FAINT", "245")]
        else:
            args += ["--foreground", _theme("CLI_COLOR_INFO", "252")]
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


def strong(text: str) -> str:
    return _style("strong", text)


def faint(text: str) -> str:
    return _style("faint", text)


def accent(text: str) -> str:
    return _style("warning", text)


def rule(width: int = 60, *, char: str = "─") -> str:
    return faint(char * width)


def _banner_style() -> str:
    preferred = _theme("CLI_BANNER_STYLE", "script").strip()
    if preferred in BANNER_ART:
        return preferred
    return "script"


def banner_text(*, stream=sys.stdout, style: str | None = None) -> str:
    art = BANNER_ART.get(style or _banner_style(), BANNER_ART["script"])
    if not _stream_supports_style(stream):
        return art

    palette = [
        _theme("CLI_COLOR_WARNING", "214"),
        _theme("CLI_COLOR_STRONG", "252"),
        _theme("CLI_COLOR_ACCENT", "220"),
    ]
    rendered: list[str] = []
    for index, line in enumerate(art.splitlines()):
        color = palette[index % len(palette)]
        rendered.append(f"{_sgr('38', '5', color, stream=stream)}{line}{_sgr('0', stream=stream)}")
    return "\n".join(rendered)


def should_show_banner(stream=sys.stderr) -> bool:
    return _stream_supports_style(stream) and os.environ.get("MAURICE_NO_ANIMATION", "0") != "1"


def print_banner(
    command: str | None = None,
    subtitle: str | None = None,
    *,
    stream=sys.stderr,
    style: str | None = None,
) -> None:
    if not should_show_banner(stream):
        return
    print(banner_text(stream=stream, style=style), file=stream)
    if command:
        print(f"{accent('›')} {strong(command)}", file=stream)
    if subtitle:
        print(faint(f"  {subtitle}"), file=stream)
    print(rule(), file=stream)


class BrandedArgumentParser(argparse.ArgumentParser):
    def __init__(
        self,
        *args,
        banner_command: str | None = None,
        banner_subtitle: str | None = None,
        banner_style: str | None = None,
        **kwargs,
    ) -> None:
        super().__init__(*args, **kwargs)
        self._banner_command = banner_command
        self._banner_subtitle = banner_subtitle
        self._banner_style = banner_style

    def format_help(self) -> str:
        help_text = super().format_help().rstrip()
        if not _stream_supports_style(sys.stdout):
            return help_text + "\n"

        parts = [banner_text(stream=sys.stdout, style=self._banner_style)]
        if self._banner_command:
            parts.append(f"{accent('›')} {strong(self._banner_command)}")
        if self._banner_subtitle:
            parts.append(faint(f"  {self._banner_subtitle}"))
        parts.append(rule())
        parts.append(help_text)
        return "\n".join(parts) + "\n"


def parser(*args, **kwargs) -> BrandedArgumentParser:
    return BrandedArgumentParser(*args, **kwargs)


def ok(message: str) -> None:
    say(_style("success", f"✓ {message}"))


def warn(message: str) -> None:
    say(_style("warning", f"! {message}"))


def die(message: str, code: int = 1) -> None:
    say(_style("danger", f"✗ {message}"))
    raise SystemExit(code)


def confirm(prompt: str = "Proceed?", *, default: bool = True) -> bool:
    """Ask a yes/no question. Non-TTY returns ``default``."""
    if not sys.stdin.isatty():
        return default
    if _can_gum():
        args = [GUM_BIN, "confirm", "--affirmative", "Yes", "--negative", "No"]
        if default:
            args.append("--default")
        else:
            args.append("--default=false")
        args.append(prompt)
        proc = subprocess.run(args, env=_gum_env())
        return proc.returncode == 0
    try:
        hint = "[Y/n]" if default else "[y/N]"
        sys.stderr.write(f"{C.y}?{C.x} {prompt} {hint} ")
        sys.stderr.flush()
        with open("/dev/tty", "r", encoding="utf-8") as tty:
            ans = tty.readline().strip().lower()
        if not ans:
            return default
        return ans.startswith("y")
    except Exception:
        return default


def choose(
    options: list[str],
    *,
    header: str | None = None,
    selected: str | None = None,
) -> str | None:
    """Pick one option. Returns None if cancelled / no TTY / empty options."""
    if not options:
        return None
    if len(options) == 1:
        return options[0]
    if _can_gum():
        args = [GUM_BIN, "choose"]
        if header:
            args += ["--header", header]
        if selected and selected in options:
            args += ["--selected", selected]
        proc = subprocess.run(
            args + options,
            capture_output=True,
            text=True,
            env=_gum_env(),
        )
        if proc.returncode != 0:
            return None
        return proc.stdout.strip() or None
    if not sys.stderr.isatty():
        return None
    # Fallback: numbered list on stderr, pick from /dev/tty
    if header:
        say(header)
    for i, opt in enumerate(options, 1):
        say(f"  {i}. {opt}")
    try:
        sys.stderr.write(f"{C.y}?{C.x} number: ")
        sys.stderr.flush()
        with open("/dev/tty", "r", encoding="utf-8") as tty:
            raw = tty.readline().strip()
        idx = int(raw)
        if 1 <= idx <= len(options):
            return options[idx - 1]
    except (ValueError, OSError):
        return None
    return None


def filter_choose(
    options: list[str],
    *,
    header: str | None = None,
    placeholder: str = "filter…",
) -> str | None:
    """Fuzzy-filter then pick one option (gum filter). Falls back to choose."""
    if not options:
        return None
    if len(options) == 1:
        return options[0]
    if _can_gum():
        args = [GUM_BIN, "filter", "--placeholder", placeholder]
        if header:
            args += ["--header", header]
        proc = subprocess.run(
            args,
            input="\n".join(options) + "\n",
            capture_output=True,
            text=True,
            env=_gum_env(),
        )
        if proc.returncode != 0:
            return None
        return proc.stdout.strip() or None
    return choose(options, header=header)


def pick_file(*, header: str | None = None, cwd: Path | None = None) -> Path | None:
    """fzf-style file picker (gum file). Returns None if cancelled."""
    if not sys.stderr.isatty():
        return None
    if _can_gum():
        args = [GUM_BIN, "file", "--file"]
        if header:
            args += ["--header", header]
        start = str(cwd or Path.cwd())
        proc = subprocess.run(
            args + [start],
            capture_output=True,
            text=True,
            env=_gum_env(),
        )
        if proc.returncode != 0:
            return None
        picked = proc.stdout.strip()
        return Path(picked) if picked else None
    die("file picker requires gum on an interactive terminal")


def multiline_write(
    *,
    header: str | None = None,
    placeholder: str = "Paste text, then submit…",
) -> str | None:
    """Multiline paste field (gum write). Returns None if cancelled."""
    if not sys.stderr.isatty():
        return None
    if _can_gum():
        args = [GUM_BIN, "write", "--placeholder", placeholder, "--height", "12"]
        if header:
            args += ["--header", header]
        proc = subprocess.run(args, capture_output=True, text=True, env=_gum_env())
        if proc.returncode != 0:
            return None
        return proc.stdout
    die("multiline input requires gum on an interactive terminal")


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

#!/usr/bin/env python3
"""skill — run a SKILL.md on a file through claude or the llm CLI.

Shell-augmentation CLI: discover skills, pick one (fuzzy), run it, optionally
chain into TTS / Telegram. Matches the function of skill.sh with slightly
different ergonomics (argparse, fuzzy filter, richer list, spinner).

Examples:

    skill list
    skill rewrite-text notes.md
    skill notes.md                          # fuzzy-pick a skill
    skill --via or -m gemini phrasing note.md
    skill chain voice-brief notes.md --then text-to-speech --then telegram-send
"""

from __future__ import annotations

import os
import re
import shutil
import subprocess
import sys
from dataclasses import dataclass, field
from pathlib import Path

import ui
from ui import accent, die, faint, filter_choose, ok, say, spin, strong, warn

# ── defaults (env-overridable) ──────────────────────────────────────────────

STYLES_DIR = Path(
    os.environ.get(
        "MAURICE_LLM_DIR",
        Path(os.environ.get("XDG_CONFIG_HOME", Path.home() / ".config")) / "llm-prompts",
    )
) / "styles"

MODEL_DEFAULT = os.environ.get("MAURICE_LLM_MODEL", "gemini")
BACKEND_DEFAULT = os.environ.get("MAURICE_LLM_BACKEND", "claude")
STYLE_DEFAULT = os.environ.get(
    "MAURICE_LLM_STYLE",
    "/Users/mfr/code/soilytix/claude-plugin/general/skills/phrasing/SKILL.md",
)
INSTRUCTION_DEFAULT = (
    "Apply the skill given in your system instructions to the provided file content. "
    "Return only the result, with no preamble or commentary."
)

# Backend aliases: shell uses `or`; docs often say `llm`. Both mean the llm CLI.
BACKEND_ALIASES = {"llm": "or", "openrouter": "or"}

FOOTER_HINTS = "[Enter]select  [/]filter  [Esc]cancel  [q]uit"


# ── skill discovery ─────────────────────────────────────────────────────────


def skill_dirs() -> list[Path]:
    override = os.environ.get("MAURICE_SKILL_DIRS")
    if override:
        return [Path(p) for p in override.split(":") if p]
    xdg = Path(os.environ.get("XDG_CONFIG_HOME", Path.home() / ".config"))
    return [
        xdg / "skills",
        Path.home() / "code/soilytix/claude-plugin/general/skills",
        Path.home() / "code/soilytix/claude-plugin/engineering/skills",
    ]


def iter_skill_paths() -> dict[str, Path]:
    """Name → SKILL.md, first root wins on collisions."""
    found: dict[str, Path] = {}
    for root in skill_dirs():
        if not root.is_dir():
            continue
        for sub in sorted(root.iterdir()):
            skill_md = sub / "SKILL.md"
            if sub.is_dir() and skill_md.is_file() and sub.name not in found:
                found[sub.name] = skill_md
    return found


def skill_names() -> list[str]:
    return sorted(iter_skill_paths())


def skill_path(name: str) -> Path:
    paths = iter_skill_paths()
    if name not in paths:
        die(f"unknown skill: {name} (try 'skill list')")
    return paths[name]


# ── template parsing ────────────────────────────────────────────────────────


@dataclass
class Template:
    model: str = MODEL_DEFAULT
    style: str = ""
    suffix: str = ""
    backend: str = ""
    prompt: str = ""
    name: str = ""
    description: str = ""
    group: str = ""
    extra: dict[str, str] = field(default_factory=dict)


def parse_template(path: Path, default_suffix: str) -> Template:
    text = path.read_text(encoding="utf-8")
    tpl = Template(suffix=default_suffix)
    lines = text.splitlines(keepends=True)
    if not lines:
        return tpl

    body_start = 0
    fm_lines: list[str] = []
    if lines[0].strip() == "---":
        for i in range(1, len(lines)):
            if lines[i].strip() == "---":
                body_start = i + 1
                break
            fm_lines.append(lines[i].rstrip("\n"))
        else:
            # Unclosed frontmatter: treat whole file as body.
            body_start = 0
            fm_lines = []

    # Walk frontmatter; support folded `description: >` blocks.
    i = 0
    while i < len(fm_lines):
        raw = fm_lines[i]
        if ":" not in raw:
            i += 1
            continue
        key, _, val = raw.partition(":")
        key = key.strip()
        val = val.strip()
        if key == "description":
            parts: list[str] = []
            rest = val.lstrip(">").strip()
            if rest:
                parts.append(rest)
            i += 1
            while i < len(fm_lines):
                cont = fm_lines[i]
                if cont and not cont[0].isspace() and ":" in cont:
                    break
                piece = cont.strip()
                if piece:
                    parts.append(piece)
                i += 1
            tpl.description = " ".join(parts)
            continue
        if key == "model" and val:
            tpl.model = val
        elif key == "style":
            tpl.style = val
        elif key == "suffix" and val:
            tpl.suffix = val
        elif key == "backend" and val:
            tpl.backend = val
        elif key == "name":
            tpl.name = val
        elif key == "group":
            tpl.group = val
        elif key:
            tpl.extra[key] = val
        i += 1

    tpl.prompt = "".join(lines[body_start:]).rstrip()
    return tpl


def short_description(desc: str, width: int = 72) -> str:
    one = re.sub(r"\s+", " ", desc).strip()
    one = one.strip("'\"")
    one = re.sub(r"^[-*]\s+", "", one)
    if len(one) <= width:
        return one
    return one[: width - 1] + "…"


# ── path / style helpers ────────────────────────────────────────────────────


def resolve_style(style: str) -> Path | None:
    if not style:
        return None
    if style.startswith("/"):
        return Path(style)
    if style.startswith("~/"):
        return Path.home() / style[2:]
    for cand in (STYLES_DIR / style, STYLES_DIR / f"{style}.md"):
        if cand.is_file():
            return cand
    return STYLES_DIR / style


def output_path(file: Path, suffix: str) -> Path:
    stem = file.stem if file.suffix else file.name
    ext = file.suffix.lstrip(".")
    if file.suffix:
        out = file.with_name(f"{stem}.{suffix}.{ext}")
    else:
        out = file.with_name(f"{file.name}.{suffix}")
    if not out.exists():
        return out
    i = 1
    while True:
        if file.suffix:
            cand = file.with_name(f"{stem}.{suffix}.{i}.{ext}")
        else:
            cand = file.with_name(f"{file.name}.{suffix}.{i}")
        if not cand.exists():
            return cand
        i += 1


def user_prompt(extra: str) -> str:
    prompt = INSTRUCTION_DEFAULT
    if extra:
        prompt += "\n\n" + extra
    return prompt


def normalize_backend(raw: str) -> str:
    backend = BACKEND_ALIASES.get(raw, raw)
    if backend not in ("claude", "or"):
        die(f"unknown backend: {raw} (use 'claude' or 'or'/'llm')")
    return backend


def require_cmd(name: str) -> None:
    if shutil.which(name) is None:
        die(f"required command not found: {name}")


# ── backends ────────────────────────────────────────────────────────────────


def run_claude(system: str, user: str, model: str | None, files: list[Path]) -> str:
    args = ["claude", "-p", "--append-system-prompt", system]
    if model:
        args += ["--model", model]
    parts = [user, ""]
    for f in files:
        parts.append(f"--- FILE: {f.name} ---")
        parts.append(f.read_text(encoding="utf-8"))
        parts.append("")
    proc = subprocess.run(
        args,
        input="\n".join(parts),
        capture_output=True,
        text=True,
    )
    if proc.returncode != 0:
        err = (proc.stderr or proc.stdout or "").strip()
        die(f"claude failed{(': ' + err) if err else ''}")
    return proc.stdout


def run_via_llm(
    system: str,
    user: str,
    model: str,
    style_path: Path | None,
    files: list[Path],
) -> str:
    args = ["llm", user, "-m", model, "-s", system]
    if style_path is not None:
        args += ["--sf", str(style_path)]
    for f in files:
        args += ["-f", str(f)]
    proc = subprocess.run(args, capture_output=True, text=True)
    if proc.returncode != 0:
        err = (proc.stderr or proc.stdout or "").strip()
        die(f"or (llm) failed{(': ' + err) if err else ''}")
    return proc.stdout


def write_log(
    log_file: Path,
    *,
    backend: str,
    model: str,
    system: str,
    user: str,
    style_path: Path | None,
    files: list[Path],
) -> None:
    chunks = [f"Backend: {backend}\nModel: {model}\n", "=== SYSTEM PROMPT ===", system, ""]
    if style_path is not None and backend.startswith("or"):
        chunks += ["=== STYLE FRAGMENT ===", style_path.read_text(encoding="utf-8"), ""]
    chunks += ["=== USER PROMPT ===", user, ""]
    for f in files:
        chunks += [f"=== FILE: {f.name} ===", f.read_text(encoding="utf-8"), ""]
    log_file.write_text("\n".join(chunks) + "\n", encoding="utf-8")
    ok(f"wrote log {log_file}")


# ── execute ─────────────────────────────────────────────────────────────────


@dataclass
class RunOpts:
    backend: str = ""
    model: str = ""
    style: str = ""
    extra: str = ""
    log: bool = False


LAST_OUTPUT: Path | None = None


def execute_skill(skill: str, files: list[Path], opts: RunOpts) -> Path:
    global LAST_OUTPUT
    tpl_path = skill_path(skill)
    tpl = parse_template(tpl_path, skill)
    if not tpl.prompt:
        die(f"skill has no prompt body: {tpl_path}")

    backend = normalize_backend(opts.backend or tpl.backend or BACKEND_DEFAULT)
    require_cmd("llm" if backend == "or" else backend)

    active_style = opts.style or tpl.style or STYLE_DEFAULT
    style_path = resolve_style(active_style) if active_style else None
    if style_path is not None and not style_path.is_file():
        die(f"style file not found: {style_path}")

    out = output_path(files[0], tpl.suffix)
    user = user_prompt(opts.extra)
    system = tpl.prompt

    if backend == "claude":
        if style_path is not None:
            system = system + "\n\n" + style_path.read_text(encoding="utf-8")
        model_label = opts.model or "default"
        if opts.log:
            write_log(
                Path(str(out) + ".log"),
                backend="claude",
                model=model_label,
                system=system,
                user=user,
                style_path=None,
                files=files,
            )
        ok(f"{skill} [claude:{model_label}] → {out}")
        with spin(f"running {skill} via claude"):
            result = run_claude(system, user, opts.model or None, files)
    else:
        model = opts.model or tpl.model
        if not model.startswith("openrouter/"):
            model = f"openrouter/{model}"
        if opts.log:
            write_log(
                Path(str(out) + ".log"),
                backend="or (llm)",
                model=model,
                system=system,
                user=user,
                style_path=style_path,
                files=files,
            )
        ok(f"{skill} [or:{model}] → {out}")
        with spin(f"running {skill} via llm"):
            result = run_via_llm(system, user, model, style_path, files)

    try:
        out.write_text(result, encoding="utf-8")
    except OSError:
        out.unlink(missing_ok=True)
        raise
    LAST_OUTPUT = out
    ok(f"wrote {out}")
    return out


# ── interactive pick ────────────────────────────────────────────────────────


def pick_skill(for_file: Path) -> str:
    names = skill_names()
    if not names:
        die("no skills found in any skill dir")
    if not sys.stdin.isatty():
        die("no skill given and no interactive terminal to pick one")
    say(faint(FOOTER_HINTS))
    picked = filter_choose(
        names,
        header=f"skill for {for_file.name}",
        placeholder="filter skills…",
    )
    if not picked:
        raise SystemExit(0)
    return picked


# ── list ────────────────────────────────────────────────────────────────────


def cmd_list(*, verbose: bool = False) -> None:
    paths = iter_skill_paths()
    if not paths:
        die("no skills found in any skill dir")
    names = sorted(paths)
    if not verbose and not sys.stdout.isatty():
        print("\n".join(names))
        return

    # Header + scrollable list: name column, muted description.
    name_w = min(max(len(n) for n in names), 28)
    for name in names:
        tpl = parse_template(paths[name], name)
        desc = short_description(tpl.description) if tpl.description else ""
        if sys.stdout.isatty():
            pad = " " * (name_w - len(name))
            if desc:
                print(f"{strong(name)}{pad}  {faint(desc)}")
            else:
                print(strong(name))
        else:
            print(f"{name}\t{desc}" if desc else name)


# ── arg parsing helpers ─────────────────────────────────────────────────────


def parse_run_flags(argv: list[str]) -> tuple[RunOpts, list[str]]:
    opts = RunOpts()
    pos: list[str] = []
    i = 0
    while i < len(argv):
        a = argv[i]
        if a in ("--via", "-b", "--backend"):
            opts.backend = argv[i + 1] if i + 1 < len(argv) else ""
            i += 2
        elif a in ("-m", "--model"):
            opts.model = argv[i + 1] if i + 1 < len(argv) else ""
            i += 2
        elif a in ("-s", "--style"):
            opts.style = argv[i + 1] if i + 1 < len(argv) else ""
            i += 2
        elif a in ("-a", "--add"):
            add = argv[i + 1] if i + 1 < len(argv) else ""
            opts.extra = f"{opts.extra}\n\n{add}".strip() if opts.extra else add
            i += 2
        elif a in ("-l", "--log"):
            opts.log = True
            i += 1
        elif a == "--":
            pos.extend(argv[i + 1 :])
            break
        elif a.startswith("-"):
            die(f"unknown flag: {a} (see 'skill -h')")
        else:
            pos.append(a)
            i += 1
    return opts, pos


def resolve_skill_and_files(pos: list[str]) -> tuple[str, list[Path]]:
    if not pos:
        die("no file given (see 'skill -h')")
    if Path(pos[0]).is_file():
        skill = ""
        files = [Path(p) for p in pos]
    else:
        skill = pos[0]
        files = [Path(p) for p in pos[1:]]
    if not files:
        die("no file given (see 'skill -h')")
    for f in files:
        if not f.is_file():
            die(f"file not found: {f}")
    if not skill:
        skill = pick_skill(files[0])
    return skill, files


def run_stage_args(argv: list[str]) -> Path:
    opts, pos = parse_run_flags(argv)
    skill, files = resolve_skill_and_files(pos)
    return execute_skill(skill, files, opts)


def plan_stage_output(argv: list[str]) -> Path:
    """Dry-run: compute the output path a stage would write."""
    _opts, pos = parse_run_flags(argv)
    if len(pos) < 2:
        die("a chain LLM stage needs a named skill and input artifact")
    skill, input_path = pos[0], Path(pos[-1])
    if Path(skill).is_file():
        die("a chain LLM stage needs a named skill")
    tpl = parse_template(skill_path(skill), skill)
    return output_path(input_path, tpl.suffix)


# ── chain ───────────────────────────────────────────────────────────────────


def confirm_delivery(artifact: Path, kind: str) -> None:
    say(f"Delivery  {kind}: {artifact}")
    if not sys.stdin.isatty():
        die("telegram delivery needs a terminal confirmation (or pass --yes)")
    if not ui.confirm(f"Send this {kind} to Telegram?", default=False):
        die("delivery cancelled")


def cmd_chain(argv: list[str]) -> None:
    chain_yes = False
    chain_dry = False
    while argv and argv[0] in ("--yes", "--dry-run"):
        if argv[0] == "--yes":
            chain_yes = True
        else:
            chain_dry = True
        argv = argv[1:]

    if "--then" in argv:
        cut = argv.index("--then")
        initial, rest = argv[:cut], argv[cut:]
    else:
        initial, rest = argv, []

    if not initial:
        die("chain needs an initial skill and file")

    if chain_dry:
        say(f"Plan      llm {' '.join(initial)}")
        artifact = plan_stage_output(initial)
        say(f"Artifact  {artifact}")
    else:
        artifact = run_stage_args(initial)
    artifact_kind = "text"

    while rest:
        if rest[0] != "--then":
            die("expected --then before the next chain stage")
        rest = rest[1:]
        if "--then" in rest:
            cut = rest.index("--then")
            stage, rest = rest[:cut], rest[cut:]
        else:
            stage, rest = rest, []
        if not stage:
            die("--then needs a stage")

        kind = stage[0]
        if kind == "llm":
            if len(stage) < 2:
                die("llm stage needs a skill")
            stage_argv = stage[1:] + [str(artifact)]
            if chain_dry:
                say(f"Plan      {' '.join(stage)} {artifact}")
                artifact = plan_stage_output(stage_argv)
                say(f"Artifact  {artifact}")
            else:
                artifact = run_stage_args(stage_argv)
                ok(f"chain artifact {artifact}")
        elif kind == "text-to-speech":
            if artifact_kind != "text":
                die(f"text-to-speech needs text input, got {artifact}")
            if chain_dry:
                say(f"Plan      text-to-speech {' '.join(stage[1:])} {artifact}".strip())
                artifact_kind = "audio"
            else:
                require_cmd("text-to-speech")
                proc = subprocess.run(
                    ["text-to-speech", "--print-output", str(artifact), *stage[1:]],
                    capture_output=True,
                    text=True,
                    check=False,
                )
                if proc.returncode != 0:
                    die((proc.stderr or "text-to-speech failed").strip())
                artifact = Path(proc.stdout.strip())
                if not artifact.is_file():
                    die("text-to-speech did not produce an audio file")
                artifact_kind = "audio"
                ok(f"chain artifact {artifact}")
        elif kind == "telegram-send":
            if chain_dry:
                say(f"Plan      telegram-send {' '.join(stage[1:])} {artifact} ({artifact_kind})".strip())
                if rest:
                    die("telegram-send must be the final chain stage")
                continue
            if rest:
                die("telegram-send must be the final chain stage")
            require_cmd("telegram-send")
            if artifact_kind == "audio":
                delivery_kind = "audio"
                delivery_args = ["--voice", str(artifact), *stage[1:]]
            else:
                delivery_kind = "text"
                delivery_args = ["-f", str(artifact), *stage[1:]]
            if not chain_yes:
                confirm_delivery(artifact, delivery_kind)
            subprocess.run(["telegram-send", *delivery_args], check=True)
        else:
            die(f"unsupported chain stage: {kind} (use llm, text-to-speech, or telegram-send)")


# ── CLI entry ───────────────────────────────────────────────────────────────


HELP = """\
Usage:
  skill [opts] <skill> <file>...   run a named skill on one or more files
  skill [opts] <file>...           fuzzy-pick a skill, then run it
  skill list [-v]                  list available skills
  skill chain [--yes] [--dry-run] <skill> <file> --then <stage>...

Options:
  --via claude|or|llm   backend (default: claude; `or`/`llm` = llm CLI)
  -m, --model NAME      model override
  -s, --style PATH      style override (default: phrasing/SKILL.md)
  -a, --add TEXT        extra instruction appended to the user prompt (repeatable)
  -l, --log             write a .log sidecar with the exact prompt and model

The skill's SKILL.md body is the system prompt; a default instruction plus any
--add text is the user prompt; the file is attached. Skills are discovered as
<root>/<name>/SKILL.md under ~/.config/skills and the soilytix claude-plugin
general/engineering dirs (override with MAURICE_SKILL_DIRS). Output is written
next to the file as <name>.<skill>.<ext>.

Chain stages: llm <skill>, text-to-speech, telegram-send.
Telegram delivery asks for confirmation unless chain --yes is given.

  [Enter] run   [/] filter skills   [?] help   [q] quit
"""


def build_parser() -> ui.BrandedArgumentParser:
    return ui.parser(
        prog="skill",
        usage="skill [opts] <skill> <file>... | <file>... | list | chain ...",
        description="Run a SKILL.md on a file through claude or the llm CLI.",
        banner_command="skill",
        banner_subtitle="run a skill on a file",
        add_help=False,
    )


def main(argv: list[str] | None = None) -> None:
    argv = list(sys.argv[1:] if argv is None else argv)

    if not argv or argv[0] in ("-h", "--help"):
        p = build_parser()
        # Prefer our hand-rolled help (richer than argparse for this CLI shape).
        if sys.stdout.isatty() and ui.should_show_banner(sys.stdout):
            print(ui.banner_text(stream=sys.stdout))
            print(f"{accent('›')} {strong('skill')}")
            print(faint("  run a skill on a file"))
            print(ui.rule())
        print(HELP, end="")
        return

    if argv[0] == "list":
        verbose = "-v" in argv[1:] or "--verbose" in argv[1:]
        cmd_list(verbose=verbose)
        return

    if argv[0] == "chain":
        cmd_chain(argv[1:])
        return

    # Flags may precede a bare `list` only when not using the list subcommand —
    # the shell form is `skill list`; keep that.
    run_stage_args(argv)


if __name__ == "__main__":
    main()

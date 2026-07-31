#!/usr/bin/env python3
"""skill — run SKILL.md prompts on text; pipe-friendly, multi-skill chains."""

from __future__ import annotations

import os
import re
import shutil
import subprocess
import sys
import tempfile
from dataclasses import dataclass, field
from datetime import datetime
from pathlib import Path

import ui
from ui import accent, die, faint, filter_choose, multiline_write, ok, pick_file, say, spin, strong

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

BACKEND_ALIASES = {"llm": "or", "openrouter": "or"}
RESERVED = frozenset({"list", "chain", "help"})
FOOTER_HINTS = "[Enter]select  [/]filter  [Esc]cancel"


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


def resolve_skill_path(name: str) -> Path:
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
    description: str = ""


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
        i += 1

    tpl.prompt = "".join(lines[body_start:]).rstrip()
    return tpl


def short_description(desc: str, width: int = 72) -> str:
    one = re.sub(r"\s+", " ", desc).strip().strip("'\"")
    one = re.sub(r"^[-*]\s+", "", one)
    if len(one) <= width:
        return one
    return one[: width - 1] + "…"


# ── paths / backends ────────────────────────────────────────────────────────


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


def unique_path(path: Path) -> Path:
    if not path.exists():
        return path
    stem, suffix = path.stem, path.suffix
    parent = path.parent
    i = 1
    while True:
        cand = parent / f"{stem}.{i}{suffix}"
        if not cand.exists():
            return cand
        i += 1


def dated_base() -> Path:
    """Marker base for stdin/paste input; first sidecar adds the skill name."""
    stamp = datetime.now().strftime("%Y-%m-%d %H_%M")
    return Path.cwd() / f"{stamp}.md"


def sidecar_path(base: Path, skill_suffix: str) -> Path:
    """Append one skill suffix onto base path stem."""
    if not base.suffix:
        return unique_path(base.with_name(f"{base.name}.{skill_suffix}"))
    stem = base.stem
    ext = base.suffix.lstrip(".")
    if re.fullmatch(r"\d{4}-\d{2}-\d{2} \d{2}_\d{2}", stem):
        return unique_path(base.with_name(f"{stem} {skill_suffix}.{ext}"))
    return unique_path(base.with_name(f"{stem}.{skill_suffix}.{ext}"))


def normalize_backend(raw: str) -> str:
    backend = BACKEND_ALIASES.get(raw, raw)
    if backend not in ("claude", "or"):
        die(f"unknown backend: {raw} (use 'claude' or 'or'/'llm')")
    return backend


def require_cmd(name: str) -> None:
    if shutil.which(name) is None:
        die(f"required command not found: {name}")


def user_prompt(extra: str) -> str:
    return INSTRUCTION_DEFAULT + (f"\n\n{extra}" if extra else "")


def run_claude(system: str, user: str, model: str | None, content: str, label: str) -> str:
    args = ["claude", "-p", "--append-system-prompt", system]
    if model:
        args += ["--model", model]
    body = "\n".join([user, "", f"--- FILE: {label} ---", content, ""])
    proc = subprocess.run(args, input=body, capture_output=True, text=True)
    if proc.returncode != 0:
        err = (proc.stderr or proc.stdout or "").strip()
        die(f"claude failed{(': ' + err) if err else ''}")
    return proc.stdout


def run_via_llm(
    system: str,
    user: str,
    model: str,
    style_path: Path | None,
    content: str,
) -> str:
    with tempfile.NamedTemporaryFile(mode="w", suffix=".txt", delete=False, encoding="utf-8") as tmp:
        tmp.write(content)
        tmp_path = tmp.name
    try:
        args = ["llm", user, "-m", model, "-s", system, "-f", tmp_path]
        if style_path is not None:
            args += ["--sf", str(style_path)]
        proc = subprocess.run(args, capture_output=True, text=True)
        if proc.returncode != 0:
            err = (proc.stderr or proc.stdout or "").strip()
            die(f"or (llm) failed{(': ' + err) if err else ''}")
        return proc.stdout
    finally:
        Path(tmp_path).unlink(missing_ok=True)


def write_log(
    log_file: Path,
    *,
    backend: str,
    model: str,
    system: str,
    user: str,
    content: str,
    style_path: Path | None,
) -> None:
    chunks = [f"Backend: {backend}\nModel: {model}\n", "=== SYSTEM PROMPT ===", system, ""]
    if style_path is not None and backend.startswith("or"):
        chunks += ["=== STYLE FRAGMENT ===", style_path.read_text(encoding="utf-8"), ""]
    chunks += ["=== USER PROMPT ===", user, "", "=== CONTENT ===", content, ""]
    log_file.write_text("\n".join(chunks) + "\n", encoding="utf-8")
    ok(f"wrote log {log_file}")


# ── run opts / execute ─────────────────────────────────────────────────────


@dataclass
class RunOpts:
    backend: str = ""
    model: str = ""
    style: str = ""
    extra: str = ""
    log: bool = False


def execute_skill(
    skill: str,
    content: str,
    *,
    label: str,
    sidecar_base: Path,
    opts: RunOpts,
) -> tuple[str, Path]:
    tpl_path = resolve_skill_path(skill)
    tpl = parse_template(tpl_path, skill)
    if not tpl.prompt:
        die(f"skill has no prompt body: {tpl_path}")

    backend = normalize_backend(opts.backend or tpl.backend or BACKEND_DEFAULT)
    require_cmd("llm" if backend == "or" else backend)

    active_style = opts.style or tpl.style or STYLE_DEFAULT
    style_path = resolve_style(active_style) if active_style else None
    if style_path is not None and not style_path.is_file():
        die(f"style file not found: {style_path}")

    out = sidecar_path(sidecar_base, tpl.suffix)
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
                content=content,
                style_path=None,
            )
        ok(f"{skill} [claude:{model_label}] → {out}")
        with spin(f"running {skill} via claude"):
            result = run_claude(system, user, opts.model or None, content, label)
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
                content=content,
                style_path=style_path,
            )
        ok(f"{skill} [or:{model}] → {out}")
        with spin(f"running {skill} via llm"):
            result = run_via_llm(system, user, model, style_path, content)

    try:
        out.write_text(result, encoding="utf-8")
    except OSError:
        out.unlink(missing_ok=True)
        raise
    ok(f"wrote {out}")
    return result, out


# ── input assembly ──────────────────────────────────────────────────────────


@dataclass
class ParsedArgs:
    opts: RunOpts
    skills: list[str]
    file_flag: bool = False
    file_path: Path | None = None


def parse_argv(argv: list[str]) -> ParsedArgs:
    opts = RunOpts()
    skills: list[str] = []
    file_flag = False
    file_path: Path | None = None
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
        elif a in ("-f", "--file"):
            file_flag = True
            if i + 1 < len(argv) and not argv[i + 1].startswith("-"):
                file_path = Path(argv[i + 1])
                i += 2
            else:
                i += 1
        elif a == "--":
            skills.extend(argv[i + 1 :])
            break
        elif a.startswith("-"):
            die(f"unknown flag: {a} (see 'skill -h')")
        else:
            skills.append(a)
            i += 1
    return ParsedArgs(opts=opts, skills=skills, file_flag=file_flag, file_path=file_path)


def stdin_available() -> bool:
    return not sys.stdin.isatty()


def read_stdin() -> str:
    if not stdin_available():
        return ""
    data = sys.stdin.read()
    return data if data is not None else ""


def pick_skill_name(header: str = "skill") -> str:
    names = skill_names()
    if not names:
        die("no skills found in any skill dir")
    if not sys.stderr.isatty():
        die("no skill given and no interactive terminal to pick one")
    say(faint(FOOTER_HINTS))
    picked = filter_choose(names, header=header, placeholder="filter skills…")
    if not picked:
        raise SystemExit(0)
    return picked


def resolve_file_path(parsed: ParsedArgs) -> Path | None:
    if parsed.file_path is not None:
        if not parsed.file_path.is_file():
            die(f"file not found: {parsed.file_path}")
        return parsed.file_path.resolve()
    if parsed.file_flag:
        if not sys.stderr.isatty():
            die("-f needs an interactive terminal for the file picker")
        say(faint(FOOTER_HINTS))
        picked = pick_file(header="pick a file to append")
        if picked is None:
            raise SystemExit(0)
        if not picked.is_file():
            die(f"file not found: {picked}")
        return picked.resolve()
    return None


def assemble_input(parsed: ParsedArgs, skills: list[str]) -> tuple[str, Path | None]:
    """Return (content, known_path_for_sidecars)."""
    parts: list[str] = []
    known: Path | None = None

    stdin_text = read_stdin()
    if stdin_text:
        parts.append(stdin_text.rstrip("\n"))

    file_path = resolve_file_path(parsed)
    if file_path is not None:
        parts.append(file_path.read_text(encoding="utf-8").rstrip("\n"))
        known = file_path

    if not parts:
        if not sys.stderr.isatty():
            die("no input: pipe stdin, pass -f, or run interactively")
        skill_hint = ", ".join(skills) if skills else "skill"
        pasted = multiline_write(
            header=f"input for {skill_hint}",
            placeholder="Paste text, then submit…",
        )
        if pasted is None:
            raise SystemExit(0)
        parts.append(pasted.rstrip("\n"))

    content = "\n\n".join(p for p in parts if p)
    if not content.strip():
        die("empty input")
    return content, known


def run_pipeline(parsed: ParsedArgs) -> str:
    skills = [s for s in parsed.skills if s not in RESERVED]
    if not skills:
        skills = [pick_skill_name()]

    content, known_path = assemble_input(parsed, skills)
    label = known_path.name if known_path else "input"

    if known_path is not None:
        sidecar_base = known_path
    else:
        sidecar_base = dated_base()

    result = content
    for skill in skills:
        result, sidecar_base = execute_skill(
            skill,
            result,
            label=label,
            sidecar_base=sidecar_base,
            opts=parsed.opts,
        )
        label = sidecar_base.name

    return result


# ── list / help ─────────────────────────────────────────────────────────────


def cmd_list(*, verbose: bool = False) -> None:
    paths = iter_skill_paths()
    if not paths:
        die("no skills found in any skill dir")
    names = sorted(paths)
    if not verbose and not sys.stdout.isatty():
        print("\n".join(names))
        return
    name_w = min(max(len(n) for n in names), 28)
    for name in names:
        tpl = parse_template(paths[name], name)
        desc = short_description(tpl.description) if tpl.description else ""
        if sys.stdout.isatty():
            pad = " " * (name_w - len(name))
            print(f"{strong(name)}{pad}  {faint(desc)}" if desc else strong(name))
        else:
            print(f"{name}\t{desc}" if desc else name)


HELP = """\
Usage:
  skill                              multiline input, pick skill
  skill <skill>...                   multiline input (or stdin / -f)
  skill -f                           pick file, pick skill
  skill -f <file>                    file input, pick skill
  skill <skill> -f <file>            run skill on file
  skill -f <file> <skill>...         run skill chain on file
  skill list [-v]                    list skills

  cat doc.md | skill rephrase
  cat doc.md | skill rephrase writing
  cat doc.md | skill rephrase | skill writing
  cat doc.md | skill rephrase -f       append picked file to stdin
  cat doc.md | skill -f                append file, pick skill

Options:
  -f, --file [PATH]     append file contents (picker when PATH omitted)
  --via claude|or|llm   backend (default: claude)
  -m, --model NAME      model override
  -s, --style PATH      style override
  -a, --add TEXT        extra user instruction (repeatable)
  -l, --log             write .log sidecar with prompt details

Output: final result on stdout; every stage writes a sidecar next to the
input file or as YYYY-mm-dd HH_mm <skill>.md when no file is known.
"""


def main(argv: list[str] | None = None) -> None:
    argv = list(sys.argv[1:] if argv is None else argv)

    if not argv or argv[0] in ("-h", "--help"):
        if sys.stdout.isatty() and ui.should_show_banner(sys.stdout):
            print(ui.banner_text(stream=sys.stdout))
            print(f"{accent('›')} {strong('skill')}")
            print(faint("  run skills on text"))
            print(ui.rule())
        print(HELP, end="")
        return

    if argv[0] == "list":
        verbose = "-v" in argv[1:] or "--verbose" in argv[1:]
        cmd_list(verbose=verbose)
        return

    parsed = parse_argv(argv)
    result = run_pipeline(parsed)
    sys.stdout.write(result)
    if result and not result.endswith("\n"):
        sys.stdout.write("\n")


if __name__ == "__main__":
    main()

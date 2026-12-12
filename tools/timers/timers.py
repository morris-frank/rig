#!/usr/bin/env -S uv run --script
# /// script
# requires-python = ">=3.13"
# dependencies = []
# ///
"""timers: view, edit, pause, run and delete your own scheduled jobs (launchd agents + crontab).

  timers          the TUI (fzf, laid out like `rig`): type to filter names, ^s names/all
                  enter run now · ^g edit command/prompt (zed; save and close applies it, log opens beside it)
                  ^n new job · ^p pause/resume · ^t edit timing · ^x delete · esc or ^c quit

Only bespoke jobs are listed: LaunchAgents with a schedule (StartCalendarInterval,
StartInterval, WatchPaths) minus vendor prefixes, plus crontab lines. Timings are typed
in plain words and rewritten by `llm`; list names are predicted by `llm` and cached.
New jobs are written to ~/Library/LaunchAgents, or to $TIMERS_AGENTS_DIR (say, a dotfiles
repo) and symlinked in; $TIMERS_LABEL_PREFIX prefixes their labels (default `local.`).
Edits open in zed when it is installed, else in $VISUAL / $EDITOR.
"""

import hashlib
import json
import os
import plistlib
import re
import shlex
import shutil
import subprocess
import sys
import tempfile
import time
from pathlib import Path

HOME = Path.home()
AGENTS = HOME / "Library/LaunchAgents"
AGENTS_DIR = Path(os.environ.get("TIMERS_AGENTS_DIR") or AGENTS).expanduser()
LABEL_PREFIX = os.environ.get("TIMERS_LABEL_PREFIX", "local.")
VENDOR = ("com.apple.", "com.google.", "sh.brew.", "com.barco.", "sh.atuin.")
CACHE = HOME / ".cache/timers/labels.json"
PAUSED = "#paused# "
UID = os.getuid()
DOMAIN = f"gui/{UID}"
ME = shlex.quote(os.path.abspath(sys.argv[0]))
DIM, BOLD, OFF = "\033[2m", "\033[1m", "\033[0m"
NAME_WIDTH = 32


def rgb(hexcode):
    h = hexcode.lstrip("#")
    return "\033[38;2;{};{};{}m".format(*(int(h[i : i + 2], 16) for i in (0, 2, 4)))


# The look is rig's (bin/rig in morris-frank/rig): its inks, which clear ~3.5:1 on both the light
# and the dark terminal grounds, its Nerd Font marks, and its rule that a state is a word, said
# only when it needs you -- a healthy job carries no marker.
INK = {
    "accent": "#C96A52",  # terracotta ink
    "muted": "#8A857C",
    "warn": "#E59D2A",
    "risk": "#D14D41",
    "glacier": "#5E8C7A",
}
STATE = {"active": ("", "muted"), "paused": ("paused", "warn"), "failed": ("failed", "risk")}
# Marks as escapes: a private-use codepoint does not survive every tool that touches a file.
TIMER_ICON = "\U000f051b"  # timer outline
CLAUDE_ICON = "\uec82"  # claude mark
NAME_ICON = [  # first match wins; checked against the command's program names
    (re.compile(r"^tg$"), "\uf2c6"),  # telegram
    (re.compile(r"^git"), "\ue702"),  # git
    (re.compile(r"claude"), CLAUDE_ICON),
    (re.compile(r"^nblm|notebooklm"), "\U000f0994"),  # podcast
    (re.compile(r"^asn|finance"), "\uf19c"),  # bank
    (re.compile(r"usage"), "\U000f012a"),  # chart line
    (re.compile(r"meeting"), "\uf0c0"),  # users
    (re.compile(r"chrome"), "\uf268"),  # chrome
]
WEEKDAYS = ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun"]
MONTHS = ["", "Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]


def sh(*args, **kw):
    if "input" not in kw:
        kw["stdin"] = subprocess.DEVNULL
    return subprocess.run(args, capture_output=True, text=True, **kw)


# ── jobs ────────────────────────────────────────────────────────────────────


def launchd_jobs():
    listed = {}
    for line in sh("launchctl", "list").stdout.splitlines()[1:]:
        pid, status, label = line.split("\t")
        listed[label] = (pid, status)
    disabled = set(re.findall(r'"([^"]+)" => (?:disabled|true)', sh("launchctl", "print-disabled", DOMAIN).stdout))
    jobs = []
    for path in sorted(AGENTS.glob("*.plist")):
        try:
            d = plistlib.loads(path.read_bytes())
        except Exception:
            continue
        label = d.get("Label", path.stem)
        if label.startswith(VENDOR) or not ({"StartCalendarInterval", "StartInterval", "WatchPaths"} & d.keys()):
            continue
        pid, status = listed.get(label, (None, None))
        jobs.append(
            {
                "id": f"launchd:{label}",
                "src": "launchd",
                "label": label,
                "path": path,
                "plist": d,
                "loaded": label in listed,
                "paused": label in disabled or label not in listed,
                "running": pid not in (None, "-"),
                "status": status,
            }
        )
    return jobs


def crontab_lines():
    r = sh("crontab", "-l")
    return r.stdout.splitlines() if r.returncode == 0 else []


def cron_jobs():
    jobs = []
    for i, line in enumerate(crontab_lines()):
        paused = line.startswith(PAUSED)
        body = line[len(PAUSED) :] if paused else line
        if not body.strip() or body.lstrip().startswith("#") or re.match(r"^\w+=", body):
            continue
        parts = body.split(None, 5)
        if body.startswith("@"):
            parts = body.split(None, 1)
            spec, cmd = parts[0], parts[1] if len(parts) > 1 else ""
        elif len(parts) == 6:
            spec, cmd = " ".join(parts[:5]), parts[5]
        else:
            continue
        jobs.append(
            {
                "id": f"cron:{i}",
                "src": "cron",
                "label": f"crontab line {i + 1}",
                "line": i,
                "spec": spec,
                "cmd": cmd,
                "paused": paused,
                "loaded": not paused,
                "status": None,
            }
        )
    return jobs


def all_jobs():
    return launchd_jobs() + cron_jobs()


def find(job_id):
    for j in all_jobs():
        if j["id"] == job_id:
            return j
    sys.exit(f"timers: no job {job_id}")


def claude_prompt_index(args):
    """Index of the prompt in a `claude -p ... -- PROMPT` (or older `claude -p PROMPT ...`) argv,
    also behind a wrapper such as `mise exec --`."""
    c = next((k for k, a in enumerate(args) if Path(a).name == "claude"), None)
    if c is None or "-p" not in args[c:]:
        return None
    rest = args[c:]
    i = c + rest.index("--" if "--" in rest else "-p") + 1
    return i if i < len(args) else None


def kind_and_command(j):
    if j["src"] == "cron":
        return "shell (cron)", j["cmd"]
    args = j["plist"].get("ProgramArguments") or [j["plist"].get("Program", "")]
    i = claude_prompt_index(args)
    if i is not None:
        return "claude prompt", args[i]
    if len(args) == 3 and Path(args[0]).name in ("sh", "bash", "zsh") and args[1] == "-c":
        return "shell script", args[2]
    return "command", shlex.join(args)


# ── schedule formatting ─────────────────────────────────────────────────────


def fmt_cal(c):
    hm = None
    if "Hour" in c:
        hm = f"{c['Hour']:02d}:{c.get('Minute', 0):02d}"
    elif "Minute" in c:
        hm = f"hourly at :{c['Minute']:02d}"
    else:
        hm = "every minute"
    if "Month" in c and "Day" in c:
        return f"{MONTHS[c['Month']]} {c['Day']} {hm} (yearly)"
    if "Day" in c:
        return f"day {c['Day']} of each month, {hm}"
    if "Weekday" in c:
        return f"{WEEKDAYS[c['Weekday']]} {hm}"
    return f"daily {hm}" if "Hour" in c else hm


def human_schedule(j):
    if j["src"] == "cron":
        return f"cron {j['spec']}"
    d = j["plist"]
    if "StartInterval" in d:
        s = d["StartInterval"]
        return f"every {s // 3600} h" if s % 3600 == 0 else f"every {s // 60} min" if s % 60 == 0 else f"every {s} s"
    if "StartCalendarInterval" in d:
        c = d["StartCalendarInterval"]
        return " + ".join(fmt_cal(x) for x in (c if isinstance(c, list) else [c]))
    if "WatchPaths" in d:
        return "on change of " + ", ".join(Path(p).name for p in d["WatchPaths"])
    return "—"


# ── llm ─────────────────────────────────────────────────────────────────────


def llm(system, text):
    r = sh("llm", "--no-log", "-s", system, text, timeout=60)
    if r.returncode != 0:
        sys.exit(f"timers: llm failed: {r.stderr.strip()}")
    out = r.stdout.strip()
    out = re.sub(r"^```(?:json)?\s*|\s*```$", "", out)
    return json.loads(out)


def cache_key(j):
    return hashlib.sha1((j["label"] + kind_and_command(j)[1]).encode(), usedforsecurity=False).hexdigest()[:16]


def plain_name(label):
    """A readable stand-in until llm has named a job: `com.morris-frank.asn-report` -> `asn report`."""
    parts = label.split(".")
    if len(parts) >= 3 and parts[0] in ("com", "org", "net", "io", "local", "sh", "dev"):
        parts = parts[2:]
    elif parts[0] == "local" and len(parts) > 1:
        parts = parts[1:]
    return re.sub(r"[-_.]+", " ", ".".join(parts)).strip() or label


def labels(jobs, fetch=True):
    """Short names per job, cached by label+command; missing ones fetched in one llm call
    (unless `fetch` is off, as for rig, which must not wait on a model to draw its list)."""
    try:
        cache = json.loads(CACHE.read_text())
    except Exception:
        cache = {}
    missing = [j for j in jobs if cache_key(j) not in cache]
    if missing and fetch and shutil.which("llm"):
        payload = {
            cache_key(j): {"id": j["label"], "when": human_schedule(j), "command": kind_and_command(j)[1][:600]}
            for j in missing
        }
        sys_prompt = (
            "For each scheduled job, write a 2-5 word lowercase name saying what it does "
            "(e.g. 'ai usage report', 'notebooklm sync'). Reply with only a JSON object "
            "mapping the same keys to the names."
        )
        try:
            cache.update(llm(sys_prompt, json.dumps(payload)))
            CACHE.parent.mkdir(parents=True, exist_ok=True)
            CACHE.write_text(json.dumps(cache, indent=1))
        except Exception:
            pass
    return {j["id"]: cache.get(cache_key(j)) or plain_name(j["label"]) for j in jobs}


TIMING_PROMPT = """Convert the user's description of when a job should run into JSON, nothing else:
{"human": "<short readback, e.g. 'weekdays at 08:00'>",
 "launchd": {"StartInterval": <seconds>} OR {"StartCalendarInterval": <dict or list of dicts>},
 "cron": "<5-field cron expression>"}
StartCalendarInterval dicts use integer keys Minute, Hour, Day, Weekday (0=Sun), Month; omitted = any.
Use a list of dicts for several times (e.g. weekdays = five dicts with Weekday 1..5).
Prefer StartCalendarInterval for clock times and StartInterval for "every N minutes/hours".
Current schedule for context: """


def ask_timing(current):
    text = ask(f"When should it run? (now: {current}; e.g. weekdays at 8am, every 20 minutes)")
    if not text:
        return None
    t = llm(TIMING_PROMPT + current, text)
    # The model sometimes hoists StartInterval/StartCalendarInterval to the top level instead of nesting them.
    t.setdefault("launchd", {k: t.pop(k) for k in ("StartInterval", "StartCalendarInterval") if k in t})
    if confirm(f"→ {t['human']}   ({json.dumps(t['launchd'])} · cron {t['cron']})  Apply?"):
        return t
    return None


# ── ui helpers ──────────────────────────────────────────────────────────────


def ask(prompt, default=""):
    """One line from the terminal (fzf's execute() keeps it); Enter takes the default."""
    try:
        # Separate handles: "r+" needs a seekable file and a tty isn't one.
        with open("/dev/tty", "w") as out, open("/dev/tty") as tty:
            out.write(f"{prompt}{f' [{default}]' if default else ''}: ")
            out.flush()
            line = tty.readline()
    except OSError:
        return None
    if not line:  # EOF / ^D
        return None
    return line.strip() or default or None


def confirm(prompt):
    return (ask(f"{prompt} [Y/n]") or "y").lower()[:1] != "n"


def choose(header, *options):
    menu = "\n".join(f"  {i}) {o}" for i, o in enumerate(options, 1))
    a = ask(f"{header}\n{menu}\nchoice", "1")
    return options[int(a) - 1] if a and a.isdigit() and 1 <= int(a) <= len(options) else None


def edit_text(text, suffix=".txt"):
    """Edit text in a temp file; zed's --wait returns once the tab is closed, so the save can be read back."""
    with tempfile.NamedTemporaryFile("w", suffix=suffix, delete=False) as f:
        f.write(text)
    if shutil.which("zed"):
        editor = ["zed", "--new", "--wait"]
    else:
        editor = shlex.split(os.environ.get("VISUAL") or os.environ.get("EDITOR") or "vi")
    subprocess.run(editor + [f.name])
    new = Path(f.name).read_text()
    os.unlink(f.name)
    return new


# ── actions ─────────────────────────────────────────────────────────────────


def write_crontab(lines):
    subprocess.run(["crontab", "-"], input="\n".join(lines) + "\n", text=True, check=True)


def save_plist(j):
    with open(j["path"], "wb") as f:  # writes through a repo symlink
        plistlib.dump(j["plist"], f)
    if not j["paused"]:
        sh("launchctl", "bootout", f"{DOMAIN}/{j['label']}")
        sh("launchctl", "bootstrap", DOMAIN, str(j["path"]))


def run_now(j):
    if j["src"] == "cron":
        subprocess.Popen(
            ["/bin/sh", "-c", j["cmd"]],
            start_new_session=True,
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
            cwd=HOME,
        )
    elif j["loaded"]:
        sh("launchctl", "kickstart", f"{DOMAIN}/{j['label']}")
    else:  # paused: launchd won't kickstart it, so run its argv the way launchd would
        d = j["plist"]
        out = open(d.get("StandardOutPath", os.devnull), "a")
        err = open(d.get("StandardErrorPath", os.devnull), "a")
        subprocess.Popen(
            d.get("ProgramArguments") or [d["Program"]],
            cwd=d.get("WorkingDirectory", HOME),
            env={**os.environ, **d.get("EnvironmentVariables", {})},
            stdout=out,
            stderr=err,
            start_new_session=True,
        )


def toggle_pause(j):
    if j["src"] == "cron":
        lines = crontab_lines()
        line = lines[j["line"]]
        lines[j["line"]] = line[len(PAUSED) :] if j["paused"] else PAUSED + line
        write_crontab(lines)
    elif j["paused"]:
        sh("launchctl", "enable", f"{DOMAIN}/{j['label']}")
        sh("launchctl", "bootstrap", DOMAIN, str(j["path"]))
    else:
        sh("launchctl", "bootout", f"{DOMAIN}/{j['label']}")
        sh("launchctl", "disable", f"{DOMAIN}/{j['label']}")


def delete(j):
    if not confirm(f"Delete {j['label']}?"):
        return
    if j["src"] == "cron":
        lines = crontab_lines()
        del lines[j["line"]]
        write_crontab(lines)
        return
    sh("launchctl", "bootout", f"{DOMAIN}/{j['label']}")
    target = j["path"].resolve()
    trash = HOME / ".Trash" / target.name
    shutil.move(target, trash)
    j["path"].unlink(missing_ok=True)
    print(f"moved {target} → {trash}")


def edit_timing(j):
    t = ask_timing(human_schedule(j))
    if not t:
        return
    if j["src"] == "cron":
        lines = crontab_lines()
        lines[j["line"]] = (PAUSED if j["paused"] else "") + f"{t['cron']} {j['cmd']}"
        write_crontab(lines)
        return
    for k in ("StartInterval", "StartCalendarInterval", "WatchPaths"):
        j["plist"].pop(k, None)
    j["plist"].update(t["launchd"])
    save_plist(j)


def edit_command(j):
    kind, cmd = kind_and_command(j)
    logs = [p for p in log_paths(j) if Path(p).exists()]
    if logs and shutil.which("zed"):  # for reading only, in its own window, not waited on
        subprocess.Popen(["zed", "--new", *logs], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    new = edit_text(cmd + ("\n" if kind == "command" else ""), ".md" if kind == "claude prompt" else ".sh")
    if new.strip() == cmd.strip():
        return
    if j["src"] == "cron":
        lines = crontab_lines()
        lines[j["line"]] = (PAUSED if j["paused"] else "") + f"{j['spec']} {' '.join(new.split())}"
        write_crontab(lines)
        return
    args = j["plist"].get("ProgramArguments") or [j["plist"].pop("Program")]
    if kind == "claude prompt":
        args[claude_prompt_index(args)] = new.strip()
    elif kind == "shell script":
        args[2] = new
    else:
        args = shlex.split(new)
    j["plist"]["ProgramArguments"] = args
    save_plist(j)


def new_job():
    kind = choose("New job", "claude prompt", "shell command")
    if not kind:
        return
    name = ask("Short name, becomes the label (e.g. weekly-pipeline-digest)")
    if not name:
        return
    slug = re.sub(r"[^a-z0-9]+", "-", name.lower()).strip("-")
    label = f"{LABEL_PREFIX}{slug}"
    cwd = ask("Working directory", str(HOME))
    t = ask_timing("none yet")
    if not t:
        return
    body = edit_text("", ".md" if kind == "claude prompt" else ".sh").strip()
    if not body:
        return
    if kind == "claude prompt":
        args = [
            shutil.which("claude") or str(HOME / ".local/bin/claude"),
            "-p",
            "--permission-mode",
            "acceptEdits",
            "--allowedTools",
            "Read Glob Grep Write Edit Skill",
            "--",  # a prompt starting with "-" would otherwise parse as an option
            body,
        ]
    else:
        args = ["/bin/zsh", "-c", body]
    log = str(HOME / f"Library/Logs/{slug}.log")
    d = {
        "Label": label,
        "ProgramArguments": args,
        "WorkingDirectory": os.path.expanduser(cwd or str(HOME)),
        "EnvironmentVariables": {
            "PATH": f"{HOME}/.local/bin:{HOME}/bin:/opt/homebrew/bin:/usr/bin:/bin:/usr/sbin:/sbin",
            "HOME": str(HOME),
        },
        "RunAtLoad": False,
        "ProcessType": "Background",
        "StandardOutPath": log,
        "StandardErrorPath": log,
        **t["launchd"],
    }
    AGENTS_DIR.mkdir(parents=True, exist_ok=True)
    src = AGENTS_DIR / f"{label}.plist"
    with open(src, "wb") as f:
        plistlib.dump(d, f)
    link = AGENTS / src.name
    if link != src:  # kept elsewhere: launchd only reads ~/Library/LaunchAgents, so link it in
        AGENTS.mkdir(parents=True, exist_ok=True)
        link.unlink(missing_ok=True)
        link.symlink_to(src)
    sh("launchctl", "bootstrap", DOMAIN, str(link))


# ── views ───────────────────────────────────────────────────────────────────


def state(j):
    return "paused" if j["paused"] else "failed" if j["status"] not in (None, "0") else "active"


def state_word(j):
    word, ink = STATE[state(j)]
    return f"{rgb(INK[ink])}{word}{OFF} " if word else ""


def icon(j):
    """rig's mark for the job: Claude's for a prompt, else the first known program it runs."""
    kind, cmd = kind_and_command(j)
    if kind == "claude prompt":
        return CLAUDE_ICON
    try:
        words = shlex.split(cmd)
    except ValueError:
        words = cmd.split()
    for w in words:
        name = Path(w).name
        for pattern, mark in NAME_ICON:
            if pattern.search(name):
                return mark
    return TIMER_ICON


def rows():
    jobs = all_jobs()
    names = labels(jobs)
    muted, ink = rgb(INK["muted"]), rgb(INK["glacier"])
    for j in jobs:
        name = names[j["id"]]
        name = name if len(name) <= NAME_WIDTH else name[: NAME_WIDTH - 1] + "…"
        t = last_run(j)
        when = human_schedule(j) + (f" · ran {ago(time.time() - t)}" if t else "")
        # field 2 (mark + name) is what is searched by default, field 3 only after ^s;
        # the padding sits in field 3, outside what is matched
        pad = " " * (NAME_WIDTH - len(name))
        print(f"{j['id']}\t{ink}{icon(j)}{OFF} {BOLD}{name}{OFF}\t{pad}{state_word(j)}{muted}{when}{OFF}")


def tail(path, n=10):
    try:
        return "\n".join(Path(path).read_text(errors="replace").splitlines()[-n:])
    except Exception:
        return None


def log_paths(j):
    if j["src"] == "cron":  # whatever the command redirects into
        found = re.findall(r"\d?>>?\s*([^\s&|;]+)", j["cmd"])
    else:
        found = [j["plist"].get("StandardOutPath"), j["plist"].get("StandardErrorPath")]
    return [os.path.expanduser(p) for p in dict.fromkeys(filter(None, found)) if p != "/dev/null"]


def last_run(j):
    """Newest log write, the closest launchd and cron come to a last-run time."""
    return max((Path(p).stat().st_mtime for p in log_paths(j) if Path(p).exists()), default=None)


def ago(secs):
    for unit, n in (("d", 86400), ("h", 3600), ("min", 60)):
        if secs >= n:
            return f"{int(secs // n)}{unit} ago"
    return "just now"


def highlight(text, lang):
    if not shutil.which("bat"):
        return text
    r = sh("bat", "--color=always", "--style=plain", "--paging=never", "-l", lang, input=text)
    return r.stdout if r.returncode == 0 else text


def field(label, value):
    print(f"{rgb(INK['muted'])}{label:<7}{OFF}{value}")


def section(title):
    print(f"\n{DIM}── {title} ──{OFF}", flush=True)


def preview(job_id):
    j = find(job_id)
    kind, cmd = kind_and_command(j)
    ink = rgb(INK["glacier"])
    print(f"{ink}{icon(j)}{OFF}  {BOLD}{labels([j], fetch=False)[j['id']]}{OFF}  {ink}{kind}{OFF}")
    print(f"{DIM}{j['label']} · {j.get('path') or 'crontab'}{OFF}\n")
    word, sink = STATE[state(j)]
    status = f"{rgb(INK[sink])}{word}{OFF}" if word else "running now" if j.get("running") else "scheduled"
    if j["status"] not in (None, "0"):
        status += f"  {DIM}last exit {j['status']}{OFF}"
    field("state", status)
    field("when", human_schedule(j))
    t = last_run(j)
    if t:
        field("ran", f"{time.strftime('%Y-%m-%d %H:%M', time.localtime(t))}  {DIM}{ago(time.time() - t)}{OFF}")
    if j["src"] == "launchd":
        d = j["plist"]
        raw = {k: d[k] for k in ("StartInterval", "StartCalendarInterval", "WatchPaths") if k in d}
        field("raw", f"{DIM}{json.dumps(raw)}{OFF}")
        if "WorkingDirectory" in d:
            field("cwd", d["WorkingDirectory"])
        args = d.get("ProgramArguments", [])
        i = claude_prompt_index(args)
        if i is not None and args[i + 1 :]:
            field("flags", shlex.join(args[i + 1 :]))
    md = kind == "claude prompt"
    for p in log_paths(j):
        t = tail(p, 40)
        if t:  # a claude job's log is its responses, so render it as markdown
            section(p)
            print(highlight(t, "md") if md else DIM + t + OFF)
    section("prompt" if md else "command")
    print(highlight(cmd, "md" if md else "sh"))


def tui():
    """The fzf list, in rig's layout and colours."""
    head = "enter run · esc leave · ^g edit · ^n new · ^p pause · ^t timing · ^x delete · ^s names/all"
    reload = f"reload({ME} --rows)+refresh-preview"
    accent, muted = INK["accent"], INK["muted"]
    fzf = [
        "fzf",
        "--ansi",
        "--delimiter=\t",
        "--with-nth=2..",
        "--nth=1",  # names only, as in rig; ^s widens it to the schedule column
        "--tiebreak=begin,index",
        "--tabstop=1",
        "--height=~50%",
        "--min-height=16",
        "--layout=reverse",
        "--info=inline-right",
        "--pointer=\u258c",
        "--gutter= ",
        "--prompt=timers › ",
        f"--header={head}",
        f"--color=prompt:{accent}:bold,pointer:{accent},hl:{accent}:bold,hl+:{accent}:bold,"
        f"header:{muted},info:{muted},border:{muted},separator:{muted},scrollbar:{muted},"
        f"preview-border:{muted},label:{muted}",
        # side by side once the preview pane gets 60 columns (a terminal of ~110), stacked below that
        "--preview-window=right,55%,border-left,wrap,<60(down,60%,border-top,wrap)",
        f"--preview={ME} --preview {{1}}",
        "--track",
        "--id-nth=1",
        f"--bind=start:{reload}",
        "--bind=ctrl-s:change-nth(..|1)+transform-prompt("
        "[ \"$FZF_NTH\" = .. ] && printf 'timers all › ' || printf 'timers › ')",
        f"--bind=enter:execute-silent({ME} --run {{1}})+{reload}",
        f"--bind=ctrl-p:execute-silent({ME} --pause {{1}})+{reload}",
        f"--bind=ctrl-t:execute({ME} --timing {{1}})+{reload}",
        # ^g, as in Claude Code's "open in editor"; replaces fzf's spare abort key
        f"--bind=ctrl-g,alt-g:execute({ME} --edit {{1}})+{reload}",
        f"--bind=ctrl-n:execute({ME} --new)+{reload}",
        f"--bind=ctrl-x:execute({ME} --delete {{1}})+{reload}",
    ]
    subprocess.run(fzf, stdin=subprocess.DEVNULL)


ACTIONS = {
    "--run": run_now,
    "--pause": toggle_pause,
    "--timing": edit_timing,
    "--edit": edit_command,
    "--delete": delete,
}

if __name__ == "__main__":
    a = sys.argv[1:]
    if not a:
        tui()
    elif a[0] == "--rows":
        rows()
    elif a[0] == "--preview":
        preview(a[1])
    elif a[0] == "--new":
        new_job()
    elif a[0] in ACTIONS:
        ACTIONS[a[0]](find(a[1]))
    else:
        print(__doc__)

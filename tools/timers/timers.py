#!/usr/bin/env -S uv run --script
# /// script
# requires-python = ">=3.13"
# dependencies = []
# ///
"""timers: view, edit, pause, run and delete your own scheduled jobs (launchd agents + crontab).

  timers          the TUI (fzf): type to filter, preview above
                  enter run now · ^p pause/resume · ^t edit timing · ^e edit command/prompt
                  ^enter edit command/prompt in a GUI editor (zed); saving and closing applies it
                  ^n new job · ^x delete · ^r refresh · esc or ^c quit
                  ^o open log in a pager · ^y copy a debug prompt (job + log tail) to the clipboard

Only bespoke jobs are listed: LaunchAgents with a schedule (StartCalendarInterval,
StartInterval, WatchPaths) minus vendor prefixes, plus crontab lines. Timings are typed
in plain words and rewritten by `llm`; list names are predicted by `llm` and cached.
New jobs are written to ~/Library/LaunchAgents, or to $TIMERS_AGENTS_DIR (say, a dotfiles
repo) and symlinked in; $TIMERS_LABEL_PREFIX prefixes their labels (default `local.`).
$TIMERS_GUI_EDITOR is the ^enter editor and must block until the file is closed
(default `zed --wait`).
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
DIM, RED, GRN, YEL, OFF = "\033[2m", "\033[31m", "\033[32m", "\033[33m", "\033[0m"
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


def labels(jobs):
    """Short names per job, cached by label+command; missing ones fetched in one llm call."""
    try:
        cache = json.loads(CACHE.read_text())
    except Exception:
        cache = {}
    missing = [j for j in jobs if cache_key(j) not in cache]
    if missing and shutil.which("llm"):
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
    return {j["id"]: cache.get(cache_key(j), j["label"]) for j in jobs}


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


def terminal_editor():
    return os.environ.get("VISUAL") or os.environ.get("EDITOR") or "vi"


def gui_editor():
    """A GUI editor that blocks until the file's tab is closed, so the edit can be read back."""
    if os.environ.get("TIMERS_GUI_EDITOR"):
        return os.environ["TIMERS_GUI_EDITOR"]
    return "zed --wait" if shutil.which("zed") else terminal_editor()


def edit_text(text, suffix=".txt", editor=None):
    with tempfile.NamedTemporaryFile("w", suffix=suffix, delete=False) as f:
        f.write(text)
    editor = editor or terminal_editor()
    subprocess.run(shlex.split(editor) + [f.name])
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


def edit_command(j, editor=None):
    kind, cmd = kind_and_command(j)
    new = edit_text(cmd + ("\n" if kind == "command" else ""), ".md" if kind == "claude prompt" else ".sh", editor)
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


def rows():
    jobs = all_jobs()
    names = labels(jobs)
    for j in jobs:
        if j["paused"]:
            mark = f"{YEL}◌{OFF}"
        elif j["status"] not in (None, "0"):
            mark = f"{RED}✗{OFF}"
        else:
            mark = f"{GRN}●{OFF}"
        t = last_run(j)
        when = ago(time.time() - t) if t else ""
        print(f"{j['id']}\t{mark} {names[j['id']]:<32} {DIM}{when:<10} {human_schedule(j)}{OFF}")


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


def open_log(j):
    paths = [p for p in log_paths(j) if Path(p).exists()]
    if not paths:
        ask(f"No log file for {j['label']}  (enter to go back)")
        return
    if shutil.which("bat"):
        subprocess.run(["bat", "--paging=always", "--pager", "less -R +G", *paths])
    else:
        subprocess.run(["less", "-R", "+G", *paths])


def copy_prompt(j):
    kind, cmd = kind_and_command(j)
    exit_ = j["status"] if j["status"] not in (None, "0") else "0 / unknown"
    cwd = j["plist"].get("WorkingDirectory", "~") if j["src"] == "launchd" else "~"
    logs = (
        "\n\n".join(f"### {p}\n```\n{tail(p, 150) or '(empty or missing)'}\n```" for p in log_paths(j))
        or "(no log configured)"
    )
    text = f"""This scheduled job on my Mac is failing or misbehaving. Find the cause from the log and propose a fix.

- job: {j["label"]} ({j["src"]}, {j.get("path") or "crontab"})
- schedule: {human_schedule(j)}
- state: {"paused" if j["paused"] else "active"}, last exit status {exit_}
- working directory: {cwd}
- kind: {kind}

## {"Prompt" if kind == "claude prompt" else "Command"}
```
{cmd}
```

## Log (last 150 lines; logs are appended, so earlier runs may show too)
{logs}
"""
    subprocess.run(["pbcopy"], input=re.sub(r"\x1b\[[0-9;]*[A-Za-z]", "", text), text=True)


def preview(job_id):
    j = find(job_id)
    kind, cmd = kind_and_command(j)
    state = "paused" if j["paused"] else "running now" if j.get("running") else "scheduled"
    if j["status"] not in (None, "0"):
        state += f"  {RED}last exit {j['status']}{OFF}"
    print(f"{j['label']}\n{DIM}{j.get('path') or 'crontab'}{OFF}\n")
    print(f"state     {state}\nwhen      {human_schedule(j)}\nkind      {kind}")
    t = last_run(j)
    if t:
        print(f"last run  {time.strftime('%Y-%m-%d %H:%M', time.localtime(t))}  {DIM}({ago(time.time() - t)}){OFF}")
    if j["src"] == "launchd":
        d = j["plist"]
        raw = {k: d[k] for k in ("StartInterval", "StartCalendarInterval", "WatchPaths") if k in d}
        print(f"{DIM}raw       {json.dumps(raw)}{OFF}")
        if "WorkingDirectory" in d:
            print(f"cwd       {d['WorkingDirectory']}")
        args = d.get("ProgramArguments", [])
        i = claude_prompt_index(args)
        if i is not None and args[i + 1 :]:
            print(f"flags     {shlex.join(args[i + 1 :])}")
    md = kind == "claude prompt"
    for p in log_paths(j):
        t = tail(p, 40)
        if t:  # a claude job's log is its responses, so render it as markdown
            print(f"\n{YEL}── {p} ──{OFF}\n{highlight(t, 'md') if md else DIM + t + OFF}")
    print(f"\n{YEL}── {'prompt' if md else 'command'} ──{OFF}\n{highlight(cmd, 'md' if md else 'sh')}")


def tui():
    head = (
        "enter run · ^p pause · ^t timing · ^e command · ^enter command in zed"
        " · ^n new · ^x delete · ^o log · ^y copy prompt · ^r refresh"
    )
    reload = f"reload({ME} --rows)+refresh-preview"
    fzf = [
        "fzf",
        "--ansi",
        "-d",
        "\t",
        "--with-nth",
        "2",
        "--header",
        head,
        "--track",
        "--id-nth",
        "1",
        "--preview",
        f"{ME} --preview {{1}}",
        "--preview-window",
        "up,65%,wrap",
        "--bind",
        f"start:{reload}",
        "--bind",
        f"enter:execute-silent({ME} --run {{1}})+{reload}",
        "--bind",
        f"ctrl-p:execute-silent({ME} --pause {{1}})+{reload}",
        "--bind",
        f"ctrl-t:execute({ME} --timing {{1}})+{reload}",
        "--bind",
        f"ctrl-e:execute({ME} --edit {{1}})+{reload}",
        # iTerm2 sends ctrl-return as ESC CR (see the rig's iterm-profiles), which fzf reads as alt-enter.
        "--bind",
        f"alt-enter:execute({ME} --edit-gui {{1}})+{reload}",
        "--bind",
        f"ctrl-n:execute({ME} --new)+{reload}",
        "--bind",
        f"ctrl-x:execute({ME} --delete {{1}})+{reload}",
        "--bind",
        f"ctrl-o:execute({ME} --log {{1}})",
        "--bind",
        f"ctrl-y:execute-silent({ME} --copy {{1}})+bell",
        "--bind",
        f"ctrl-r:{reload}",
    ]
    subprocess.run(fzf, stdin=subprocess.DEVNULL)


ACTIONS = {
    "--run": run_now,
    "--pause": toggle_pause,
    "--timing": edit_timing,
    "--edit": edit_command,
    "--edit-gui": lambda j: edit_command(j, gui_editor()),
    "--delete": delete,
    "--log": open_log,
    "--copy": copy_prompt,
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

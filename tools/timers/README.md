<img src="icons/icon.png" align="left" width="128" hspace="16" alt="timers icon">

<h3>timers</h3>

<p>
  <sub>EVERY SCHEDULED JOB, ONE LIST</sub>
  <br>
  <strong>Your own launchd agents and crontab lines in one list: run, pause, retime in plain words, edit, add or delete them.</strong>
  <br>
  <br>
  <img src="https://img.shields.io/badge/install-brew%20HEAD-8EDE3D?style=flat-square&amp;labelColor=16211B" alt="Installs with brew from HEAD">
  <a href="src/main.ts">
    <img src="https://img.shields.io/badge/bun-TypeScript-1AB172?style=flat-square&amp;labelColor=16211B" alt="TypeScript on Bun">
  </a>
  <img src="https://img.shields.io/badge/runs%20on-macOS-8EDE3D?style=flat-square&amp;labelColor=16211B" alt="Runs on macOS">
</p>

<br clear="left">

- [What it does](#what-it-does)
- [Install](#install)
- [Usage](#usage)
- [Configuration](#configuration)
- [Development](#development)

## What it does

TypeScript on Bun, built on the repo's shared [`tui-kit`](../tui-kit) (OpenTUI), so it looks and
behaves like the other tools here.

- **Only your jobs.** LaunchAgents in `~/Library/LaunchAgents` with a schedule
  (`StartCalendarInterval`, `StartInterval`, `WatchPaths`), minus vendor prefixes, plus crontab
  lines.
- **Readable names**: `llm` names each job in a few words once; the names are cached.
- **Timings in plain words**: "weekdays at 8am" is rewritten by `llm` into launchd and cron form,
  read back, and applied only when you confirm.
- **Pause is real**: a launchd job is booted out and disabled, a cron line commented out.
- **Edit beside the log**: `^e` opens the command or prompt in zed and the log in a second window.
- **New jobs** are a `claude -p` prompt or a shell command, written as a LaunchAgent and loaded.

## Install

```sh
brew tap morris-frank/rig https://github.com/morris-frank/rig
brew install --HEAD morris-frank/rig/timers
llm keys set openai          # or any llm plugin and key
```

Or in a Brewfile:

```ruby
tap "morris-frank/rig", "https://github.com/morris-frank/rig"
brew "morris-frank/rig/timers", args: ["HEAD"]
```

Upgrade with `brew upgrade --fetch-HEAD timers`. `llm` needs a working default model
(`llm models default`) and its key; without one the list falls back to labels and retiming fails.

## Usage

```sh
timers                  # the list, with the job card beside it
timers --rows           # every job as TSV: id, then the list line
timers --preview ID     # one job's card
timers --run ID         # run now          timers --pause ID    pause / resume
timers --timing ID      # retime           timers --edit ID     edit the command or prompt
timers --delete ID      # delete (asks; -y skips the question, and is needed without a terminal)
timers --new            # add a job
```

IDs are the first column of `--rows` (`launchd:<label>`, `cron:<line index>`). The list starts with
the filter focused: type to filter, `esc` for keys mode, where the plain letters work.

| Key | Action |
|---|---|
| `enter` | run now |
| `^e`, `e` | edit the command or prompt in zed; saving and closing the tab applies it. The log opens in a second window, for reading (`^g`, `alt-g` still work) |
| `^t`, `t` | change the timing, in plain words |
| `^p`, `space` | pause / resume (`space` only in keys mode; in the filter it types a space) |
| `^n`, `n` | new job |
| `^x`, `d` | delete, after a y/N question (the plist goes to the Trash) |
| `^r`, `r` | refresh |
| `esc` | clear the filter, then keys mode; never quits |
| `?` | every key (keys mode) |
| `q`, `^c` | quit (`q` in keys mode) |

## Configuration

| Variable | Default | Consumed by |
|---|---|---|
| `TIMERS_AGENTS_DIR` | `~/Library/LaunchAgents` | where new jobs' plists are written; anywhere else (a dotfiles repo) is symlinked into `~/Library/LaunchAgents` |
| `TIMERS_LABEL_PREFIX` | `local.` | the label of a new job, before its slug |
| `VISUAL`, `EDITOR` | `vi` | the editor when zed is not installed (no log window then) |

## Development

Needs mise; `mise install` brings bun, prek and gitleaks, installs the workspace and the hooks;
push runs `bun test`. Tests live in `test/` and never touch the real `~/Library/LaunchAgents`, the
crontab or launchctl.
`mise run check` is the definition of done and what CI runs. [`AGENTS.md`](AGENTS.md) is the
working agreement.

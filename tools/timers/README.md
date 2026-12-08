<img src="icons/icon.png" align="left" width="128" hspace="16" alt="timers icon">

<h3>timers</h3>

<p>
  <sub>EVERY SCHEDULED JOB, ONE LIST</sub>
  <br>
  <strong>Your own launchd agents and crontab lines in one fzf list: run, pause, retime in plain words, edit, add or delete them.</strong>
  <br>
  <br>
  <img src="https://img.shields.io/badge/install-brew%20HEAD-8EDE3D?style=flat-square&amp;labelColor=16211B" alt="Installs with brew from HEAD">
  <a href="timers.py">
    <img src="https://img.shields.io/badge/python-3.13-1AB172?style=flat-square&amp;labelColor=16211B" alt="Python 3.13">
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

One PEP 723 script, run by `uv`, standard library only.

- **Only your jobs.** LaunchAgents in `~/Library/LaunchAgents` with a schedule
  (`StartCalendarInterval`, `StartInterval`, `WatchPaths`), minus vendor prefixes, plus crontab
  lines.
- **Readable names**: `llm` names each job in a few words once; the names are cached.
- **Timings in plain words**: "weekdays at 8am" is rewritten by `llm` into launchd and cron form,
  read back, and applied only when you confirm.
- **Pause is real**: a launchd job is booted out and disabled, a cron line commented out.
- **Debugging help**: open the log in a pager, or copy a prompt with the job, its command and the
  log tail to the clipboard for an agent.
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
timers
```

| Key | Action |
|---|---|
| `enter` | run now |
| `^p` | pause / resume |
| `^t` | change the timing, in plain words |
| `^e` | edit the command or prompt in `$EDITOR` |
| `^enter` (`alt-enter`) | edit it in a GUI editor (`zed --wait`); saving and closing the tab applies it |
| `^n` | new job |
| `^x` | delete (the plist goes to the Trash) |
| `^o` | open the log in a pager |
| `^y` | copy a debug prompt to the clipboard |
| `^r` | refresh |
| `esc`, `^c` | quit |

## Configuration

| Variable | Default | Consumed by |
|---|---|---|
| `TIMERS_AGENTS_DIR` | `~/Library/LaunchAgents` | where new jobs' plists are written; anywhere else (a dotfiles repo) is symlinked into `~/Library/LaunchAgents` |
| `TIMERS_LABEL_PREFIX` | `local.` | the label of a new job, before its slug |
| `TIMERS_GUI_EDITOR` | `zed --wait` | the `^enter` editor; it must block until the file is closed |

`^enter` reaches fzf only if the terminal sends it as something other than a bare CR. fzf reads
`ESC CR` as `alt-enter`, which is what the binding listens on; in iTerm2, map ctrl-return to
"Send Hex Code" `0x1b 0x0d`.

## Development

Needs mise; `mise install` brings uv, ruff, prek and gitleaks and installs the hooks; push runs `tests/`.
`mise run check` is the definition of done and what CI runs. [`AGENTS.md`](AGENTS.md) is the
working agreement.

---
name: integrate-script
description: Integrate, add, or refactor a shell or Python script into the local repository. Use when the user asks to add a new script, integrate an existing script, or refactor a command-line tool to match repository conventions.
---

# Integrating Scripts into the Local Repository

This skill guides the integration of new or existing scripts (Shell or Python) into the local repository, ensuring they conform to the repository's naming conventions, shared libraries, and coding style.

## Instructions

Follow these steps when integrating, adding, or refactoring a script:

### 1. Naming Convention
Adapt the script name to the `system-SUBCOMMAND` scheme (mirroring git subcommands), even if the "system" itself is not a command on the `PATH` (e.g., `notion-icon`, `git-go`, `ffmpeg-mobile-xsmall`).
- **If the name is unclear**: Propose 2-3 naming options using the `AskQuestion` tool (or conversationally) and let the user choose.

### 2. Shared Libraries
Analyze the script for potential simplification by using functions from the repository's shared libraries instead of writing custom logging, spinners, confirmations, or error handling.

#### Shell Scripts (`_cli-common.sh`)
Source the shared shell library at the top of the script:
```bash
resolve_script_dir() {
  local source="${BASH_SOURCE[0]:-$0}"
  while [[ -L "$source" ]]; do
    local dir
    dir="$(cd "$(dirname "$source")" && pwd)"
    source="$(readlink "$source")"
    [[ "$source" == /* ]] || source="$dir/$source"
  done
  cd "$(dirname "$source")" && pwd
}

_BIN="$(resolve_script_dir)"
# shellcheck source=_cli-common.sh
source "$_BIN/_cli-common.sh"
```
Available functions in `_cli-common.sh`:
- `say "message"`: Print message to stderr.
- `die "error message"`: Print error message with a red cross and exit with status 1.
- `warn "warning message"`: Print warning with a yellow exclamation mark.
- `ok "success message"`: Print success with a green checkmark.
- `skip "skipped message"`: Print skipped message with a dim dash.
- `spin $pid "label"`: Show a spinner while process `$pid` runs.
- `confirm "Prompt text"`: Prompt for confirmation (Y/n). Returns 0 on yes, 1 on no.
- `confirm_yes "$yes_flag"`: If `$yes_flag` is true, return 0; otherwise prompt to proceed and exit on cancellation.
- `require_cmd cmd1 cmd2`: Die if any listed command is missing from `PATH`.
- `require_git_repo`: Die if not in a git repository.
- `run_quiet "title" cmd args...`: Run command with a spinner, showing output only on failure.
- `push_if_remote [confirm_push]`: Offer to push if a remote exists.

#### Python Scripts (`_cli_ui.py`)
Import the shared Python library:
```python
import _cli_ui as ui
from _cli_ui import C  # Colors: C.b (bold), C.d (dim), C.g (green), C.y (yellow), C.r (red), C.x (reset)
```
Available functions in `_cli_ui.py`:
- `ui.say("message")`: Print to stderr.
- `ui.die("error message", code=1)`: Print error with a red cross and exit.
- `ui.ok("success message")`: Print success with a green checkmark.
- `ui.spin("label")`: Context manager to run a spinner during a block of code.

### 3. Coding Style & Structure
Align the script's structure with existing files in the repository:
- **No docstrings**: Do not use docstrings in Python or Shell scripts.
- **Short explainers**: Use only short, direct comments to explain non-obvious intent.
- **Top of file**: Start with a shebang, followed immediately by a 1-line description of the script's purpose:
  ```bash
  #!/usr/bin/env bash
  # git-go — Initialize or commit depending on git status
  ```
- **Standard usage section**: Implement a `usage()` function that prints usage details and exits.
- **Bash+Zsh cross-compatibility**:
  - Use `[[ ... ]]` instead of `[ ... ]` for conditions.
  - Ensure compatibility with both bash and zsh shells.

---

## Examples

### Shell Script Example (`system-subcommand` style)

```bash
#!/usr/bin/env bash
# system-subcommand — short 1-line description of the script
set -euo pipefail

resolve_script_dir() {
  local source="${BASH_SOURCE[0]:-$0}"
  while [[ -L "$source" ]]; do
    local dir
    dir="$(cd "$(dirname "$source")" && pwd)"
    source="$(readlink "$source")"
    [[ "$source" == /* ]] || source="$dir/$source"
  done
  cd "$(dirname "$source")" && pwd
}

_BIN="$(resolve_script_dir)"
# shellcheck source=_cli-common.sh
source "$_BIN/_cli-common.sh"

yes=false

usage() {
  say "Usage: system-subcommand [-y] [-h]"
  say "  -y  skip confirmation prompt"
  say "  -h  show this help"
  exit "${1:-0}"
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    -y|--yes) yes=true ;;
    -h|--help) usage 0 ;;
    *) die "unknown option: $1" ;;
  esac
  shift
done

require_cmd some-dependency

# Plan step
say "${C_b}Plan:${C_x} run subcommand"
confirm_yes "$yes"

# Execute step
run_quiet "running subcommand" some-dependency --arg
ok "subcommand completed successfully"
```

### Python Script Example (`system-subcommand` style)

```python
#!/usr/bin/env python3
# system-subcommand — short 1-line description of the script
import argparse
import _cli_ui as ui
from _cli_ui import C

def parse_args():
    p = argparse.ArgumentParser()
    p.add_argument("-y", "--yes", action="store_true")
    return p.parse_args()

def main():
    args = parse_args()
    
    ui.say(f"{C.b}Plan:{C.x} execute python task")
    if not args.yes:
        # Prompt or handle confirmation if needed
        pass
        
    with ui.spin("processing task"):
        # Perform work here
        pass
        
    ui.ok("task completed")

if __name__ == "__main__":
    main()
```

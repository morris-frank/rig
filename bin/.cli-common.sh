# Shared helpers for ~/.local/bin bash scripts.
# shellcheck shell=bash

CLI_COMMON_DIR="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
CLI_THEME_FILE=${CLI_THEME_FILE:-"$CLI_COMMON_DIR/.cli-theme.env"}
if [[ -f "$CLI_THEME_FILE" ]]; then
  set -a
  # shellcheck source=.cli-theme.env
  source "$CLI_THEME_FILE"
  set +a
fi

GUM_BIN=${GUM_BIN:-$(command -v gum 2>/dev/null || true)}
TUI_KEYWORD=${TUI_KEYWORD:-Maurice}

cli_can_gum() {
  [[ -n "${GUM_BIN:-}" && -x "${GUM_BIN:-}" && -t 2 ]]
}

cli_gum_theme() {
  export GUM_STYLE_FOREGROUND=${GUM_STYLE_FOREGROUND:-$CLI_COLOR_STRONG}
  export GUM_CONFIRM_PROMPT_FOREGROUND=${GUM_CONFIRM_PROMPT_FOREGROUND:-$CLI_COLOR_ACCENT}
  export GUM_CONFIRM_SELECTED_FOREGROUND=${GUM_CONFIRM_SELECTED_FOREGROUND:-$CLI_COLOR_ON_FILL}
  export GUM_CONFIRM_SELECTED_BACKGROUND=${GUM_CONFIRM_SELECTED_BACKGROUND:-$CLI_COLOR_FILL}
  export GUM_CONFIRM_UNSELECTED_FOREGROUND=${GUM_CONFIRM_UNSELECTED_FOREGROUND:-$CLI_COLOR_STRONG}
  export GUM_CONFIRM_UNSELECTED_BACKGROUND=${GUM_CONFIRM_UNSELECTED_BACKGROUND:-$CLI_COLOR_TRACK}
  export GUM_CONFIRM_SHOW_HELP=${GUM_CONFIRM_SHOW_HELP:-false}
  export GUM_CHOOSE_CURSOR="${GUM_CHOOSE_CURSOR_SYMBOL:->} "
  export GUM_CHOOSE_CURSOR_PREFIX="${GUM_CHOOSE_CURSOR_SYMBOL:->} "
  export GUM_CHOOSE_SELECTED_PREFIX="${GUM_CHOOSE_SELECTED_SYMBOL:-+} "
  export GUM_CHOOSE_UNSELECTED_PREFIX="${GUM_CHOOSE_UNSELECTED_SYMBOL:--} "
  export GUM_CHOOSE_CURSOR_FOREGROUND=${GUM_CHOOSE_CURSOR_FOREGROUND:-$CLI_COLOR_ACCENT}
  export GUM_CHOOSE_SELECTED_FOREGROUND=${GUM_CHOOSE_SELECTED_FOREGROUND:-$CLI_COLOR_ACCENT}
  export GUM_CHOOSE_HEADER_FOREGROUND=${GUM_CHOOSE_HEADER_FOREGROUND:-$CLI_COLOR_STRONG}
  export GUM_CHOOSE_SHOW_HELP=${GUM_CHOOSE_SHOW_HELP:-false}
  export GUM_SPIN_SPINNER=${GUM_SPIN_SPINNER:-minidot}
  export GUM_SPIN_SPINNER_FOREGROUND=${GUM_SPIN_SPINNER_FOREGROUND:-$CLI_COLOR_WORKING}
  export GUM_SPIN_TITLE_FOREGROUND=${GUM_SPIN_TITLE_FOREGROUND:-$CLI_COLOR_STRONG}
  export GUM_LOG_LEVEL_FOREGROUND=${GUM_LOG_LEVEL_FOREGROUND:-$CLI_COLOR_ACCENT}
  export GUM_LOG_PREFIX_FOREGROUND=${GUM_LOG_PREFIX_FOREGROUND:-$CLI_COLOR_ACCENT}
  export GUM_LOG_MESSAGE_FOREGROUND=${GUM_LOG_MESSAGE_FOREGROUND:-$CLI_COLOR_STRONG}
  export GUM_LOG_SEPARATOR_FOREGROUND=${GUM_LOG_SEPARATOR_FOREGROUND:-$CLI_COLOR_ELAPSED}
}

cli_gum() {
  [[ -n "${GUM_BIN:-}" && -x "${GUM_BIN:-}" ]] || die "gum is required on PATH for these CLIs"
  cli_gum_theme
  "$GUM_BIN" "$@"
}

style_text() {
  local kind=${1:-plain} text=${2:-}
  if cli_can_gum; then
    case "$kind" in
      strong) cli_gum style --bold --foreground "$CLI_COLOR_STRONG" -- "$text" ;;
      faint) cli_gum style --foreground "$CLI_COLOR_FAINT" -- "$text" ;;
      success) cli_gum style --bold --foreground "$CLI_COLOR_SUCCESS" -- "$text" ;;
      warning) cli_gum style --bold --foreground "$CLI_COLOR_WARNING" -- "$text" ;;
      danger) cli_gum style --bold --foreground "$CLI_COLOR_DANGER" -- "$text" ;;
      info) cli_gum style --foreground "$CLI_COLOR_INFO" -- "$text" ;;
      accent) cli_gum style --bold --foreground "$CLI_COLOR_ACCENT" -- "$text" ;;
      *) printf '%s' "$text" ;;
    esac
  else
    printf '%s' "$text"
  fi
}

log_message() {
  local level=${1:-info} prefix=${2:-} text=${3:-}
  if cli_can_gum; then
    cli_gum log --level "$level" --prefix "$prefix" "$text" >&2
  else
    if [[ -n "$prefix" ]]; then
      printf '%s %s\n' "$prefix" "$text" >&2
    else
      printf '%s\n' "$text" >&2
    fi
  fi
}

die() {
  log_message error "ERR" "$*"
  exit 1
}
say() { printf '%s\n' "$*" >&2; }
warn() {
  if cli_can_gum; then
    cli_gum log --level warn "$*" >&2
  else
    printf 'WARN %s\n' "$*" >&2
  fi
}
ok() { log_message info "OK" "$*"; }
skip() { log_message info "SKIP" "$*"; }

say_quiet() {
  [[ "${quiet:-false}" == true ]] && return 0
  say "$@"
}

tui_terminal_width() {
  if [[ -n "${COLUMNS:-}" && "${COLUMNS:-0}" -gt 0 ]]; then
    printf '%s' "$COLUMNS"
    return 0
  fi
  if [[ -t 2 ]]; then
    tput cols 2>/dev/null || printf '120'
  else
    printf '120'
  fi
}

cli_query_terminal_background() {
  # Ask the terminal for its background colour via OSC 11; echo light|dark.
  # Restores tty state, uses a short timeout, and defaults to dark on any failure.
  [[ -t 2 && -r /dev/tty ]] || {
    printf 'dark'
    return 0
  }
  command -v stty >/dev/null 2>&1 || {
    printf 'dark'
    return 0
  }

  local saved reply
  saved=$(stty -g </dev/tty 2>/dev/null) || {
    printf 'dark'
    return 0
  }
  stty raw -echo min 0 time 2 </dev/tty 2>/dev/null || {
    printf 'dark'
    return 0
  }
  printf '\033]11;?\033\\' >/dev/tty
  reply=$(dd if=/dev/tty bs=64 count=1 2>/dev/null || true)
  stty "$saved" </dev/tty 2>/dev/null || true

  if [[ "$reply" =~ rgb:([0-9a-fA-F]{2})[0-9a-fA-F]*/([0-9a-fA-F]{2})[0-9a-fA-F]*/([0-9a-fA-F]{2}) ]]; then
    local r=$((16#${BASH_REMATCH[1]})) g=$((16#${BASH_REMATCH[2]})) b=$((16#${BASH_REMATCH[3]}))
    (((r * 299 + g * 587 + b * 114) / 1000 > 127)) && {
      printf 'light'
      return 0
    }
  fi
  printf 'dark'
}

cli_terminal_background() {
  # Echo "light" or "dark" for the active terminal, cached per process.
  # Override with CLI_THEME / MAURICE_THEME; else read COLORFGBG; else query
  # the terminal via OSC 11; else default to dark.
  if [[ -n "${CLI_TERMINAL_BACKGROUND:-}" ]]; then
    printf '%s' "$CLI_TERMINAL_BACKGROUND"
    return 0
  fi

  local theme=${CLI_THEME:-${MAURICE_THEME:-}} bg=dark
  case "$theme" in
    light | dark) bg=$theme ;;
    *)
      if [[ -n "${COLORFGBG:-}" ]]; then
        local idx=${COLORFGBG##*;}
        if [[ "$idx" =~ ^[0-9]+$ ]] && ((idx == 7 || idx >= 9)); then
          bg=light
        fi
      else
        bg=$(cli_query_terminal_background)
      fi
      ;;
  esac

  CLI_TERMINAL_BACKGROUND=$bg
  export CLI_TERMINAL_BACKGROUND
  printf '%s' "$bg"
}

# Resolve each CLI_COLOR_<ROLE> from its CLI_LIGHT_/CLI_DARK_ pair in
# .cli-theme.env, unless already set. Exporting the background spares child
# CLIs (ui.py) a second terminal query.
CLI_TERMINAL_BACKGROUND=$(cli_terminal_background)
export CLI_TERMINAL_BACKGROUND
cli_theme_appearance=DARK
[[ "$CLI_TERMINAL_BACKGROUND" == light ]] && cli_theme_appearance=LIGHT
for cli_theme_role in STRONG FAINT SUCCESS WARNING DANGER INFO ACCENT PROGRESS WORKING ELAPSED FILL ON_FILL TRACK; do
  cli_theme_var="CLI_COLOR_$cli_theme_role"
  cli_theme_src="CLI_${cli_theme_appearance}_$cli_theme_role"
  [[ -n "${!cli_theme_var:-}" ]] || printf -v "$cli_theme_var" '%s' "${!cli_theme_src:-}"
done
unset cli_theme_appearance cli_theme_role cli_theme_var cli_theme_src

tui_trim_plain() {
  local text=${1:-} width=${2:-0}
  local ellipsis='...'
  ((width <= 0)) && return 0
  if ((${#text} <= width)); then
    printf '%s' "$text"
  elif ((width <= ${#ellipsis})); then
    printf '%s' "${text:0:width}"
  else
    printf '%s' "${text:0:$((width - ${#ellipsis}))}$ellipsis"
  fi
}

tui_pad_plain() {
  local text=${1:-} width=${2:-0} align=${3:-left}
  local trimmed pad_len
  trimmed=$(tui_trim_plain "$text" "$width")
  pad_len=$((width - ${#trimmed}))
  ((pad_len < 0)) && pad_len=0

  case "$align" in
    right)
      printf '%*s%s' "$pad_len" '' "$trimmed"
      ;;
    center)
      local left_pad=$((pad_len / 2))
      local right_pad=$((pad_len - left_pad))
      printf '%*s%s%*s' "$left_pad" '' "$trimmed" "$right_pad" ''
      ;;
    *)
      printf '%s%*s' "$trimmed" "$pad_len" ''
      ;;
  esac
}

tui_colorize_field() {
  local kind=${1:-plain} text=${2:-}
  if ! cli_can_gum; then
    printf '%s' "$text"
    return 0
  fi

  case "$kind" in
    lead)
      cli_gum style --bold --foreground "$CLI_COLOR_ACCENT" -- "✦ $text"
      ;;
    stage)
      cli_gum style --foreground "$CLI_COLOR_STRONG" -- "$text"
      ;;
    progress)
      cli_gum style --foreground "$CLI_COLOR_PROGRESS" -- "$text"
      ;;
    status-working)
      cli_gum style --foreground "$CLI_COLOR_WORKING" -- "$text"
      ;;
    status-waiting)
      cli_gum style --foreground "$CLI_COLOR_ACCENT" -- "$text"
      ;;
    detail)
      cli_gum style --foreground "$CLI_COLOR_FAINT" -- "$text"
      ;;
    elapsed)
      cli_gum style --foreground "$CLI_COLOR_ELAPSED" -- "$text"
      ;;
    *)
      printf '%s' "$text"
      ;;
  esac
}

build_log_line() {
  local tick=0 stage= detail= waiting_on_llm=false elapsed_seconds= current= total=
  local status=working width sep_count remaining
  local lead_width stage_width progress_width status_width detail_width elapsed_width
  local lead_plain stage_plain progress_plain status_plain detail_plain elapsed_plain
  local lead_col stage_col progress_col status_col detail_col elapsed_col
  local rendered parts=()

  while [[ $# -gt 0 ]]; do
    case "$1" in
      --tick)
        tick=$2
        shift 2
        ;;
      --stage)
        stage=$2
        shift 2
        ;;
      --detail)
        detail=$2
        shift 2
        ;;
      --waiting-on-llm)
        waiting_on_llm=$2
        shift 2
        ;;
      --elapsed-seconds)
        elapsed_seconds=$2
        shift 2
        ;;
      --current)
        current=$2
        shift 2
        ;;
      --total)
        total=$2
        shift 2
        ;;
      *) die "unknown build_log_line arg: $1" ;;
    esac
  done

  if $waiting_on_llm; then
    status="waiting for LLM"
  fi

  width=$(tui_terminal_width)
  ((width < 64)) && width=64

  lead_plain="$TUI_KEYWORD"
  stage_plain=
  progress_plain=
  detail_plain=$detail
  elapsed_plain=

  [[ -n "$stage" ]] && stage_plain="stage=$stage"
  [[ -n "$current" && -n "$total" ]] && progress_plain="[$current/$total]"
  [[ -n "$elapsed_seconds" ]] && elapsed_plain="(${elapsed_seconds}s)"

  sep_count=5
  lead_width=14
  stage_width=10
  progress_width=7
  status_width=10
  detail_width=12
  elapsed_width=6

  remaining=$((width - sep_count - lead_width - stage_width - progress_width - status_width - detail_width - elapsed_width))

  if ((remaining > 0)); then
    local add

    add=$((24 - lead_width))
    ((add > remaining)) && add=$remaining
    lead_width=$((lead_width + add))
    remaining=$((remaining - add))

    add=$((16 - stage_width))
    ((add > remaining)) && add=$remaining
    stage_width=$((stage_width + add))
    remaining=$((remaining - add))

    add=$((10 - progress_width))
    ((add > remaining)) && add=$remaining
    progress_width=$((progress_width + add))
    remaining=$((remaining - add))

    add=$((18 - status_width))
    ((add > remaining)) && add=$remaining
    status_width=$((status_width + add))
    remaining=$((remaining - add))

    add=$((8 - elapsed_width))
    ((add > remaining)) && add=$remaining
    elapsed_width=$((elapsed_width + add))
    remaining=$((remaining - add))

    detail_width=$((detail_width + remaining))
  fi

  lead_col=$(tui_pad_plain "$lead_plain" "$lead_width" left)
  stage_col=$(tui_pad_plain "$stage_plain" "$stage_width" left)
  progress_col=$(tui_pad_plain "$progress_plain" "$progress_width" right)
  detail_col=$(tui_pad_plain "$detail_plain" "$detail_width" left)
  status_col=$(tui_pad_plain "$status" "$status_width" left)
  elapsed_col=$(tui_pad_plain "$elapsed_plain" "$elapsed_width" right)

  parts+=("$(tui_colorize_field lead "$lead_col")")
  parts+=("$(tui_colorize_field stage "$stage_col")")
  parts+=("$(tui_colorize_field progress "$progress_col")")
  if $waiting_on_llm; then
    parts+=("$(tui_colorize_field status-waiting "$status_col")")
  else
    parts+=("$(tui_colorize_field status-working "$status_col")")
  fi
  parts+=("$(tui_colorize_field detail "$detail_col")")
  parts+=("$(tui_colorize_field elapsed "$elapsed_col")")

  rendered=$(printf '%s %s %s %s %s %s' "${parts[0]}" "${parts[1]}" "${parts[2]}" "${parts[3]}" "${parts[4]}" "${parts[5]}")
  printf '%s' "$rendered"
}

git_progress_state_reset() {
  GIT_PROGRESS_TICK=0
  GIT_PROGRESS_STARTED_AT=$(date +%s)
}

git_progress_log() {
  [[ "${GIT_GO_PROGRESS:-false}" == true ]] || return 0
  local stage=$1 detail=${2:-} waiting=${3:-false} current=${4:-} total=${5:-}
  local elapsed
  elapsed=$(($(date +%s) - ${GIT_PROGRESS_STARTED_AT:-$(date +%s)}))
  if [[ -n "$current" && -n "$total" ]]; then
    say "$(build_log_line --tick "${GIT_PROGRESS_TICK:-0}" --stage "$stage" --detail "$detail" --waiting-on-llm "$waiting" --elapsed-seconds "$elapsed" --current "$current" --total "$total")"
  else
    say "$(build_log_line --tick "${GIT_PROGRESS_TICK:-0}" --stage "$stage" --detail "$detail" --waiting-on-llm "$waiting" --elapsed-seconds "$elapsed")"
  fi
  GIT_PROGRESS_TICK=$((${GIT_PROGRESS_TICK:-0} + 1))
}

confirm() {
  # confirm "Prompt text" — returns 0 on yes, 1 on no/no-tty. Never exits.
  local prompt=${1:-Proceed?}
  [[ -t 0 ]] || return 0
  if cli_can_gum; then
    cli_gum confirm --affirmative "Yes" --negative "No" "$prompt"
    return $?
  fi
  printf '? %s [Y/n] ' "$prompt" >&2
  local ans
  read -r ans </dev/tty || ans=
  [[ "$(printf '%s' "${ans:-Y}" | tr '[:upper:]' '[:lower:]')" != n* ]]
}

confirm_yes() {
  local yes_flag=${1:-false}
  $yes_flag && return 0
  confirm "Proceed?" || {
    skip "cancelled"
    exit 0
  }
}

require_cmd() {
  # require_cmd git jq curl — die if any listed command is missing
  local cmd
  for cmd in "$@"; do
    command -v "$cmd" >/dev/null 2>&1 || die "required command not found: $cmd"
  done
}

load_secret() {
  # load_secret TELEGRAM_BOT_TOKEN — print the value, env first then the secrets
  # file; returns 1 if set in neither. .zshrc sources secrets.zsh for interactive
  # shells only, so cron/launchd/hooks need it read directly. Sourced in a
  # subshell: only the requested value escapes, not all the other exports.
  local var=$1
  if [[ -n "${!var:-}" ]]; then
    printf '%s' "${!var}"
    return 0
  fi
  local file=${CLI_SECRETS_FILE:-$HOME/.config/shell/secrets.zsh}
  [[ -r "$file" ]] || return 1
  local value
  # set +eu because callers run under `set -euo pipefail`, which the subshell
  # inherits and the sourced file was never written to satisfy.
  # shellcheck source=/dev/null
  value=$(set +eu; source "$file" >/dev/null 2>&1; printf '%s' "${!var:-}")
  [[ -n "$value" ]] || return 1
  printf '%s' "$value"
}

require_secret() {
  # require_secret TELEGRAM_BOT_TOKEN "run: telegram-send --setup" — value or die
  local value
  value=$(load_secret "$1") || die "$1 not set${2:+ — $2}"
  printf '%s' "$value"
}

file_size() {
  # Cross-platform file size in bytes (macOS stat -f%z / Linux stat -c%s)
  stat -f%z "$1" 2>/dev/null || stat -c%s "$1"
}

show_git_status_summary() {
  local detail=${1:-working tree summary}
  local branch upstream remote ahead behind staged_count unstaged_count untracked_count
  local staged unstaged untracked branch_line

  branch=$(git rev-parse --abbrev-ref HEAD 2>/dev/null || printf 'HEAD')
  upstream=
  if git rev-parse --verify --quiet @{u} >/dev/null; then
    upstream=$(git rev-parse --abbrev-ref @{u})
  fi
  if git remote get-url origin >/dev/null 2>&1; then
    remote=origin
  else
    remote=$(git remote 2>/dev/null | head -1 || true)
  fi
  ahead=0
  behind=0

  if [[ -n "$upstream" ]]; then
    read -r behind ahead < <(git rev-list --left-right --count "${upstream}...HEAD")
  fi

  branch_line="branch $branch"
  if [[ -n "$upstream" ]]; then
    branch_line+=" tracking $upstream"
    if ((ahead > 0 || behind > 0)); then
      branch_line+=" (ahead $ahead, behind $behind)"
    else
      branch_line+=" (up to date)"
    fi
  elif [[ -n "$remote" ]]; then
    branch_line+=" with remote $remote (no upstream)"
  else
    branch_line+=" with no remote"
  fi

  say "$(build_log_line --tick 0 --stage status --detail "$detail" --waiting-on-llm false --elapsed-seconds 0)"
  say "$(style_text strong "$branch_line")"

  staged=$(git diff --cached --name-only)
  unstaged=$(git diff --name-only --diff-filter=M)
  untracked=$(git ls-files --others --exclude-standard)

  staged_count=$(printf '%s\n' "$staged" | awk 'NF {count++} END {print count+0}')
  unstaged_count=$(printf '%s\n' "$unstaged" | awk 'NF {count++} END {print count+0}')
  untracked_count=$(printf '%s\n' "$untracked" | awk 'NF {count++} END {print count+0}')

  if ((staged_count == 0 && unstaged_count == 0 && untracked_count == 0)); then
    ok "working tree clean"
    return 0
  fi

  say "$(style_text strong "Status:") staged=$staged_count modified=$unstaged_count untracked=$untracked_count"
  local label input path head tail
  for label in Staged Modified Untracked; do
    case "$label" in
      Staged) input=$staged ;;
      Modified) input=$unstaged ;;
      Untracked) input=$untracked ;;
    esac
    [[ -n "$input" ]] || continue
    say "$(style_text strong "$label:")"
    while IFS= read -r path; do
      [[ -n "$path" ]] || continue
      if [[ "$path" == */* ]]; then
        head=${path%/*}/
        tail=${path##*/}
        say "  $(style_text faint "$head")$(style_text strong "$tail")"
      else
        say "  $(style_text strong "$path")"
      fi
    done < <(printf '%s\n' "$input")
  done
}

format_command_line() {
  local arg
  local rendered=()
  for arg in "$@"; do
    printf -v arg '%q' "$arg"
    rendered+=("$arg")
  done
  printf '%s' "${rendered[*]}"
}

show_command_failure() {
  local title=$1 log_path=$2
  shift 2

  GIT_GO_LAST_FAILED_STEP="$title"
  GIT_GO_LAST_FAILED_COMMAND="$(format_command_line "$@")"

  warn "$title failed: $GIT_GO_LAST_FAILED_COMMAND"
  if [[ -s "$log_path" ]]; then
    cat "$log_path" >&2
  else
    warn "$title produced no output"
  fi
}

git_go_error_report() {
  local status=$1 line_no=$2 command=${3:-unknown}
  local root branch

  [[ "$status" == 0 ]] && return 0
  [[ "${GIT_GO_ERROR_REPORTING:-0}" == 1 ]] && exit "$status"
  export GIT_GO_ERROR_REPORTING=1
  trap - ERR

  if [[ -z "${GIT_GO_LAST_FAILED_STEP:-}" ]]; then
    warn "git-go failed with exit $status"
    say "$(style_text strong "Command:") $command"
    say "$(style_text strong "Line:") $line_no"
    say "$(style_text strong "Cwd:") $PWD"
    if git rev-parse --is-inside-work-tree >/dev/null 2>&1; then
      local root branch
      root=$(git rev-parse --show-toplevel 2>/dev/null || true)
      branch=$(git rev-parse --abbrev-ref HEAD 2>/dev/null || true)
      [[ -n "$root" ]] && say "$(style_text strong "Repo:") $root"
      [[ -n "$branch" ]] && say "$(style_text strong "Branch:") $branch"
    fi
  fi

  exit "$status"
}

enable_git_go_error_report() {
  set -E
  trap 'git_go_error_report "$?" "$LINENO" "$BASH_COMMAND"' ERR
}

repo_basename() {
  local root=${1:-.} url path
  if url=$(git -C "$root" remote get-url origin 2>/dev/null); then
    url=${url%.git}
    if [[ "$url" == *:* && "$url" != *://* ]]; then
      path=${url#*:}
    else
      path=${url#*://}
      path=${path#*/}
    fi
    basename "${path##*/}"
  else
    basename "$(cd "$root" && pwd)"
  fi
}

run_quiet() {
  local title=$1
  shift
  if [[ "${verbose:-false}" == true ]]; then
    say "$(style_text faint "→ $title")"
    "$@"
    return
  fi
  local log
  log=$(mktemp "${TMPDIR:-/tmp}/run-quiet.XXXXXX")
  if cli_can_gum; then
    cli_gum spin --title "$title" --show-error -- sh -c 'out=$1; shift; "$@" >"$out" 2>&1' sh "$log" "$@" ||
      {
        show_command_failure "$title" "$log" "$@"
        rm -f "$log"
        return 1
      }
  else
    "$@" >"$log" 2>&1 || {
      show_command_failure "$title" "$log" "$@"
      rm -f "$log"
      return 1
    }
  fi
  rm -f "$log"
}

run_capture_quiet() {
  local title=$1 output_path=$2
  shift 2
  if [[ "${verbose:-false}" == true ]]; then
    say "$(style_text faint "→ $title")"
    "$@" >"$output_path" 2>&1
    return
  fi
  if cli_can_gum; then
    cli_gum spin --title "$title" --show-error -- sh -c 'out=$1; shift; "$@" >"$out" 2>&1' sh "$output_path" "$@" ||
      {
        show_command_failure "$title" "$output_path" "$@"
        return 1
      }
  else
    "$@" >"$output_path" 2>&1 || {
      show_command_failure "$title" "$output_path" "$@"
      return 1
    }
  fi
}

pre_commit_failed_hooks() {
  awk '
    /^- hook id:/ {
      sub(/^- hook id:[[:space:]]*/, "", $0)
      if (!seen[$0]++) hooks[++count] = $0
    }
    END {
      for (i = 1; i <= count; i++) print hooks[i]
    }
  '
}

show_git_commit_failure() {
  local log_path=$1 hooks summary
  hooks=$(pre_commit_failed_hooks <"$log_path" || true)
  if [[ -n "$hooks" ]]; then
    summary=$(printf '%s\n' "$hooks" | paste -sd ', ' -)
    warn "pre-commit failed: $summary"
  fi
}

show_pre_commit_failure() {
  local log_path=$1 title=${2:-pre-commit} command_desc=${3:-pre-commit run}
  GIT_GO_LAST_FAILED_STEP="$title"
  GIT_GO_LAST_FAILED_COMMAND="$command_desc"
  show_git_commit_failure "$log_path"
  if [[ -s "$log_path" ]]; then
    cat "$log_path" >&2
  fi
}

pre_commit_fixup_unstaged_overlap() {
  # pre-commit stashes unstaged changes; hook auto-fixes on the same file roll back on conflict.
  local auto_stage=${1:-false}
  local preserve_staged_only=${2:-false}
  local path overlap=()

  while IFS= read -r -d '' path; do
    git diff --quiet -- "$path" 2>/dev/null || overlap+=("$path")
  done < <(git diff --cached --name-only -z)

  ((${#overlap[@]} == 0)) && return 0

  if $preserve_staged_only; then
    warn "leaving overlapping unstaged changes for the next commit run"
    for path in "${overlap[@]}"; do
      say "  $path"
    done
    return 0
  fi

  if $auto_stage; then
    ok "staging unstaged changes in files being committed"
  else
    warn "unstaged changes overlap with staged files:"
    for path in "${overlap[@]}"; do
      say "  $path"
    done
    confirm "Stage overlapping changes and continue?" || die "pre-commit aborted"
  fi

  for path in "${overlap[@]}"; do
    git add -- "$path"
  done
}

pre_commit_log_has_real_failures() {
  local log_path=$1
  grep -q "Stashed changes conflicted with hook auto-fixes" "$log_path" && return 0
  grep -qE 'Found [0-9]+ diagnostic|^[[:space:]]*error\[' "$log_path" && return 0
  grep -qE '^- exit code:' "$log_path" && return 0
  return 1
}

pre_commit_log_has_hook_fixes() {
  local log_path=$1
  grep -q "files were modified by this hook" "$log_path"
}

run_pre_commit_capture() {
  local title=$1 log_path=$2
  shift 2

  if [[ "${verbose:-false}" == true ]]; then
    say "$(style_text faint "→ $title")"
    "$@" >"$log_path" 2>&1
    return $?
  fi

  if cli_can_gum; then
    cli_gum spin --title "$title" --show-error -- sh -c 'out=$1; shift; "$@" >"$out" 2>&1' sh "$log_path" "$@" ||
      return 1
  else
    "$@" >"$log_path" 2>&1 || return 1
  fi
}

# Sets the caller's PRE_COMMIT array to the command used to run pre-commit.
# In mise-scaffolded repos the `language: system` hooks exec mise-managed
# binaries (ruff, ty, gitleaks, shfmt, …); running pre-commit through
# `mise exec` puts those on PATH from mise.toml. Without it, `m c` from any
# shell that didn't load `mise activate` (i.e. non-interactive zsh, where the
# mise shims never reach PATH) fails with "Executable `<tool>` not found".
set_pre_commit_cmd() {
  PRE_COMMIT=(pre-commit)
  if command -v mise >/dev/null 2>&1 && [[ -f mise.toml || -f .mise.toml ]]; then
    PRE_COMMIT=(mise exec -- pre-commit)
  fi
}

run_pre_commit_on_staged() {
  local auto_stage=${1:-false}
  local preserve_staged_only=${2:-false}
  [[ -f .pre-commit-config.yaml ]] || return 0
  if ! command -v pre-commit >/dev/null 2>&1; then
    skip "pre-commit config present but pre-commit is not on PATH"
    return 0
  fi

  local -a PRE_COMMIT
  set_pre_commit_cmd

  pre_commit_fixup_unstaged_overlap "$auto_stage" "$preserve_staged_only"

  local attempt=0 log
  while ((attempt < 5)); do
    attempt=$((attempt + 1))
    log=$(mktemp "${TMPDIR:-/tmp}/pre-commit.XXXXXX")

    if run_pre_commit_capture "pre-commit" "$log" "${PRE_COMMIT[@]}" run; then
      rm -f "$log"
      return 0
    fi

    if pre_commit_log_has_real_failures "$log"; then
      show_pre_commit_failure "$log"
      rm -f "$log"
      return 1
    fi

    if pre_commit_log_has_hook_fixes "$log" || ! git diff --quiet; then
      rm -f "$log"
      ok "pre-commit applied fixes; re-staging"
      while IFS= read -r -d '' path; do
        git add -- "$path"
      done < <(git diff --cached --name-only -z)
      git add -u
      continue
    fi

    show_pre_commit_failure "$log"
    rm -f "$log"
    return 1
  done

  die "pre-commit kept modifying files; review changes and try again"
}

mise_task_exists() {
  local task=$1
  command -v mise >/dev/null 2>&1 || return 1
  mise tasks 2>/dev/null | awk '{print $1}' | grep -Fxq "$task"
}

run_full_flow_gate() {
  local log
  # Let the repo's pre-push hook own its test policy. Only fall back to a
  # direct `mise run test` when no pre-push hook ran — otherwise a repo whose
  # pre-push hook already runs the suite (e.g. `mise run test`) runs it twice.
  local pre_push_ran=false

  if [[ -f .pre-commit-config.yaml ]]; then
    if ! command -v pre-commit >/dev/null 2>&1; then
      skip "pre-push skipped; pre-commit is not on PATH"
    else
      local -a PRE_COMMIT
      set_pre_commit_cmd
      log=$(mktemp "${TMPDIR:-/tmp}/pre-push.XXXXXX")
      if run_pre_commit_capture "pre-push" "$log" "${PRE_COMMIT[@]}" run --hook-stage pre-push --all-files; then
        rm -f "$log"
        pre_push_ran=true
      else
        show_pre_commit_failure "$log" "pre-push" "pre-commit run --hook-stage pre-push --all-files"
        rm -f "$log"
        return 1
      fi
    fi
  fi

  if ! $pre_push_ran && mise_task_exists test; then
    run_quiet "tests" mise run test || die "tests failed"
  fi
}

run_git_commit_quiet() {
  local title=$1
  shift

  if [[ "${verbose:-false}" == true ]]; then
    say "$(style_text faint "→ $title")"
    "$@"
    return
  fi

  local log
  log=$(mktemp "${TMPDIR:-/tmp}/git-commit.XXXXXX")
  if cli_can_gum; then
    cli_gum spin --title "$title" --show-error -- sh -c 'out=$1; shift; "$@" >"$out" 2>&1' sh "$log" "$@" ||
      {
        GIT_GO_LAST_FAILED_STEP="$title"
        GIT_GO_LAST_FAILED_COMMAND="$(format_command_line "$@")"
        show_git_commit_failure "$log"
        rm -f "$log"
        return 1
      }
  else
    "$@" >"$log" 2>&1 || {
      GIT_GO_LAST_FAILED_STEP="$title"
      GIT_GO_LAST_FAILED_COMMAND="$(format_command_line "$@")"
      show_git_commit_failure "$log"
      rm -f "$log"
      return 1
    }
  fi
  rm -f "$log"
}

detect_project_type() {
  local root=${1:-.}
  local has_node=false has_python=false

  if [[ -f "$root/package.json" || -f "$root/pnpm-lock.yaml" || -f "$root/package-lock.json" || -f "$root/yarn.lock" ]]; then
    has_node=true
  fi

  if [[ -f "$root/pyproject.toml" || -f "$root/requirements.txt" || -f "$root/environment.yml" || -f "$root/environment.yaml" || -f "$root/conda.yml" || -f "$root/conda.yaml" ]]; then
    has_python=true
  elif find "$root" -maxdepth 1 -type f -name '*.py' -print -quit | grep -q .; then
    has_python=true
  fi

  if $has_node && $has_python; then
    printf '%s\n' mixed
  elif $has_node; then
    printf '%s\n' node
  elif $has_python; then
    printf '%s\n' python
  else
    printf '%s\n' bare
  fi
}

source_repo_dotenv() {
  local root exit_code dotenv
  root=${1:-.}
  dotenv="$root/.env"
  [[ -f "$dotenv" ]] || return 1
  set -a
  # shellcheck disable=SC1090
  if source "$dotenv"; then
    exit_code=0
  else
    exit_code=$?
  fi
  set +a
  [[ $exit_code -eq 0 ]] || return "$exit_code"
  ok "sourced .env"
}

prepare_repo_runtime() {
  local root=${1:-.}
  source_repo_dotenv "$root" || true
}

push_if_remote() {
  # push_if_remote [confirm_push] [no_verify] — fetch, push when ahead, else show styled status.
  # Pass no_verify=true only when the pre-push gate has already run this session
  # (git-go-commit), so the real push doesn't re-run the same hooks a third time.
  local confirm_push=${1:-true}
  local no_verify=${2:-false}
  local remote branch upstream ahead behind action_desc
  local -a verify_flag=()
  $no_verify && verify_flag=(--no-verify)

  if git remote get-url origin >/dev/null 2>&1; then
    remote=origin
  else
    remote=$(git remote 2>/dev/null | head -1 || true)
  fi
  if [[ -z "$remote" ]]; then
    show_git_status_summary "no remote configured"
    return 0
  fi

  branch=$(git symbolic-ref --quiet --short HEAD || true)
  if [[ -z "$branch" ]]; then
    branch=${GIT_GO_PUSH_BRANCH:-}
  fi
  [[ -n "$branch" ]] || die "detached HEAD; create a branch or set GIT_GO_PUSH_BRANCH before pushing"
  upstream=
  if git rev-parse --verify --quiet @{u} >/dev/null; then
    upstream=$(git rev-parse --abbrev-ref @{u})
  fi

  run_quiet "fetch" git fetch --prune --no-write-fetch-head "$remote" || die "fetch failed"

  ahead=0
  behind=0
  if [[ -n "$upstream" ]]; then
    read -r behind ahead < <(git rev-list --left-right --count "${upstream}...HEAD")
  elif git rev-parse --verify HEAD >/dev/null 2>&1; then
    ahead=$(git rev-list --count HEAD 2>/dev/null || printf '0')
  fi

  if ((ahead == 0)); then
    show_git_status_summary "nothing to push"
    return 0
  fi

  action_desc="pushing $branch to $remote"

  if $confirm_push; then
    confirm "Push to $remote?" || {
      skip "not pushed"
      return 0
    }
  else
    say "$(style_text strong "$action_desc")"
  fi

  if [[ -n "$upstream" ]]; then
    if ((behind > 0)); then
      run_quiet "rebase" git rebase --autostash "$upstream" || die "rebase failed"
    fi
    run_quiet "push" git push "${verify_flag[@]+"${verify_flag[@]}"}" || die "push failed"
  else
    run_quiet "push" git push "${verify_flag[@]+"${verify_flag[@]}"}" -u "$remote" "HEAD:refs/heads/$branch" || die "push failed"
  fi
  ok "pushed to $remote"
}

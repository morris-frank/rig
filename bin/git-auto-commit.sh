#!/usr/bin/env bash
# git-auto-commit — conventional commit from staged diff (llm), then commit
#
# Standalone on purpose: the helpers it needs are inlined below rather than
# sourced from .cli-common.sh, so this file is the whole tool.
set -euo pipefail

# ── inlined helpers ───────────────────────────────────────────────────────────
GUM_BIN=${GUM_BIN:-$(command -v gum 2>/dev/null || true)}
CLI_COLOR_STRONG=252
CLI_COLOR_FAINT=245
CLI_COLOR_SUCCESS=42
CLI_COLOR_WARNING=214

cli_can_gum() {
  [[ -n "${GUM_BIN:-}" && -x "${GUM_BIN:-}" && -t 2 ]]
}

cli_gum() {
  [[ -n "${GUM_BIN:-}" && -x "${GUM_BIN:-}" ]] || die "gum is required on PATH"
  export GUM_STYLE_FOREGROUND=${GUM_STYLE_FOREGROUND:-$CLI_COLOR_STRONG}
  export GUM_CONFIRM_PROMPT_FOREGROUND=${GUM_CONFIRM_PROMPT_FOREGROUND:-$CLI_COLOR_WARNING}
  export GUM_CONFIRM_SELECTED_FOREGROUND=${GUM_CONFIRM_SELECTED_FOREGROUND:-16}
  export GUM_CONFIRM_SELECTED_BACKGROUND=${GUM_CONFIRM_SELECTED_BACKGROUND:-$CLI_COLOR_WARNING}
  export GUM_CONFIRM_UNSELECTED_FOREGROUND=${GUM_CONFIRM_UNSELECTED_FOREGROUND:-$CLI_COLOR_STRONG}
  export GUM_CONFIRM_UNSELECTED_BACKGROUND=${GUM_CONFIRM_UNSELECTED_BACKGROUND:-236}
  export GUM_CONFIRM_SHOW_HELP=${GUM_CONFIRM_SHOW_HELP:-false}
  export GUM_CHOOSE_CURSOR="> "
  export GUM_CHOOSE_CURSOR_PREFIX="> "
  export GUM_CHOOSE_SELECTED_PREFIX="+ "
  export GUM_CHOOSE_UNSELECTED_PREFIX="- "
  export GUM_CHOOSE_CURSOR_FOREGROUND=${GUM_CHOOSE_CURSOR_FOREGROUND:-$CLI_COLOR_WARNING}
  export GUM_CHOOSE_SELECTED_FOREGROUND=${GUM_CHOOSE_SELECTED_FOREGROUND:-$CLI_COLOR_WARNING}
  export GUM_CHOOSE_HEADER_FOREGROUND=${GUM_CHOOSE_HEADER_FOREGROUND:-$CLI_COLOR_STRONG}
  export GUM_CHOOSE_SHOW_HELP=${GUM_CHOOSE_SHOW_HELP:-false}
  export GUM_SPIN_SPINNER=${GUM_SPIN_SPINNER:-minidot}
  export GUM_SPIN_SPINNER_FOREGROUND=${GUM_SPIN_SPINNER_FOREGROUND:-$CLI_COLOR_WARNING}
  export GUM_SPIN_TITLE_FOREGROUND=${GUM_SPIN_TITLE_FOREGROUND:-$CLI_COLOR_STRONG}
  export GUM_LOG_LEVEL_FOREGROUND=${GUM_LOG_LEVEL_FOREGROUND:-$CLI_COLOR_WARNING}
  export GUM_LOG_PREFIX_FOREGROUND=${GUM_LOG_PREFIX_FOREGROUND:-$CLI_COLOR_WARNING}
  export GUM_LOG_MESSAGE_FOREGROUND=${GUM_LOG_MESSAGE_FOREGROUND:-$CLI_COLOR_STRONG}
  export GUM_LOG_SEPARATOR_FOREGROUND=${GUM_LOG_SEPARATOR_FOREGROUND:-240}
  "$GUM_BIN" "$@"
}

cli_gum_spin() {
  # Every spinner goes through here, never `cli_gum spin` directly. gum 2.0 asks
  # the terminal for DECRQM 2026 and 2027 and for the kitty keyboard flags, and
  # it asks without turning echo off, so the terminal's replies land in the tty
  # input queue and the line discipline prints them: that is where the
  # `^[[?2026;2$y^[[?2027;4$y^[[?1u` between a commit's own lines came from.
  # Hold echo off across the spinner, then discard what the terminal answered.
  # Type-ahead typed at a spinner goes with it, deliberately — the alternative
  # is handing a reply nobody read to the next `read` as if it were input.
  local saved= status i
  if [[ -r /dev/tty ]] && command -v stty >/dev/null 2>&1; then
    saved=$(stty -g </dev/tty 2>/dev/null) || saved=
  fi
  if [[ -n "$saved" ]]; then
    stty -echo </dev/tty 2>/dev/null || true
  fi

  cli_gum spin "$@"
  status=$?

  if [[ -n "$saved" ]]; then
    stty raw -echo min 0 time 1 </dev/tty 2>/dev/null || true
    for i in 1 2 3 4 5; do
      dd if=/dev/tty bs=256 count=1 2>/dev/null | grep -q . || break
    done
    stty "$saved" </dev/tty 2>/dev/null || true
  fi
  return "$status"
}

style_text() {
  local kind=${1:-plain} text=${2:-}
  if cli_can_gum; then
    case "$kind" in
      strong) cli_gum style --bold --foreground "$CLI_COLOR_STRONG" -- "$text" ;;
      faint) cli_gum style --faint --foreground "$CLI_COLOR_FAINT" -- "$text" ;;
      success) cli_gum style --bold --foreground "$CLI_COLOR_SUCCESS" -- "$text" ;;
      warning) cli_gum style --bold --foreground "$CLI_COLOR_WARNING" -- "$text" ;;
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
  elif [[ -n "$prefix" ]]; then
    printf '%s %s\n' "$prefix" "$text" >&2
  else
    printf '%s\n' "$text" >&2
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

confirm() {
  # confirm "Prompt text" — 0 on yes, 1 on no. Never exits.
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

clear_stale_index_lock() {
  # A crashed git leaves index.lock behind and every later git call fails; offer to remove it.
  local lock
  lock=$(git rev-parse --path-format=absolute --git-path index.lock)
  [[ -e "$lock" ]] || return 0
  warn "index lock exists: $lock (another git process may be running)"
  [[ -t 0 ]] || die "remove $lock and retry"
  confirm "Remove the lock file and continue?" || die "aborted: $lock still present"
  rm -f -- "$lock"
}

require_cmd() {
  local cmd
  for cmd in "$@"; do
    command -v "$cmd" >/dev/null 2>&1 || die "required command not found: $cmd"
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

  LAST_FAILED_STEP="$title"
  LAST_FAILED_COMMAND="$(format_command_line "$@")"

  warn "$title failed: $LAST_FAILED_COMMAND"
  if [[ -s "$log_path" ]]; then
    cat "$log_path" >&2
  else
    warn "$title produced no output"
  fi
}

error_report() {
  local status=$1 line_no=$2 command=${3:-unknown}

  [[ "$status" == 0 ]] && return 0
  [[ "${ERROR_REPORTING:-0}" == 1 ]] && exit "$status"
  export ERROR_REPORTING=1
  trap - ERR

  if [[ -z "${LAST_FAILED_STEP:-}" ]]; then
    warn "git-auto-commit failed with exit $status"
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

run_quiet() {
  local title=$1
  shift
  local log
  log=$(mktemp "${TMPDIR:-/tmp}/git-auto-commit-run.XXXXXX")
  if cli_can_gum; then
    cli_gum_spin --title "$title" --show-error -- sh -c 'out=$1; shift; "$@" >"$out" 2>&1' sh "$log" "$@" ||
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
  if cli_can_gum; then
    cli_gum_spin --title "$title" --show-error -- sh -c 'out=$1; shift; "$@" >"$out" 2>&1' sh "$output_path" "$@" ||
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
  LAST_FAILED_STEP="$title"
  LAST_FAILED_COMMAND="$command_desc"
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
  if cli_can_gum; then
    cli_gum_spin --title "$title" --show-error -- sh -c 'out=$1; shift; "$@" >"$out" 2>&1' sh "$log_path" "$@" ||
      return 1
  else
    "$@" >"$log_path" 2>&1 || return 1
  fi
}

# Sets the caller's PRE_COMMIT array to the command used to run pre-commit.
# In mise-scaffolded repos the `language: system` hooks exec mise-managed
# binaries (ruff, ty, gitleaks, shfmt, …); running pre-commit through
# `mise exec` puts those on PATH from mise.toml. Without it, a run from any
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

  local log
  log=$(mktemp "${TMPDIR:-/tmp}/git-commit.XXXXXX")
  if cli_can_gum; then
    cli_gum_spin --title "$title" --show-error -- sh -c 'out=$1; shift; "$@" >"$out" 2>&1' sh "$log" "$@" ||
      {
        LAST_FAILED_STEP="$title"
        LAST_FAILED_COMMAND="$(format_command_line "$@")"
        show_git_commit_failure "$log"
        rm -f "$log"
        return 1
      }
  else
    "$@" >"$log" 2>&1 || {
      LAST_FAILED_STEP="$title"
      LAST_FAILED_COMMAND="$(format_command_line "$@")"
      show_git_commit_failure "$log"
      rm -f "$log"
      return 1
    }
  fi
  rm -f "$log"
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

  say "$(style_text faint "$detail")"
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

push_if_remote() {
  # push_if_remote [confirm_push] [no_verify] — fetch, push when ahead, else show styled status.
  # Pass no_verify=true only when the pre-push gate has already run this session,
  # so the real push doesn't re-run the same hooks a third time.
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
    branch=${GIT_AUTO_COMMIT_PUSH_BRANCH:-}
  fi
  [[ -n "$branch" ]] || die "detached HEAD; create a branch or set GIT_AUTO_COMMIT_PUSH_BRANCH before pushing"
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
    # A branch protected by a "changes must go through a pull request" rule
    # rejects the push; hand the commits to a PR instead of dying.
    local log
    log=$(mktemp "${TMPDIR:-/tmp}/git-auto-commit-push.XXXXXX")
    if ! git push "${verify_flag[@]+"${verify_flag[@]}"}" >"$log" 2>&1; then
      if grep -q 'GH013\|protected branch\|through a pull request' "$log"; then
        rm -f "$log"
        warn "$branch is protected; moving the commits to a pull request"
        protected_remote=$remote protected_upstream=$upstream protected_branch=$branch
        return 0
      fi
      show_command_failure "push" "$log" git push
      rm -f "$log"
      die "push failed"
    fi
    rm -f "$log"
  else
    run_quiet "push" git push "${verify_flag[@]+"${verify_flag[@]}"}" -u "$remote" "HEAD:refs/heads/$branch" || die "push failed"
  fi
  ok "pushed to $remote"
}
# ──────────────────────────────────────────────────────────────────────────────

set -E
trap 'error_report "$?" "$LINENO" "$BASH_COMMAND"' ERR

yes=false print_only=false no_push=false no_test=false force=false
# A commit's destination is the branch it is already on. Cutting a branch and
# opening a pull request is a second decision, so it is asked for rather than
# assumed: -b cuts the branch, -pr cuts it and opens the PR. --no-pr names the
# default out loud and is kept for the split-commit chain, which forwards it.
new_branch=false open_pr=false

usage() {
  say "Usage: git-auto-commit [-y] [-n] [-b|-pr] [--no-push] [--no-test] [-f] [-h]"
  say "  -y commit without prompt · -n message only · --no-push skip pushing"
  say "  default: commit onto the current branch (straight to main, where that is it)"
  say "  -b commit onto a new branch named from the message, no pull request"
  say "  -pr the same branch, and open a pull request from it"
  say "  --no-test skip pre-push + test gate (still run pre-commit hooks)"
  say "  -f/--force skip all hooks and tests"
  exit "${1:-0}"
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    -y | --yes) yes=true ;;
    -n | --print) print_only=true ;;
    -b | --branch) new_branch=true open_pr=false ;;
    -pr | --pr) new_branch=true open_pr=true ;;
    --no-pr) new_branch=false open_pr=false ;;
    --no-push) no_push=true ;;
    --no-test | --skip-test | --skip-tests) no_test=true ;;
    -f | --force) force=true ;;
    -h | --help) usage 0 ;;
    *) die "unknown option: $1" ;;
  esac
  shift
done

require_cmd llm
$open_pr && require_cmd gh
git rev-parse --git-dir >/dev/null 2>&1 || die "not a git repository"
cd "$(git rev-parse --show-toplevel)"
clear_stale_index_lock
if [[ "${GIT_AUTO_COMMIT_RUNTIME_READY:-}" != 1 ]]; then
  source_repo_dotenv . >/dev/null 2>&1 || true
fi

if command -v mise >/dev/null 2>&1 && mise tasks 2>/dev/null | grep -q '^format\b'; then
  run_quiet "formatting" mise run format
fi

format_faint_path_tail() {
  local path=${1:-} head tail
  [[ -n "$path" ]] || return 0

  if [[ "$path" == */* ]]; then
    head=${path%/*}/
    tail=${path##*/}
    printf '%s%s' "$(style_text faint "$head")" "$(style_text strong "$tail")"
  else
    printf '%s' "$(style_text strong "$path")"
  fi
}

show_path_list() {
  local label=$1
  shift
  (($# > 0)) || return 0
  say "$(style_text strong "$label:")"
  local path
  for path in "$@"; do
    [[ -n "$path" ]] || continue
    say "  $(format_faint_path_tail "$path")"
  done
}

pluralize() {
  local count=$1 singular=$2 plural=${3:-${2}s}
  if [[ "$count" == "1" ]]; then
    printf '%s %s' "$count" "$singular"
  else
    printf '%s %s' "$count" "$plural"
  fi
}

# ── plan how staged / unstaged / new changes map onto commits ────────────────
# Three buckets can be present at once: already-staged changes (S), unstaged
# tracked modifications and deletions (U), and untracked new files (N). When
# ≥2 are present on an interactive run we offer a menu to split them across
# separate commits; a single non-empty bucket (or a non-interactive run) falls
# through to one commit, as before. A multi-commit pick is executed one group
# per run: this run commits the first group and re-execs itself with the rest
# handed forward via GIT_AUTO_COMMIT_PLAN, so each commit still gets its own
# pre-commit / gate / message / timestamp pass and the final run pushes once.
staged_present=false
git diff --cached --quiet || staged_present=true

unstaged=()
while IFS= read -r -d '' path; do unstaged+=("$path"); done < <(git diff --name-only -z)
new_files=()
while IFS= read -r -d '' path; do new_files+=("$path"); done < <(git ls-files --others --exclude-standard -z)

present=""
$staged_present && present+="S"
((${#unstaged[@]} > 0)) && present+="U"
((${#new_files[@]} > 0)) && present+="N"
if [[ -z "$present" ]]; then
  # Say where the branch stands, so a clean tree doesn't read as a dead end.
  show_git_status_summary "nothing to stage or commit"
  if command -v gh >/dev/null 2>&1 &&
    pr=$(gh pr view --json number,state,url -q '"#\(.number) \(.state | ascii_downcase) \(.url)"' 2>/dev/null); then
    say "$(style_text strong "PR:") $pr"
  fi
  die "nothing to stage or commit"
fi

describe_group() {
  local g=$1 out=""
  [[ $g == *S* ]] && out+="staged"
  [[ $g == *U* ]] && {
    [[ -n "$out" ]] && out+="+"
    out+="unstaged"
  }
  [[ $g == *N* ]] && {
    [[ -n "$out" ]] && out+="+"
    out+="new"
  }
  printf '%s' "$out"
}

plan_sig() {
  local IFS='|'
  printf '%s' "$*"
}

# build_plan <all|two|three> — fill PLAN with group tokens for the strategy,
# dropping empty groups so 2-bucket cases collapse cleanly.
build_plan() {
  local strategy=$1 g1=""
  PLAN=()
  case $strategy in
    all) PLAN=("$present") ;;
    two)
      [[ $present == *S* ]] && g1+="S"
      [[ $present == *U* ]] && g1+="U"
      [[ -n "$g1" ]] && PLAN+=("$g1")
      [[ $present == *N* ]] && PLAN+=("N")
      ;;
    three)
      [[ $present == *S* ]] && PLAN+=("S")
      [[ $present == *U* ]] && PLAN+=("U")
      [[ $present == *N* ]] && PLAN+=("N")
      ;;
  esac
  return 0
}

plan_label() {
  local groups=("$@") n=$# out="" i
  if ((n == 1)); then
    printf 'one commit — %s' "$(describe_group "${groups[0]}")"
    return
  fi
  for i in "${!groups[@]}"; do
    ((i > 0)) && out+=" · "
    out+="$(describe_group "${groups[$i]}")"
  done
  printf '%d commits — %s' "$n" "$out"
}

# choose_plan — present the distinct strategies and set PLAN to the pick.
choose_plan() {
  local -a labels=() sigs=()
  local strat sig s dup
  for strat in all two three; do
    build_plan "$strat"
    sig=$(plan_sig "${PLAN[@]}")
    dup=false
    for s in ${sigs[@]+"${sigs[@]}"}; do
      [[ "$s" == "$sig" ]] && dup=true && break
    done
    $dup && continue
    sigs+=("$sig")
    labels+=("$(plan_label "${PLAN[@]}")")
  done
  if ((${#labels[@]} <= 1)); then
    build_plan all
    return
  fi
  local choice i
  choice=$(cli_gum choose --header "How should these changes be committed?" "${labels[@]}")
  [[ -n "$choice" ]] || die "no commit split selected"
  for i in "${!labels[@]}"; do
    if [[ "${labels[$i]}" == "$choice" ]]; then
      IFS='|' read -ra PLAN <<<"${sigs[$i]}"
      return
    fi
  done
  die "unrecognised commit split"
}

# stage_bucket_group <letters> — stage exactly that group's files (S is already
# in the index, so only U and N add anything).
stage_bucket_group() {
  local group=$1
  [[ $group == *U* ]] && ((${#unstaged[@]} > 0)) && git add -A -- "${unstaged[@]}"
  [[ $group == *N* ]] && ((${#new_files[@]} > 0)) && git add -- "${new_files[@]}"
  return 0
}

# ── resolve the plan for this run ────────────────────────────────────────────
PLAN=()
if [[ -n "${GIT_AUTO_COMMIT_PLAN:-}" ]]; then
  # continuation of an earlier split — take the remaining groups verbatim
  IFS='|' read -ra PLAN <<<"$GIT_AUTO_COMMIT_PLAN"
elif $print_only; then
  # message only: reflect whatever is already staged, else everything
  if $staged_present; then PLAN=("S"); else build_plan all; fi
elif ((${#present} >= 2)) && [[ -t 0 ]]; then
  choose_plan
else
  build_plan all
fi

# Drop groups whose buckets are absent (defensive against a stale env plan).
_filtered=()
for _g in ${PLAN[@]+"${PLAN[@]}"}; do
  keep=false
  [[ $_g == *S* && $present == *S* ]] && keep=true
  [[ $_g == *U* && $present == *U* ]] && keep=true
  [[ $_g == *N* && $present == *N* ]] && keep=true
  $keep && _filtered+=("$_g")
done
((${#_filtered[@]} > 0)) || die "nothing to commit"
PLAN=("${_filtered[@]}")

this_group=${PLAN[0]}
remaining=()
((${#PLAN[@]} > 1)) && remaining=("${PLAN[@]:1}")
preserve_for_later=false
((${#remaining[@]} > 0)) && preserve_for_later=true

stage_bucket_group "$this_group"

staged_now=()
while IFS= read -r -d '' path; do staged_now+=("$path"); done < <(git diff --cached --name-only -z)
((${#staged_now[@]} > 0)) || die "nothing staged"
show_path_list "Staging $(describe_group "$this_group") ($(pluralize "${#staged_now[@]}" file))" "${staged_now[@]}"
# ─────────────────────────────────────────────────────────────────────────────

# ── pre-commit on staged files (fail before LLM) ─────────────────────────────
if $force; then
  warn "skipping pre-commit hooks (--force)"
else
  run_pre_commit_on_staged "$yes" "$preserve_for_later" || die "pre-commit failed"
fi
# ─────────────────────────────────────────────────────────────────────────────

# ── full push/test gate (fail before LLM and commit) ─────────────────────────
if $force || $no_test; then
  warn "skipping pre-push and test gate ($($force && echo --force || echo --no-test))"
else
  run_full_flow_gate || die "full-flow gate failed"
fi
# ─────────────────────────────────────────────────────────────────────────────

# ── generate diff context ────────────────────────────────────────────────────
MAX_FILE_LINES=${GIT_AUTO_COMMIT_MAX_FILE_LINES:-300}
MAX_FILE_BYTES=${GIT_AUTO_COMMIT_MAX_FILE_BYTES:-50000}    # 50 KB
MAX_TOTAL_BYTES=${GIT_AUTO_COMMIT_MAX_TOTAL_BYTES:-150000} # 150 KB

format_bytes() {
  local b=$1
  if ((b < 1024)); then
    printf '%d bytes' "$b"
  else
    printf '%d KB' "$((b / 1024))"
  fi
}

truncate_file_by_lines_and_bytes() {
  local input=$1 max_lines=$2 max_bytes=$3 lines_tmp
  lines_tmp=$(mktemp "${TMPDIR:-/tmp}/git-auto-commit-lines.XXXXXX")
  head -n "$max_lines" "$input" >"$lines_tmp"
  head -c "$max_bytes" "$lines_tmp"
  rm -f "$lines_tmp"
}

diff_content=""
truncated_total=false

# Get list of staged files (null-separated to handle special chars safely)
files=()
while IFS= read -r -d '' file; do
  files+=("$file")
done < <(git diff --cached --name-only -z)

for file in "${files[@]}"; do
  # Check if we have already exceeded the total limit
  if ((${#diff_content} >= MAX_TOTAL_BYTES)); then
    truncated_total=true
    break
  fi

  diff_tmp=$(mktemp "${TMPDIR:-/tmp}/git-auto-commit-diff.XXXXXX")
  git diff --cached -- "$file" >"$diff_tmp"

  # Get diff stats for this file
  lines=0 bytes=0
  if read -r lines bytes < <(wc -l -c <"$diff_tmp"); then
    lines=${lines:-0}
    bytes=${bytes:-0}
  else
    lines=0
    bytes=0
  fi

  if ((lines > MAX_FILE_LINES || bytes > MAX_FILE_BYTES)); then
    file_diff=$(truncate_file_by_lines_and_bytes "$diff_tmp" "$MAX_FILE_LINES" "$MAX_FILE_BYTES")

    # Determine truncation reason
    if ((lines > MAX_FILE_LINES && bytes > MAX_FILE_BYTES)); then
      reason="exceeded line limit ($MAX_FILE_LINES lines) and size limit ($(format_bytes "$MAX_FILE_BYTES"))"
    elif ((lines > MAX_FILE_LINES)); then
      reason="exceeded line limit ($MAX_FILE_LINES lines)"
    else
      reason="exceeded size limit ($(format_bytes "$MAX_FILE_BYTES"))"
    fi
    file_diff+=$'\n'"... [diff truncated for $file: $reason]"
  else
    file_diff=$(cat "$diff_tmp")
  fi
  rm -f "$diff_tmp"

  diff_content+="$file_diff"$'\n\n'
done

# Enforce hard total byte limit on diff_content
if ((${#diff_content} > MAX_TOTAL_BYTES)); then
  total_tmp=$(mktemp "${TMPDIR:-/tmp}/git-auto-commit-total.XXXXXX")
  truncated_total=true
  printf '%s' "$diff_content" >"$total_tmp"
  diff_content=$(head -c "$MAX_TOTAL_BYTES" "$total_tmp")
  rm -f "$total_tmp"
fi

if $truncated_total; then
  diff_content+=$'\n'"... [remaining diff content omitted/truncated due to total diff size limit of $(format_bytes "$MAX_TOTAL_BYTES")]"$'\n'
fi

stat_output=$(git diff --cached --stat)
# ─────────────────────────────────────────────────────────────────────────────

read -r -d '' PROMPT <<'PROMPT_EOF' || true
Generate a Conventional Commit message for this staged diff.
Format: type(scope): subject
- type: one of feat|fix|docs|style|refactor|perf|test|build|ci|chore|revert
- scope: required, single short token (e.g. ci, db, lab, query-server)
- subject: imperative, lowercase, no trailing period
Return only the commit message. No markdown.
PROMPT_EOF

out=$(mktemp "${TMPDIR:-/tmp}/git-auto-commit.XXXXXX")
in=$(mktemp "${TMPDIR:-/tmp}/git-auto-commit-input.XXXXXX")
{
  printf -- '--- Diff Stat ---\n%s\n\n' "$stat_output"
  printf -- '--- Diff ---\n%s\n' "$diff_content"
} >"$in"

# Strip invalid UTF-8 before handing the diff to llm: a stray non-UTF-8 byte in
# a staged file (or a binary blob) otherwise crashes llm's stdin decode. macOS
# `iconv -f utf-8 -t utf-8 -c` is unreliable here — it passes trailing invalid
# lead bytes through and exits non-zero — so scrub with Python, falling back to
# iconv only when python3 is unavailable.
clean=$(mktemp "${TMPDIR:-/tmp}/git-auto-commit-clean.XXXXXX")
if command -v python3 >/dev/null 2>&1; then
  python3 -c 'import sys; sys.stdout.buffer.write(open(sys.argv[1], "rb").read().decode("utf-8", "ignore").encode("utf-8"))' "$in" >"$clean"
else
  iconv -f utf-8 -t utf-8 -c "$in" >"$clean" 2>/dev/null || true
fi

# The preset can route to a reasoning model whose thinking eats a small token
# cap and leaves no answer (finish_reason=length, empty stdout); raise the cap.
run_capture_quiet "suggest" "$out" sh -c 'llm -m openrouter/@preset/latency -o max_tokens 4096 "$2" <"$1"' sh "$clean" "$PROMPT" || {
  rm -f "$out" "$in" "$clean"
  error_report 1 "$LINENO" "llm failed"
}
msg=$(cat "$out")
rm -f "$out" "$in" "$clean"

msg="${msg//$'\r'/}"
msg="${msg#"${msg%%[![:space:]]*}"}"
msg="${msg%"${msg##*[![:space:]]}"}"
[[ -n "$msg" ]] || die "empty commit message from llm"
# Reasoning models (openrouter/auto can route to one) leak their thinking into
# stdout; keep only the last line that is a Conventional Commit header.
header=$(printf '%s\n' "$msg" | grep -E '^(feat|fix|docs|style|refactor|perf|test|build|ci|chore|revert)(\([^)]*\))?!?: ' | tail -n1)
[[ -n "$header" ]] && msg=$header

$print_only && {
  printf '%s\n' "$msg"
  exit 0
}

say "$(style_text strong "Proposed:")"
printf '%s\n' "$msg" | sed 's/^/  /' >&2

if ! $yes; then
  [[ -t 0 ]] || die "not a tty; use -y or -n"
  while true; do
    choice=$(cli_gum choose --header "Commit message action" --selected Commit Commit Edit Cancel)
    case "$choice" in
      Commit) break ;;
      Cancel)
        say "aborted"
        exit 0
        ;;
      Edit)
        tmp=$(mktemp "${TMPDIR:-/tmp}/git-auto-commit.XXXXXX")
        printf '%s\n' "$msg" >"$tmp"
        "${EDITOR:-vi}" "$tmp" </dev/tty >/dev/tty
        msg=$(cat "$tmp")
        rm -f "$tmp"
        msg="${msg//$'\r'/}"
        msg="${msg#"${msg%%[![:space:]]*}"}"
        msg="${msg%"${msg##*[![:space:]]}"}"
        [[ -n "$msg" ]] || die "empty message"
        say "$(style_text strong "Using:")"
        printf '%s\n' "$msg" | sed 's/^/  /' >&2
        break
        ;;
      *) say "choose Commit, Edit, or Cancel" ;;
    esac
  done
fi

# ── new branch from the commit message ──────────────────────────────────────
# Under -b or -pr the commit lands on a fresh branch whose name is the message
# itself, slugged: "feat(scope): do a thing" becomes feat/scope-do-a-thing. The
# branch is cut here rather than at startup because the name does not exist
# until the message does. A split plan cuts it once, on the first run, and
# hands it forward.
branch_name_from_message() {
  local subject=${1%%$'\n'*} type="" rest
  # Held in a variable because bash 3.2 mis-parses an inline regex with escaped
  # parentheses inside [[ =~ ]].
  local conventional='^([a-z]+)(\(([^)]*)\))?!?:[[:space:]]*(.*)$'
  if [[ $subject =~ $conventional ]]; then
    type=${BASH_REMATCH[1]}
    rest=${BASH_REMATCH[3]:+${BASH_REMATCH[3]}-}${BASH_REMATCH[4]}
  else
    rest=$subject
  fi
  rest=$(printf '%s' "$rest" | tr '[:upper:]' '[:lower:]' |
    sed -e 's/[^a-z0-9]\{1,\}/-/g' -e 's/^-*//' -e 's/-*$//')
  rest=${rest:0:60}
  rest=${rest%-}
  # A message that slugs to nothing prints nothing and still returns 0: this
  # runs in a command substitution, where the inherited ERR trap would report a
  # `return 1` as a failure. The caller checks for the empty string.
  [[ -n "$rest" ]] || return 0
  if [[ -n "$type" ]]; then printf '%s/%s' "$type" "$rest"; else printf '%s' "$rest"; fi
}

pr_branch=""
if $new_branch && [[ "${GIT_AUTO_COMMIT_ON_BRANCH:-}" != 1 ]]; then
  pr_branch=$(branch_name_from_message "$msg")
  [[ -n "$pr_branch" ]] || die "could not derive a branch name from: $msg"
  candidate=$pr_branch n=1
  while git show-ref --verify --quiet "refs/heads/$candidate"; do
    n=$((n + 1))
    candidate="$pr_branch-$n"
  done
  pr_branch=$candidate
  run_quiet "branch $pr_branch" git switch -c "$pr_branch" || die "could not create branch $pr_branch"
  ok "on new branch $pr_branch"
elif $new_branch; then
  pr_branch=$(git symbolic-ref --quiet --short HEAD || true)
fi
# ─────────────────────────────────────────────────────────────────────────────

# ── off-hours commit timestamp smoothing ─────────────────────────────────────
# Late-night runs (00:30-07:00) get their commit date smoothed onto a plausible
# daytime anchor instead of the real wall-clock time. The result is guaranteed
# strictly after the parent and outside the night window [22:00, 07:00); a burst
# that overflows the evening rolls to the next morning, which is a future
# timestamp — so that commit stays local and is not pushed.
#
# "Don't smooth" is signalled by printing nothing and returning 0 — never by a
# non-zero return. This runs inside a command-substitution subshell that (under
# `set -E`) inherits the ERR trap, and bash does not suppress that trap for a
# non-zero return there even in an `if` condition, so a `return 1` would trip
# error_report and print a spurious failure.

# Push an epoch out of the night window [22:00, 07:00) to the next daytime start
# (07:00 + up to 90 min). Always moves forward, so commit ordering is preserved.
snap_epoch_out_of_night() {
  local e=$1 h day day_epoch next_day base
  h=$((10#$(date -j -f %s "$e" +%H)))
  if ((h >= 22)); then
    day=$(date -j -f %s "$e" +%Y-%m-%d)
    day_epoch=$(date -j -f "%Y-%m-%d %H:%M:%S" "$day 00:00:00" +%s)
    next_day=$(date -j -f %s "$((day_epoch + 86400))" +%Y-%m-%d)
    base=$(date -j -f "%Y-%m-%d %H:%M:%S" "$next_day 07:00:00" +%s)
    printf '%s' "$((base + RANDOM % 5401))"
  elif ((h < 7)); then
    day=$(date -j -f %s "$e" +%Y-%m-%d)
    base=$(date -j -f "%Y-%m-%d %H:%M:%S" "$day 07:00:00" +%s)
    printf '%s' "$((base + RANDOM % 5401))"
  else
    printf '%s' "$e"
  fi
}

compute_smoothed_commit_epoch() {
  local now_hour now_min now_minutes
  now_hour=$((10#$(date +%H)))
  now_min=$((10#$(date +%M)))
  now_minutes=$((now_hour * 60 + now_min))
  ((now_minutes >= 30 && now_minutes < 420)) || return 0

  local head_epoch
  head_epoch=$(git log -1 --format=%ct 2>/dev/null) || return 0
  [[ -n "$head_epoch" ]] || return 0

  local today today_epoch yesterday prev_day_1500_epoch anchor_epoch
  today=$(date +%Y-%m-%d)
  today_epoch=$(date -j -f "%Y-%m-%d %H:%M:%S" "$today 00:00:00" +%s)
  yesterday=$(date -j -f %s "$((today_epoch - 86400))" +%Y-%m-%d)
  prev_day_1500_epoch=$(date -j -f "%Y-%m-%d %H:%M:%S" "$yesterday 15:00:00" +%s)

  if ((head_epoch >= today_epoch)); then
    # last commit itself landed after midnight (or in the future): recover with a morning anchor
    local morning_start morning_end
    morning_start=$(date -j -f "%Y-%m-%d %H:%M:%S" "$today 07:00:00" +%s)
    morning_end=$(date -j -f "%Y-%m-%d %H:%M:%S" "$today 08:30:00" +%s)
    anchor_epoch=$((morning_start + RANDOM % (morning_end - morning_start + 1)))
  elif ((head_epoch < prev_day_1500_epoch)); then
    local afternoon_end
    afternoon_end=$(date -j -f "%Y-%m-%d %H:%M:%S" "$yesterday 17:00:00" +%s)
    anchor_epoch=$((prev_day_1500_epoch + RANDOM % (afternoon_end - prev_day_1500_epoch + 1)))
  else
    anchor_epoch=$head_epoch
  fi

  # 15-70 minutes after the anchor, kept strictly after the parent and off-night
  local smoothed=$((anchor_epoch + 900 + RANDOM % 3301))
  ((smoothed > head_epoch)) || smoothed=$((head_epoch + 900 + RANDOM % 3301))
  smoothed=$(snap_epoch_out_of_night "$smoothed")
  printf '%s' "$smoothed"
}

smoothed_epoch="" commit_date="" commit_in_future=false
smoothed_epoch=$(compute_smoothed_commit_epoch)
if [[ -n "$smoothed_epoch" ]]; then
  commit_date=$(date -j -f %s "$smoothed_epoch" "+%Y-%m-%dT%H:%M:%S")
fi
# ─────────────────────────────────────────────────────────────────────────────

if [[ -n "$commit_date" ]]; then
  run_git_commit_quiet "committing" env GIT_AUTHOR_DATE="$commit_date" GIT_COMMITTER_DATE="$commit_date" git commit --no-verify -m "$msg"
else
  run_git_commit_quiet "committing" git commit --no-verify -m "$msg"
fi
ok "committed"

if ((${#remaining[@]} > 0)); then
  next_args=()
  $yes && next_args+=(-y)
  $no_push && next_args+=(--no-push)
  $no_test && next_args+=(--no-test)
  $force && next_args+=(--force)
  # The destination forwards explicitly rather than being re-derived, so a
  # split plan neither acquires a pull request mid-chain nor loses one. Any
  # branch already exists by now, so GIT_AUTO_COMMIT_ON_BRANCH tells the next
  # run to commit onto it rather than cut another one, and the last run in the
  # chain is the one that opens the PR.
  if $open_pr; then
    next_args+=(-pr)
  elif $new_branch; then
    next_args+=(-b)
  else
    next_args+=(--no-pr)
  fi
  exec env GIT_AUTO_COMMIT_RUNTIME_READY=1 GIT_AUTO_COMMIT_PLAN="$(plan_sig "${remaining[@]}")" \
    GIT_AUTO_COMMIT_ON_BRANCH="$($new_branch && echo 1 || echo 0)" \
    "$0" "${next_args[@]+"${next_args[@]}"}"
fi

# A commit the smoother rolled into tomorrow morning is in the future; pushing
# it would publish a timestamp that has not happened yet, so it stays local.
commit_in_future=false
head_committer_epoch=$(git log -1 --format=%ct 2>/dev/null || printf '0')
((head_committer_epoch > $(date +%s))) && commit_in_future=true

# ── offer to push if a remote exists ─────────────────────────────────────────
if $commit_in_future; then
  skip "commit timestamp is in the future; keeping this local (not pushing)"
elif $no_push; then
  skip "push skipped (--no-push)"
else
  # The pre-push gate already ran this session (or was explicitly skipped via
  # --no-test/--force), so skip hook verification on the real push.
  if $yes; then
    push_if_remote false true
  else
    push_if_remote true true
  fi
fi
# ─────────────────────────────────────────────────────────────────────────────

# ── protected branch: move the unpushed commits onto a PR branch ────────────
if [[ -n "${protected_branch:-}" ]]; then
  pr_branch=$(branch_name_from_message "$msg")
  [[ -n "$pr_branch" ]] || die "could not derive a branch name from: $msg"
  run_quiet "branch $pr_branch" git switch -c "$pr_branch" || die "could not create branch $pr_branch"
  git branch -f "$protected_branch" "$protected_upstream"
  run_quiet "push" git push --no-verify -u "$protected_remote" "HEAD:refs/heads/$pr_branch" || die "push failed"
  ok "pushed $pr_branch; $protected_branch reset to $protected_upstream"
  open_pr=true
fi
# ─────────────────────────────────────────────────────────────────────────────

# ── open the pull request ────────────────────────────────────────────────────
# Only after the branch actually reached the remote: gh has nothing to open a PR
# from otherwise, and a failed or declined push is not a reason to guess.
if $open_pr; then
  if ! git rev-parse --verify --quiet @{u} >/dev/null; then
    skip "branch not pushed; no pull request opened"
  else
    pr_title=${msg%%$'\n'*}
    pr_body=${msg#"$pr_title"}
    pr_body=${pr_body#$'\n'}
    if $yes || confirm "Open a pull request for $pr_branch?"; then
      pr_out=$(mktemp "${TMPDIR:-/tmp}/git-auto-commit-pr.XXXXXX")
      run_capture_quiet "pull request" "$pr_out" gh pr create --head "$pr_branch" \
        --title "$pr_title" --body "$pr_body" || {
        rm -f "$pr_out"
        die "gh pr create failed"
      }
      ok "pull request opened"
      say "  $(style_text strong "$(grep -o 'https://[^[:space:]]*' "$pr_out" | tail -1)")"
      rm -f "$pr_out"
    else
      skip "no pull request opened"
    fi
  fi
fi
# ─────────────────────────────────────────────────────────────────────────────

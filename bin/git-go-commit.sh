#!/usr/bin/env bash
# git-go-commit — conventional commit from staged diff (llm), then commit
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
# shellcheck source=.cli-common.sh
source "$_BIN/.cli-common.sh"

yes=false print_only=false
git_progress_state_reset

usage() {
  say "Usage: git-go-commit [-y] [-n] [-h]"
  say "  -y commit without prompt · -n message only"
  exit "${1:-0}"
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    -y | --yes) yes=true ;;
    -n | --print) print_only=true ;;
    -h | --help) usage 0 ;;
    *) die "unknown option: $1" ;;
  esac
  shift
done

require_cmd llm
git rev-parse --git-dir >/dev/null 2>&1 || die "not a git repository"
git_progress_log detect "repository ready" false 1 5
if [[ "${GIT_GO_RUNTIME_READY:-}" != 1 ]]; then
  git_progress_log runtime "preparing runtime" false 2 5
  prepare_repo_runtime . "$yes" >/dev/null 2>&1
fi

count_paths() {
  local input=${1:-}
  [[ -z "$input" ]] && {
    printf '0'
    return 0
  }
  printf '%s\n' "$input" | awk 'NF {count++} END {print count+0}'
}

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
  local label=$1 input=${2:-}
  [[ -n "$input" ]] || return 0
  say "$(style_text strong "$label:")"
  while IFS= read -r path; do
    [[ -n "$path" ]] || continue
    say "  $(format_faint_path_tail "$path")"
  done < <(printf '%s\n' "$input")
}

pluralize() {
  local count=$1 singular=$2 plural=${3:-${2}s}
  if [[ "$count" == "1" ]]; then
    printf '%s %s' "$count" "$singular"
  else
    printf '%s %s' "$count" "$plural"
  fi
}

# ── auto-stage if nothing is staged ──────────────────────────────────────────
if [[ -z "$(git diff --cached --name-only)" ]]; then
  git_progress_log stage "auto-staging tracked and untracked changes" false 3 5
  deleted=$(git ls-files --deleted)
  mods=$(git diff --name-only --diff-filter=M)
  new_files=$(git ls-files --others --exclude-standard)
  deleted_count=$(count_paths "$deleted")
  mods_count=$(count_paths "$mods")
  new_count=$(count_paths "$new_files")

  [[ -n "$deleted" || -n "$mods" || -n "$new_files" ]] || die "nothing to stage or commit"

  if [[ -n "$deleted" ]]; then
    show_path_list "Deletions ($(pluralize "$deleted_count" file))" "$deleted"
    if $yes || confirm "Stage $(pluralize "$deleted_count" deletion deletions)?"; then
      printf '%s\n' "$deleted" | while IFS= read -r path; do
        [[ -n "$path" ]] || continue
        git add -A -- "$path"
      done
      ok "staged $(pluralize "$deleted_count" deletion deletions)"
    else
      skip "skipped deletions"
    fi
  fi

  if [[ -n "$mods" ]]; then
    show_path_list "Modifications ($(pluralize "$mods_count" file))" "$mods"
    if $yes || confirm "Stage $(pluralize "$mods_count" modification modifications)?"; then
      printf '%s\n' "$mods" | while IFS= read -r path; do
        [[ -n "$path" ]] || continue
        git add -- "$path"
      done
      ok "staged $(pluralize "$mods_count" modification modifications)"
    else
      skip "skipped modifications"
    fi
  fi

  if [[ -n "$new_files" ]]; then
    show_path_list "New Files ($(pluralize "$new_count" file))" "$new_files"
    if $yes || confirm "Stage $(pluralize "$new_count" new file "new files")?"; then
      run_quiet "staging new files" bash -c 'git ls-files --others --exclude-standard -z | xargs -0 git add --'
      ok "staged $(pluralize "$new_count" new file "new files")"
    else
      skip "skipped new files"
    fi
  fi

  [[ -n "$(git diff --cached --name-only)" ]] || die "nothing staged"
fi
# ─────────────────────────────────────────────────────────────────────────────

# ── generate diff context ────────────────────────────────────────────────────
git_progress_log suggest "building diff context" false 4 5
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

  # Get diff stats for this file
  lines=0 bytes=0
  if read -r lines bytes < <(git diff --cached -- "$file" | wc -l -c); then
    lines=${lines:-0}
    bytes=${bytes:-0}
  else
    lines=0
    bytes=0
  fi

  if ((lines > MAX_FILE_LINES || bytes > MAX_FILE_BYTES)); then
    file_diff=$(git diff --cached -- "$file" | head -n "$MAX_FILE_LINES" | head -c "$MAX_FILE_BYTES")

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
    file_diff=$(git diff --cached -- "$file")
  fi

  diff_content+="$file_diff"$'\n\n'
done

# Enforce hard total byte limit on diff_content
if ((${#diff_content} > MAX_TOTAL_BYTES)); then
  truncated_total=true
  diff_content=$(printf '%s' "$diff_content" | head -c "$MAX_TOTAL_BYTES")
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

out=$(mktemp "${TMPDIR:-/tmp}/git-go-commit.XXXXXX")
in=$(mktemp "${TMPDIR:-/tmp}/git-go-commit-input.XXXXXX")
git_progress_log suggest "requesting commit message" true 5 5
{
  printf -- '--- Diff Stat ---\n%s\n\n' "$stat_output"
  printf -- '--- Diff ---\n%s\n' "$diff_content"
} >"$in"
run_capture_quiet "suggest" "$out" sh -c 'cat "$1" | llm "$2"' sh "$in" "$PROMPT" || {
  cat "$out" >&2
  rm -f "$out" "$in"
  die "llm failed"
}
msg=$(cat "$out")
rm -f "$out" "$in"

msg="${msg//$'\r'/}"
msg="${msg#"${msg%%[![:space:]]*}"}"
msg="${msg%"${msg##*[![:space:]]}"}"
[[ -n "$msg" ]] || die "empty commit message from llm"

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
        tmp=$(mktemp "${TMPDIR:-/tmp}/git-go-commit.XXXXXX")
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

run_git_commit_quiet "committing" git commit -m "$msg"
ok "committed"

# ── offer to push if a remote exists ─────────────────────────────────────────
if $yes; then
  push_if_remote false
else
  push_if_remote true
fi
# ─────────────────────────────────────────────────────────────────────────────

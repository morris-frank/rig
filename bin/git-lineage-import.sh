#!/usr/bin/env bash
# git lineage-import — import a folder into a git repo with date-ordered commits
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

quiet=false
verbose=false
yes=false
dry_run=false
repo_mode=ask
max_size_mb=25
root_dir=$(pwd)
run_log_path=

usage() {
  cat <<'EOF'
Usage:
  git lineage-import [--max-size-mb <n>] [--append|--replace] [--dry-run] [-y] [-q|-v]

Behavior:
  Run inside the folder you want to import.
  - Files whose basename starts with yyyy-mm-dd are committed one by one in date order.
  - Same-day ties are ordered by relative path.
  - Files without a leading date are committed together in one final "as of now" commit.
  - Files larger than the max size are skipped.

Options:
  --max-size-mb <n>  Skip files larger than n megabytes. Default: 25. Use 0 to disable.
  --append           Reuse an existing .git repository without prompting.
  --replace          Delete and recreate an existing .git repository without prompting.
  --dry-run          Print the planned actions without changing .git state.
  -y, --yes          Skip confirmation prompts where applicable.
  -q, --quiet        Reduce progress output.
  -v, --verbose      Show git output directly.
  -h, --help         Show this help.
EOF
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --max-size-mb)
      [[ $# -ge 2 ]] || die "--max-size-mb requires a value"
      max_size_mb=$2; shift 2 ;;
    --append)  repo_mode=append; shift ;;
    --replace) repo_mode=replace; shift ;;
    --dry-run) dry_run=true; shift ;;
    -y|--yes)  yes=true; shift ;;
    -q|--quiet)   quiet=true; shift ;;
    -v|--verbose) verbose=true; shift ;;
    -h|--help) usage; exit 0 ;;
    *) die "unknown argument: $1" ;;
  esac
done

[[ $max_size_mb =~ ^[0-9]+$ ]] || die "--max-size-mb must be a non-negative integer"

require_cmd git find sort date

# ── helpers ───────────────────────────────────────────────────────────────────

declare -a run_log_lines=()

record_log() { run_log_lines+=("$1"); }

write_run_log() {
  [[ -n ${run_log_path:-} ]] || return 0
  {
    printf '[%s] git-lineage-import\n' "$(date '+%Y-%m-%dT%H:%M:%S%z')"
    if ((${#run_log_lines[@]} > 0)); then
      printf '%s\n' "${run_log_lines[@]}"
    else
      printf 'no warnings\n'
    fi
  } >"$run_log_path"
}

is_valid_date() {
  local value=$1
  [[ $value =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}$ ]] || return 1
  date -j -f "%Y-%m-%d" "$value" "+%Y-%m-%d" >/dev/null 2>&1 ||
    date -d "$value" "+%Y-%m-%d" >/dev/null 2>&1
}

extract_date() {
  local stripped=${1#"${1%%[0-9]*}"}
  [[ $stripped =~ ^([0-9]{4}-[0-9]{2}-[0-9]{2}) ]] && printf '%s' "${BASH_REMATCH[1]}"
}

looks_like_date_prefix() {
  local stripped=${1#"${1%%[0-9]*}"}
  [[ $stripped =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2} ]]
}

tracked_changes_present() {
  ! git diff --quiet --ignore-submodules -- || ! git diff --cached --quiet --ignore-submodules --
}

is_tracked() {
  git ls-files --error-unmatch -- "$1" >/dev/null 2>&1
}

commit_if_staged() {
  local message=$1
  git diff --cached --quiet --ignore-submodules -- && return 1
  run_quiet "commit" git -c commit.verbose=false commit -q -m "$message"
}

choose_repo_mode() {
  if [[ ! -d .git ]]; then echo init; return; fi
  case "$repo_mode" in
    append|replace) echo "$repo_mode"; return ;;
    ask) ;;
    *) die "unknown repo mode: $repo_mode" ;;
  esac
  [[ -t 0 ]] || die ".git already exists; rerun with --append or --replace"
  while true; do
    printf '%b.git already exists. Append or replace? [a/r] %b' "${C_y}?${C_x} " "${C_x}" >&2
    local ans; read -r ans </dev/tty || ans=
    case "$(printf '%s' "$ans" | tr '[:upper:]' '[:lower:]')" in
      a|append) echo append; return ;;
      r|replace) echo replace; return ;;
    esac
  done
}

setup_repo() {
  local mode=$1
  case "$mode" in
    init)
      say_quiet "Initializing Git repo in $root_dir"
      confirm_yes "$yes"
      git init -q
      ;;
    append)
      git rev-parse --is-inside-work-tree >/dev/null 2>&1 || die "existing .git is not usable"
      tracked_changes_present && die "tracked changes present; commit or discard before appending"
      say_quiet "Appending to existing Git repo in $root_dir"
      ;;
    replace)
      say_quiet "Replacing existing Git repo in $root_dir"
      confirm_yes "$yes"
      rm -rf .git
      git init -q
      ;;
    *)
      die "unsupported setup mode: $mode"
      ;;
  esac
  run_log_path="$root_dir/.git/lineage-import.log"
}

# ── scan files ────────────────────────────────────────────────────────────────

size_limit_bytes=0
[[ $max_size_mb -gt 0 ]] && size_limit_bytes=$((max_size_mb * 1024 * 1024))

declare -a dated_events=()
declare -a undated_files=()
declare -a skipped_files=()
declare -a skipped_invalid_dates=()
declare -a skipped_ignored_files=()

while IFS= read -r rel_path; do
  [[ -n $rel_path ]] || continue
  if git check-ignore -q --no-index -- "$rel_path" 2>/dev/null; then
    skipped_ignored_files+=("$rel_path")
    record_log "skipped ignored path: $rel_path"
    continue
  fi
  local_path=$root_dir/$rel_path
  file_sz=$(file_size "$local_path")
  if [[ $size_limit_bytes -gt 0 && $file_sz -gt $size_limit_bytes ]]; then
    skipped_files+=("$rel_path")
    continue
  fi
  base_name=$(basename "$rel_path")
  if file_date=$(extract_date "$base_name") && [[ -n "$file_date" ]]; then
    if is_valid_date "$file_date"; then
      dated_events+=("$file_date"$'\t'"$rel_path")
    else
      skipped_invalid_dates+=("$rel_path")
      record_log "skipped invalid date: $rel_path"
    fi
  elif looks_like_date_prefix "$base_name"; then
    skipped_invalid_dates+=("$rel_path")
    record_log "skipped invalid date: $rel_path"
  else
    undated_files+=("$rel_path")
  fi
done < <(
  find . -path './.git' -prune -o -type f -print |
    sed 's#^\./##' |
    LC_ALL=C sort
)

if ((${#dated_events[@]} == 0 && ${#undated_files[@]} == 0)); then
  die "no importable files found under $root_dir"
fi

declare -a sorted_dated_events=()
while IFS= read -r line; do
  [[ -n $line ]] && sorted_dated_events+=("$line")
done < <(printf '%s\n' "${dated_events[@]}" | LC_ALL=C sort -t $'\t' -k1,1 -k2,2)

repo_action=$(choose_repo_mode)

# ── dry-run output ────────────────────────────────────────────────────────────

if [[ $dry_run == true ]]; then
  printf 'repo_mode\t%s\n' "$repo_action"
  for event in "${sorted_dated_events[@]+"${sorted_dated_events[@]}"}"; do
    IFS=$'\t' read -r event_date event_path <<<"$event"
    printf 'dated\t%s\t%s\n' "$event_date" "$event_path"
  done
  for rel_path in "${undated_files[@]+"${undated_files[@]}"}"; do
    printf 'undated\tnow\t%s\n' "$rel_path"
  done
  for rel_path in "${skipped_files[@]+"${skipped_files[@]}"}"; do
    printf 'skipped\tsize\t%s\n' "$rel_path"
  done
  for rel_path in "${skipped_invalid_dates[@]+"${skipped_invalid_dates[@]}"}"; do
    printf 'skipped\tinvalid-date\t%s\n' "$rel_path"
  done
  for rel_path in "${skipped_ignored_files[@]+"${skipped_ignored_files[@]}"}"; do
    printf 'skipped\tignored\t%s\n' "$rel_path"
  done
  exit 0
fi

# ── import ────────────────────────────────────────────────────────────────────

setup_repo "$repo_action"

dated_commits=0
for event in "${sorted_dated_events[@]+"${sorted_dated_events[@]}"}"; do
  IFS=$'\t' read -r event_date event_path <<<"$event"
  git add -- "$event_path"
  if GIT_AUTHOR_DATE="${event_date}T12:00:00" GIT_COMMITTER_DATE="${event_date}T12:00:00" \
    commit_if_staged "$event_path ($event_date)"; then
    ((dated_commits++))
    say_quiet "committed $event_path ($event_date)"
  else
    warn "no staged change for $event_path — skipped"
  fi
done

for rel_path in "${undated_files[@]+"${undated_files[@]}"}"; do
  is_tracked "$rel_path" || git add -- "$rel_path"
done

undated_commit=false
if commit_if_staged "undated files ($(date '+%Y-%m-%d'))"; then
  undated_commit=true
  say_quiet "committed undated files as of now"
fi

[[ ${#skipped_files[@]} -eq 0 ]] ||
  warn "skipped ${#skipped_files[@]} file(s) larger than ${max_size_mb}MB"
[[ ${#skipped_invalid_dates[@]} -eq 0 ]] ||
  warn "skipped ${#skipped_invalid_dates[@]} file(s) with invalid date-like names"
[[ ${#skipped_ignored_files[@]} -eq 0 ]] ||
  warn "skipped ${#skipped_ignored_files[@]} git-ignored file(s)"

write_run_log
[[ -z ${run_log_path:-} ]] || say_quiet "log: $run_log_path"

ok "$dated_commits dated commit(s); undated batch: $undated_commit"

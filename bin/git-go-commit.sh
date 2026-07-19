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
enable_git_go_error_report

yes=false print_only=false no_push=false no_test=false force=false
git_progress_state_reset

usage() {
  say "Usage: git-go-commit [-y] [-n] [--no-push] [--no-test] [-f] [-h]"
  say "  -y commit without prompt · -n message only · --no-push skip pushing"
  say "  --no-test skip pre-push + test gate (still run pre-commit hooks)"
  say "  -f/--force skip all hooks and tests"
  exit "${1:-0}"
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    -y | --yes) yes=true ;;
    -n | --print) print_only=true ;;
    --no-push) no_push=true ;;
    --no-test | --skip-test | --skip-tests) no_test=true ;;
    -f | --force) force=true ;;
    -h | --help) usage 0 ;;
    *) die "unknown option: $1" ;;
  esac
  shift
done

require_cmd llm
git rev-parse --git-dir >/dev/null 2>&1 || die "not a git repository"
cd "$(git rev-parse --show-toplevel)"
git_progress_log detect "repository ready" false 1 7
if [[ "${GIT_GO_RUNTIME_READY:-}" != 1 ]]; then
  git_progress_log runtime "preparing runtime" false 2 7
  prepare_repo_runtime . "$yes" >/dev/null 2>&1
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
# handed forward via GIT_GO_COMMIT_PLAN, so each commit still gets its own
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
[[ -n "$present" ]] || die "nothing to stage or commit"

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
if [[ -n "${GIT_GO_COMMIT_PLAN:-}" ]]; then
  # continuation of an earlier split — take the remaining groups verbatim
  IFS='|' read -ra PLAN <<<"$GIT_GO_COMMIT_PLAN"
elif $print_only; then
  # message only: reflect whatever is already staged, else everything
  if $staged_present; then PLAN=("S"); else build_plan all; fi
elif ((${#present} >= 2)) && [[ -t 0 ]]; then
  git_progress_log stage "choosing commit split" false 3 7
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

git_progress_log stage "staging $(describe_group "$this_group")" false 3 7
stage_bucket_group "$this_group"

staged_now=()
while IFS= read -r -d '' path; do staged_now+=("$path"); done < <(git diff --cached --name-only -z)
((${#staged_now[@]} > 0)) || die "nothing staged"
show_path_list "Staging $(describe_group "$this_group") ($(pluralize "${#staged_now[@]}" file))" "${staged_now[@]}"
# ─────────────────────────────────────────────────────────────────────────────

# ── pre-commit on staged files (fail before LLM) ─────────────────────────────
if $force; then
  git_progress_log hooks "skipping pre-commit hooks (--force)" false 4 7
  warn "skipping pre-commit hooks (--force)"
else
  git_progress_log hooks "running pre-commit on staged files" false 4 7
  run_pre_commit_on_staged "$yes" "$preserve_for_later" || die "pre-commit failed"
fi
# ─────────────────────────────────────────────────────────────────────────────

# ── full push/test gate (fail before LLM and commit) ─────────────────────────
if $force || $no_test; then
  git_progress_log gate "skipping pre-push and tests ($($force && echo --force || echo --no-test))" false 5 7
  warn "skipping pre-push and test gate ($($force && echo --force || echo --no-test))"
else
  git_progress_log gate "running pre-push and tests" false 5 7
  run_full_flow_gate || die "full-flow gate failed"
fi
# ─────────────────────────────────────────────────────────────────────────────

# ── generate diff context ────────────────────────────────────────────────────
git_progress_log suggest "building diff context" false 6 7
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
  lines_tmp=$(mktemp "${TMPDIR:-/tmp}/git-go-commit-lines.XXXXXX")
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

  diff_tmp=$(mktemp "${TMPDIR:-/tmp}/git-go-commit-diff.XXXXXX")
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
  total_tmp=$(mktemp "${TMPDIR:-/tmp}/git-go-commit-total.XXXXXX")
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

out=$(mktemp "${TMPDIR:-/tmp}/git-go-commit.XXXXXX")
in=$(mktemp "${TMPDIR:-/tmp}/git-go-commit-input.XXXXXX")
git_progress_log suggest "requesting commit message" true 7 7
{
  printf -- '--- Diff Stat ---\n%s\n\n' "$stat_output"
  printf -- '--- Diff ---\n%s\n' "$diff_content"
} >"$in"

# Strip invalid UTF-8 before handing the diff to llm: a stray non-UTF-8 byte in
# a staged file (or a binary blob) otherwise crashes llm's stdin decode. macOS
# `iconv -f utf-8 -t utf-8 -c` is unreliable here — it passes trailing invalid
# lead bytes through and exits non-zero — so scrub with Python, falling back to
# iconv only when python3 is unavailable.
clean=$(mktemp "${TMPDIR:-/tmp}/git-go-commit-clean.XXXXXX")
if command -v python3 >/dev/null 2>&1; then
  python3 -c 'import sys; sys.stdout.buffer.write(open(sys.argv[1], "rb").read().decode("utf-8", "ignore").encode("utf-8"))' "$in" >"$clean"
else
  iconv -f utf-8 -t utf-8 -c "$in" >"$clean" 2>/dev/null || true
fi

run_capture_quiet "suggest" "$out" sh -c 'llm "$2" <"$1"' sh "$clean" "$PROMPT" || {
  rm -f "$out" "$in" "$clean"
  git_go_error_report 1 "$LINENO" "llm failed"
}
msg=$(cat "$out")
rm -f "$out" "$in" "$clean"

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

# ── off-hours commit timestamp smoothing ─────────────────────────────────────
# Late-night runs (00:30-07:00) get their commit date smoothed onto a plausible
# daytime anchor instead of the real wall-clock time. The result is guaranteed
# strictly after the parent and outside the night window [22:00, 07:00); a burst
# that overflows the evening rolls to the next morning, and git-go-retime (run
# after the commit) re-lays such an overflowing chain back across daytime.
#
# "Don't smooth" is signalled by printing nothing and returning 0 — never by a
# non-zero return. This runs inside a command-substitution subshell that (under
# `set -E`) inherits the ERR trap, and bash does not suppress that trap for a
# non-zero return there even in an `if` condition, so a `return 1` would trip
# git_go_error_report and print a spurious "git-go failed" warning.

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
  git_progress_log stage "remaining changes; starting next commit run" true
  next_args=()
  $yes && next_args+=(-y)
  $no_push && next_args+=(--no-push)
  $no_test && next_args+=(--no-test)
  $force && next_args+=(--force)
  exec env GIT_GO_RUNTIME_READY=1 GIT_GO_COMMIT_PLAN="$(plan_sig "${remaining[@]}")" \
    git-go-commit "${next_args[@]+"${next_args[@]}"}"
fi

# ── auto-realign any off-hours drift before deciding to push ─────────────────
# The smoother guards each commit on its own; a burst can still overflow into the
# night or the future. git-go-retime re-lays the unpushed chain across daytime
# (a no-op when it is already clean), so the pushed history stays ordered.
if [[ -n "$smoothed_epoch" ]] && command -v git-go-retime >/dev/null 2>&1; then
  git-go-retime -y --quiet . || warn "git-go-retime failed; leaving timestamps as-is"
fi
# recompute future-ness from the (possibly realigned) HEAD
commit_in_future=false
head_committer_epoch=$(git log -1 --format=%ct 2>/dev/null || printf '0')
((head_committer_epoch > $(date +%s))) && commit_in_future=true
# ─────────────────────────────────────────────────────────────────────────────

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

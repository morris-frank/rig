#!/usr/bin/env bash
# git-prune — branch/worktree status and pruner, cross-checked against GitHub
#
# Standalone on purpose: the handful of gum/logging helpers it needs are inlined
# below rather than sourced from .cli-common.sh, so this file is the whole tool.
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
  # input queue and the line discipline prints them. Hold echo off across the
  # spinner, then discard what the terminal answered. Type-ahead typed at a
  # spinner goes with it, deliberately — the alternative is handing a reply
  # nobody read to the next `read` as if it were input.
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

run_quiet() {
  local title=$1
  shift
  local log
  log=$(mktemp "${TMPDIR:-/tmp}/git-prune-run.XXXXXX")
  if cli_can_gum; then
    cli_gum_spin --title "$title" --show-error -- sh -c 'out=$1; shift; "$@" >"$out" 2>&1' sh "$log" "$@" ||
      {
        warn "$title failed"
        [[ -s "$log" ]] && cat "$log" >&2
        rm -f "$log"
        return 1
      }
  else
    "$@" >"$log" 2>&1 || {
      warn "$title failed"
      [[ -s "$log" ]] && cat "$log" >&2
      rm -f "$log"
      return 1
    }
  fi
  rm -f "$log"
}
# ──────────────────────────────────────────────────────────────────────────────

yes=false
dry_run=false
fetch=true
STALE_AFTER=$((2 * 86400)) # -y drops clean unknown-origin work idle this long

usage() {
  say "Usage: git-prune [-y] [-n] [--no-fetch] [-h]"
  say "  Cross-check local branches/worktrees against GitHub, then prune"
  say "  -y  non-interactive: the safe automatic cleanup (merged/closed PRs,"
  say "      upstream gone), plus clean unknown-origin branches/worktrees idle"
  say "      for 2+ days; open PRs, dirty, recent and locked ones are kept"
  say "  without -y, open-PR and unknown-origin ones are asked about"
  say "  interactively, or left alone when there is no tty"
  say "  -n  dry run — show what would happen, change nothing"
  say "  --no-fetch  skip 'git fetch --prune' before scanning"
  say "  -h  show this help"
  exit "${1:-0}"
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    -y | --yes) yes=true ;;
    -n | --dry-run) dry_run=true ;;
    --no-fetch) fetch=false ;;
    -h | --help) usage 0 ;;
    -*) die "unknown option: $1" ;;
    *) die "unexpected argument: $1" ;;
  esac
  shift
done

require_cmd git
git rev-parse --git-dir >/dev/null 2>&1 || die "not a git repository"

now=$(date +%s)

relative_time() {
  local diff=$1
  ((diff < 0)) && diff=0
  if ((diff < 60)); then
    printf '%ds ago' "$diff"
  elif ((diff < 3600)); then
    printf '%dm ago' "$((diff / 60))"
  elif ((diff < 86400)); then
    printf '%dh ago' "$((diff / 3600))"
  elif ((diff < 604800)); then
    printf '%dd ago' "$((diff / 86400))"
  elif ((diff < 2629800)); then
    printf '%dw ago' "$((diff / 604800))"
  else
    printf '%dmo ago' "$((diff / 2629800))"
  fi
}

# ── locate the main worktree and switch to it ────────────────────────────────
main_worktree=$(git worktree list --porcelain | awk '/^worktree /{print $2; exit}')
[[ -n "$main_worktree" ]] || die "could not determine main worktree"
cd "$main_worktree"
$dry_run || clear_stale_index_lock

primary_branch=""
if remote_head=$(git symbolic-ref --quiet --short refs/remotes/origin/HEAD 2>/dev/null); then
  primary_branch=${remote_head#origin/}
fi
if [[ -z "$primary_branch" ]]; then
  for candidate in main master; do
    git show-ref --verify --quiet "refs/heads/$candidate" && primary_branch=$candidate && break
  done
fi
[[ -n "$primary_branch" ]] || warn "could not determine primary branch (no origin/HEAD, no main/master)"

current_branch=$(git -C "$main_worktree" rev-parse --abbrev-ref HEAD 2>/dev/null || printf 'HEAD')
if [[ -n "$primary_branch" && "$current_branch" != "$primary_branch" ]]; then
  if git -C "$main_worktree" diff --quiet 2>/dev/null && git -C "$main_worktree" diff --cached --quiet 2>/dev/null; then
    if $dry_run; then
      say "$(style_text faint "[dry-run] would switch $main_worktree to $primary_branch")"
    else
      run_quiet "switching to $primary_branch" git -C "$main_worktree" checkout "$primary_branch" ||
        warn "could not switch to $primary_branch"
    fi
  else
    warn "main worktree is dirty; staying on $current_branch instead of $primary_branch"
  fi
else
  [[ -n "$primary_branch" ]] && ok "already on $primary_branch"
fi

# ── fetch + prune stale worktree admin entries ───────────────────────────────
if $fetch; then
  remote_name=$(git remote 2>/dev/null | head -1 || true)
  if [[ -n "$remote_name" ]]; then
    run_quiet "fetch --prune" git fetch --prune --no-write-fetch-head "$remote_name" || warn "fetch failed; continuing with local state"
  fi
fi

if $dry_run; then
  stale_admin=$(git worktree prune --dry-run --verbose 2>/dev/null || true)
  [[ -n "$stale_admin" ]] && say "$(style_text faint "[dry-run] would prune stale worktree entries:")" && say "$stale_admin"
else
  git worktree prune 2>/dev/null || true
fi

# ── GitHub cross-check availability ──────────────────────────────────────────
have_gh=false
gh_repo=""
if command -v gh >/dev/null 2>&1; then # repo view fails unauthenticated too
  gh_repo=$(gh repo view --json nameWithOwner -q .nameWithOwner 2>/dev/null || true)
  [[ -n "$gh_repo" ]] && have_gh=true
fi
$have_gh || warn "gh not available/authenticated; every non-primary branch will be treated as best-guess"

require_cmd jq
$have_gh && require_cmd gh

# pr_lookup <branch> — prints "state<TAB>title<TAB>url", or nothing if no PR / no gh
pr_lookup() {
  local branch=$1 json
  $have_gh || return 0
  json=$(gh pr list --repo "$gh_repo" --head "$branch" --state all \
    --json state,title,url --limit 1 2>/dev/null) || return 0
  [[ "$json" == "[]" || -z "$json" ]] && return 0
  printf '%s\t%s\t%s\n' \
    "$(jq -r '.[0].state' <<<"$json")" \
    "$(jq -r '.[0].title' <<<"$json")" \
    "$(jq -r '.[0].url' <<<"$json")"
}

# upstream_gone <branch> — true if the branch has a recorded upstream that no
# longer exists (git branch -vv marks it "gone"; only reliable after a fetch --prune)
upstream_gone() {
  local branch=$1
  git for-each-ref --format='%(upstream:track)' "refs/heads/$branch" 2>/dev/null | grep -q gone
}

# ── source guess: crude pattern match on branch name / worktree dir ─────────
guess_source() {
  local branch=$1 path=${2:-} needle hay
  hay=$(printf '%s %s' "$branch" "$(basename "${path:-}")" | tr '[:upper:]' '[:lower:]')
  for needle in claude codex cursor copilot devin aider windsurf cody gemini jules replit cline amp sourcegraph opencode chatgpt; do
    [[ "$hay" == *"$needle"* ]] && printf '%s\n' "$needle" && return 0
  done
  printf '%s\n' "unknown"
}

is_dirty() {
  local path=$1
  [[ -d "$path" ]] || return 1
  ! git -C "$path" diff --quiet 2>/dev/null ||
    ! git -C "$path" diff --cached --quiet 2>/dev/null ||
    [[ -n "$(git -C "$path" ls-files -o --exclude-standard 2>/dev/null)" ]]
}

# ── enumerate worktrees into a TAB-records file: path, branch, locked ───────
# (a plain records file, not an associative array, to stay compatible with
# macOS's stock bash 3.2)
worktree_records=$(mktemp "${TMPDIR:-/tmp}/git-prune.XXXXXX")
pr_dir=$(mktemp -d "${TMPDIR:-/tmp}/git-prune-pr.XXXXXX")
trap 'rm -rf "$worktree_records" "$pr_dir"' EXIT

wt_path="" wt_branch="" wt_locked=0 wt_head=""
flush_worktree() {
  # recorded even when detached (empty branch) so orphan worktrees are visible below
  if [[ -n "$wt_path" && "$wt_path" != "$main_worktree" ]]; then
    printf '%s\t%s\t%s\t%s\n' "$wt_path" "$wt_branch" "$wt_locked" "$wt_head" >>"$worktree_records"
  fi
  wt_path=""
  wt_branch=""
  wt_locked=0
  wt_head=""
}
while IFS= read -r line; do
  case "$line" in
    "worktree "*)
      flush_worktree
      wt_path=${line#worktree }
      ;;
    "HEAD "*) wt_head=${line#HEAD } ;;
    "branch "*) wt_branch=${line#branch refs/heads/} ;;
    "locked"*) wt_locked=1 ;;
  esac
done < <(git worktree list --porcelain)
flush_worktree

# lookup_worktree <branch> — prints "path<TAB>locked" for that branch's
# worktree, or nothing if it has none
lookup_worktree() {
  awk -F'\t' -v b="$1" '$2 == b { print $1 "\t" $3; exit }' "$worktree_records"
}

# ── enumerate local branches (excluding primary) ─────────────────────────────
branches=()
while IFS= read -r b; do
  [[ -n "$b" && "$b" != "$primary_branch" ]] && branches+=("$b")
done < <(git for-each-ref refs/heads --format='%(refname:short)')

# one gh call per branch is ~0.5s, so look them all up up front, 8 at a time
# (bash 3.2 has no `wait -n`), keyed by index since branch names hold slashes
if $have_gh && ((${#branches[@]} > 0)); then
  i=0
  for branch in "${branches[@]}"; do
    pr_lookup "$branch" >"$pr_dir/$i" &
    i=$((i + 1))
    ((i % 8 == 0)) && wait
  done
  wait
fi

say "$(style_text strong "Branches and worktrees")$(style_text faint " — $main_worktree")"
say ""

deleted_count=0
kept_count=0

# maybe_unlock_worktree <path> <locked> — a locked worktree is often an active
# agent session (Claude/Codex/…), so it is never force-removed silently: with a
# tty, ask before unlocking; without one (or if declined), leave it alone.
# Returns 0 if removal may proceed, 1 if it should be left alone.
maybe_unlock_worktree() {
  local path=$1 locked=$2
  [[ "$locked" == 1 ]] || return 0
  if ! $yes && [[ -t 0 ]] && confirm "Worktree $path is locked (often an active agent session) — unlock and remove anyway?"; then
    git worktree unlock "$path" 2>/dev/null || true
    return 0
  fi
  warn "  worktree $path is locked; leaving it alone"
  return 1
}

# in_use <path> — a worktree mario's work loop fenced (its integrator removes
# those, after checking the lane's ledger), or one some process has its cwd in
# (an agent or shell working there), is never removed: a merged PR does not
# mean nobody is working on that branch name again (2026-10-18, two live lane
# worktrees and their uncommitted edits lost to `gr`).
fence_root="${MARIO_WORKSPACE_ROOT:-$HOME/code}/fences/"
live_cwds=$(lsof -a -d cwd -Fn 2>/dev/null | sed -n 's/^n//p' || true)
in_use() {
  local path=$1
  [[ "$path/" == "$fence_root"* ]] && { warn "  worktree $path is a mario fence; the work loop cleans it"; return 0; }
  if printf '%s\n' "$live_cwds" | awk -v p="$path" '$0 == p || index($0, p "/") == 1 { f=1 } END { exit !f }'; then
    warn "  worktree $path has a process working in it; leaving it alone"
    return 0
  fi
  return 1
}

delete_branch_and_worktree() {
  local branch=$1 path=${2:-} locked=${3:-0} reason=$4
  if [[ -n "$path" ]] && in_use "$path"; then
    kept_count=$((kept_count + 1))
    return 0
  fi
  if $dry_run; then
    if [[ -n "$path" ]]; then
      say "  $(style_text faint "[dry-run] would remove worktree $path and delete branch $branch")"
    else
      say "  $(style_text faint "[dry-run] would delete branch $branch")"
    fi
    return 0
  fi
  if [[ -n "$path" ]]; then
    maybe_unlock_worktree "$path" "$locked" || { warn "  leaving $branch alone too"; return 0; }
    run_quiet "removing worktree $path" git worktree remove --force "$path" ||
      { warn "  could not remove worktree $path; leaving $branch alone"; return 0; }
  fi
  git branch -D "$branch" >/dev/null 2>&1 && ok "  deleted $branch ($reason)"
  deleted_count=$((deleted_count + 1))
}

if ((${#branches[@]} == 0)); then
  say "$(style_text faint "No branches besides ${primary_branch:-HEAD}.")"
  say ""
fi

# bash 3.2 (macOS stock) treats "${branches[@]}" on an empty array as an
# unbound-variable error under set -u, so guard the loop instead of relying on
# the expansion being a no-op
if ((${#branches[@]} > 0)); then
branch_i=-1
for branch in "${branches[@]}"; do
  branch_i=$((branch_i + 1))
  path="" locked=0
  IFS=$'\t' read -r path locked < <(lookup_worktree "$branch") || true
  locked=${locked:-0}
  pr_state="" pr_title="" pr_url=""
  IFS=$'\t' read -r pr_state pr_title pr_url <"$pr_dir/$branch_i" 2>/dev/null || true

  ts=$(git log -1 --format=%ct "$branch" 2>/dev/null || printf '0')
  age_label=$(relative_time $((now - ts)))
  dirty_label="no worktree"
  [[ -n "$path" ]] && { is_dirty "$path" && dirty_label="dirty" || dirty_label="clean"; }
  source_label=$(guess_source "$branch" "$path")

  head_line="$(style_text strong "$branch")$(style_text faint "  ${age_label} · ${dirty_label} · ${source_label}")"
  [[ -n "$path" ]] && head_line+="$(style_text faint "  worktree=$path")"
  [[ "$locked" == 1 ]] && head_line+="$(style_text warning "  locked")"

  case "$pr_state" in
    MERGED | CLOSED)
      say "$head_line"
      say "  $(style_text faint "PR $pr_state: $pr_title ($pr_url)")"
      delete_branch_and_worktree "$branch" "$path" "$locked" "PR $pr_state"
      say ""
      continue
      ;;
    OPEN)
      say "$head_line"
      say "  $(style_text warning "PR OPEN: $pr_title ($pr_url)")"
      if $yes; then
        skip "  kept $branch (-y in use; PR still open)"
        kept_count=$((kept_count + 1))
      elif [[ -t 0 ]]; then
        if confirm "Delete branch $branch (and its worktree)?"; then
          delete_branch_and_worktree "$branch" "$path" "$locked" "PR open, confirmed"
        else
          skip "  kept $branch"
          kept_count=$((kept_count + 1))
        fi
      else
        skip "  no tty; leaving $branch alone (PR still open)"
        kept_count=$((kept_count + 1))
      fi
      say ""
      continue
      ;;
  esac

  # no PR found (or gh unavailable) — fall back to the "upstream gone" signal,
  # then best-guess interactive triage
  if upstream_gone "$branch"; then
    say "$head_line"
    say "  $(style_text faint "no open PR; upstream branch is gone")"
    delete_branch_and_worktree "$branch" "$path" "$locked" "upstream gone"
    say ""
    continue
  fi

  say "$head_line"
  say "  $(style_text faint "no PR found; best guess only")"

  # -y: a clean unknown-origin branch idle for STALE_AFTER is dropped unasked;
  # dirty or recent ones are kept, so -y never blocks and never loses edits
  if $yes && [[ "$dirty_label" != dirty ]] && ((now - ts >= STALE_AFTER)); then
    delete_branch_and_worktree "$branch" "$path" "$locked" "no PR, clean, last commit $age_label"
    say ""
    continue
  fi

  if $yes || [[ ! -t 0 ]]; then
    skip "  kept $branch (unknown origin, no tty/-y in use)"
    kept_count=$((kept_count + 1))
    say ""
    continue
  fi

  if $dry_run; then
    say "  $(style_text faint "[dry-run] would ask what to do with $branch")"
    say ""
    continue
  fi

  if confirm "Delete branch $branch (and its worktree)?"; then
    delete_branch_and_worktree "$branch" "$path" "$locked" "manual choice"
  else
    skip "  kept $branch"
    kept_count=$((kept_count + 1))
  fi
  say ""
done
fi

# ── detached-HEAD worktrees ───────────────────────────────────────────────────
# These have no local branch (e.g. Codex/agent worktrees left in detached HEAD),
# so they're invisible to the branch loop above and have no PR to cross-check —
# best-guess triage only, same as unknown-origin branches.
if [[ -s "$worktree_records" ]] && awk -F'\t' '$2==""{f=1} END{exit !f}' "$worktree_records"; then
  say "$(style_text strong "Detached worktrees")$(style_text faint "  — no local branch, not covered by GitHub PR lookup")"
  say ""
  while IFS=$'\t' read -r o_path o_locked o_head; do
    [[ -n "$o_path" ]] || continue
    ts=$(git -C "$o_path" log -1 --format=%ct 2>/dev/null || printf '0')
    age_label=$(relative_time $((now - ts)))
    o_dirty=false
    is_dirty "$o_path" && o_dirty=true
    if $o_dirty; then dirty_label="dirty"; else dirty_label="clean"; fi
    source_label=$(guess_source "" "$o_path")
    short_head=${o_head:0:8}

    head_line="$(style_text strong "$(basename "$o_path")")$(style_text faint "  detached@${short_head} · ${age_label} · ${dirty_label} · ${source_label}  worktree=$o_path")"
    [[ "$o_locked" == 1 ]] && head_line+="$(style_text warning "  locked")"

    # safe to auto-delete: no uncommitted work, and HEAD is fully contained in
    # the primary branch (an ancestor, not diverged) — nothing would be lost
    merged_into_primary=false
    if [[ -n "$primary_branch" && -n "$o_head" ]] &&
      git -C "$main_worktree" merge-base --is-ancestor "$o_head" "refs/heads/$primary_branch" 2>/dev/null; then
      merged_into_primary=true
    fi

    if in_use "$o_path"; then
      say "$head_line"
      kept_count=$((kept_count + 1))
      say ""
      continue
    fi

    if ! $o_dirty && $merged_into_primary; then
      say "$head_line"
      say "  $(style_text faint "clean; HEAD already merged into $primary_branch")"
      if $dry_run; then
        say "  $(style_text faint "[dry-run] would remove worktree $o_path")"
      elif maybe_unlock_worktree "$o_path" "$o_locked"; then
        if run_quiet "removing worktree $o_path" git worktree remove --force "$o_path"; then
          ok "  removed $o_path (merged into $primary_branch)"
          deleted_count=$((deleted_count + 1))
        else
          warn "  could not remove worktree $o_path"
        fi
      fi
      say ""
      continue
    fi

    say "$head_line"

    if $yes && ! $o_dirty && ((now - ts >= STALE_AFTER)); then
      if $dry_run; then
        say "  $(style_text faint "[dry-run] would remove worktree $o_path (clean, last commit $age_label)")"
      elif maybe_unlock_worktree "$o_path" "$o_locked"; then
        if run_quiet "removing worktree $o_path" git worktree remove --force "$o_path"; then
          ok "  removed $o_path (clean, last commit $age_label)"
          deleted_count=$((deleted_count + 1))
        else
          warn "  could not remove worktree $o_path"
        fi
      fi
      say ""
      continue
    fi

    if $yes || [[ ! -t 0 ]]; then
      skip "  kept $o_path (detached worktree, no tty/-y in use)"
      kept_count=$((kept_count + 1))
      say ""
      continue
    fi

    if $dry_run; then
      say "  $(style_text faint "[dry-run] would ask what to do with $o_path")"
      say ""
      continue
    fi

    action="Keep"
    if cli_can_gum; then
      action=$(cli_gum choose --header "What to do with detached worktree $o_path?" "Keep" "Remove worktree")
    else
      say "  1) Keep  2) Remove worktree"
      printf '  choice [1]: ' >&2
      local_choice=
      read -r local_choice </dev/tty || local_choice=1
      [[ "$local_choice" == 2 ]] && action="Remove worktree"
    fi

    if [[ "$action" == "Remove worktree" ]]; then
      if maybe_unlock_worktree "$o_path" "$o_locked"; then
        if run_quiet "removing worktree $o_path" git worktree remove --force "$o_path"; then
          ok "  removed $o_path"
          deleted_count=$((deleted_count + 1))
        else
          warn "  could not remove worktree $o_path"
        fi
      fi
    else
      skip "  kept $o_path"
      kept_count=$((kept_count + 1))
    fi
    say ""
  done < <(awk -F'\t' '$2==""' "$worktree_records")
fi

say "$(style_text faint "$deleted_count deleted · $kept_count kept")"

#!/usr/bin/env bash
# git-go-repo-status — deep single-repo overview: every branch, remote branch,
# PR and worktree unified into one row per unit of work, sorted by how likely
# it still needs your attention. Read-only: never mutates the repo.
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

show_all=false
fetch=true

usage() {
  say "Usage: git-go-repo-status [-a] [--no-fetch] [-h]"
  say "  Deep status for the current repo: every local branch, remote branch,"
  say "  PR and worktree collapsed into one row per unit of work, sorted"
  say "  hot-to-cold by how likely it still needs attention. Read-only."
  say "  -a  also show branches with nothing new (merged/clean) — hidden by default"
  say "  --no-fetch  skip 'git fetch --prune' before scanning"
  say "  -h  show this help"
  exit "${1:-0}"
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    -a | --all) show_all=true ;;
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

# internal record separator: NOT bash IFS whitespace (unlike tab/space/newline),
# so empty fields survive read/sort/awk instead of being silently collapsed
US=$'\x1f'

# emit_record a b c... — join args with $US and a trailing newline
emit_record() {
  local IFS="$US"
  printf '%s\n' "$*"
}

# join_by sep a b c... — join args with an arbitrary (possibly multi-char)
# separator for display; "${arr[*]}" with IFS=sep only uses sep's first
# character, so this can't be replaced by that shortcut
join_by() {
  local sep=$1
  shift
  local out="" first=true a
  for a in "$@"; do
    if $first; then
      out=$a
      first=false
    else
      out="$out$sep$a"
    fi
  done
  printf '%s' "$out"
}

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

# ── locate the main worktree (never switched — this command is read-only) ───
main_worktree=$(git worktree list --porcelain | awk '/^worktree /{print $2; exit}')
[[ -n "$main_worktree" ]] || die "could not determine main worktree"

primary_branch=""
if remote_head=$(git -C "$main_worktree" symbolic-ref --quiet --short refs/remotes/origin/HEAD 2>/dev/null); then
  primary_branch=${remote_head#origin/}
fi
if [[ -z "$primary_branch" ]]; then
  for candidate in main master; do
    git -C "$main_worktree" show-ref --verify --quiet "refs/heads/$candidate" && primary_branch=$candidate && break
  done
fi
[[ -n "$primary_branch" ]] || warn "could not determine primary branch (no origin/HEAD, no main/master); merge comparisons will be skipped"

head_branch=$(git -C "$main_worktree" rev-parse --abbrev-ref HEAD 2>/dev/null || printf 'HEAD')

# ── fetch (accuracy of ahead/behind depends on it) ──────────────────────────
if $fetch; then
  remote_name=$(git -C "$main_worktree" remote 2>/dev/null | head -1 || true)
  if [[ -n "$remote_name" ]]; then
    run_quiet "fetch --prune" git -C "$main_worktree" fetch --prune --no-write-fetch-head "$remote_name" ||
      warn "fetch failed; continuing with local state"
  fi
fi

# ── GitHub cross-check availability ─────────────────────────────────────────
have_gh=false
gh_repo=""
if command -v gh >/dev/null 2>&1 && gh auth status >/dev/null 2>&1; then
  gh_repo=$(gh repo view --json nameWithOwner -q .nameWithOwner 2>/dev/null || true)
  [[ -n "$gh_repo" ]] && have_gh=true
fi
$have_gh || warn "gh not available/authenticated; PR state will be unknown (branches are still classified from local/remote divergence)"
$have_gh && require_cmd gh jq

# pr_lookup <branch> — prints "state<US>title<US>url", or nothing if no PR / no gh
pr_lookup() {
  local branch=$1 json
  $have_gh || return 0
  json=$(gh pr list --repo "$gh_repo" --head "$branch" --state all \
    --json state,title,url --limit 1 2>/dev/null) || return 0
  [[ "$json" == "[]" || -z "$json" ]] && return 0
  emit_record \
    "$(jq -r '.[0].state' <<<"$json")" \
    "$(jq -r '.[0].title | gsub("[\t\n]"; " ")' <<<"$json")" \
    "$(jq -r '.[0].url' <<<"$json")"
}

# upstream_gone <branch> — true if the branch's recorded upstream is gone
# (only reliable after a fetch --prune)
upstream_gone() {
  git for-each-ref --format='%(upstream:track)' "refs/heads/$1" 2>/dev/null | grep -q gone
}

is_dirty() {
  local path=$1
  [[ -d "$path" ]] || return 1
  ! git -C "$path" diff --quiet 2>/dev/null ||
    ! git -C "$path" diff --cached --quiet 2>/dev/null ||
    [[ -n "$(git -C "$path" ls-files -o --exclude-standard 2>/dev/null)" ]]
}

# dirty_touch_ts <path> — freshest mtime among modified/untracked files, so a
# dirty worktree sorts and decays by when you actually touched it, not by its
# last commit (which may be old — that is the whole "forgot about it" case)
dirty_touch_ts() {
  local path=$1 f best=0 mt
  while IFS= read -r f; do
    [[ -n "$f" ]] || continue
    mt=$(stat -f%m "$path/$f" 2>/dev/null || stat -c%Y "$path/$f" 2>/dev/null || printf '0')
    [[ "$mt" =~ ^[0-9]+$ ]] || mt=0
    ((mt > best)) && best=$mt
  done < <(
    {
      git -C "$path" diff --name-only 2>/dev/null
      git -C "$path" diff --cached --name-only 2>/dev/null
      git -C "$path" ls-files --others --exclude-standard 2>/dev/null
    } | sort -u
  )
  printf '%s\n' "$best"
}

ref_exists() { git rev-parse --verify --quiet "$1" >/dev/null 2>&1; }
ref_ct() { git log -1 --format=%ct "$1" 2>/dev/null || printf '0'; }
# count_between <base> <head> — commits reachable from head but not base
count_between() { git rev-list --count "$1..$2" 2>/dev/null || printf '0'; }
is_ancestor() { git merge-base --is-ancestor "$1" "$2" 2>/dev/null; }

# cherry_equivalent <upstream-ref> <head-ref> — true if every commit unique to
# head is patch-id-equivalent to something already on upstream (git cherry's
# "-" marker). Survives a squash-merge; does NOT survive upstream later
# touching the same lines again (context drift breaks patch-id) — that residual
# case is left to the caller (the PR-merged/closed check already covers it).
cherry_equivalent() {
  local upstream=$1 head=$2 lines
  lines=$(git cherry "$upstream" "$head" 2>/dev/null) || return 1
  [[ -n "$lines" ]] || return 1
  ! grep -q '^+' <<<"$lines"
}

tmp_prefix="${TMPDIR:-/tmp}/git-go-repo-status"
worktree_records=$(mktemp "$tmp_prefix.wt.XXXXXX")
seen_names=$(mktemp "$tmp_prefix.seen.XXXXXX")
info_records=$(mktemp "$tmp_prefix.info.XXXXXX")
canon_records=$(mktemp "$tmp_prefix.canon.XXXXXX")
records=$(mktemp "$tmp_prefix.rec.XXXXXX")
trap 'rm -f "$worktree_records" "$seen_names" "$info_records" "$canon_records" "$records"' EXIT

# ── enumerate worktrees into a records file: path, branch, locked, head ────
# (a plain records file, not an associative array, to stay compatible with
# macOS's stock bash 3.2 — same trick git-go-prune.sh uses)
wt_path="" wt_branch="" wt_locked=0 wt_head=""
flush_worktree() {
  if [[ -n "$wt_path" && "$wt_path" != "$main_worktree" ]]; then
    emit_record "$wt_path" "$wt_branch" "$wt_locked" "$wt_head" >>"$worktree_records"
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

lookup_worktree() {
  awk -F"$US" -v b="$1" '$2 == b { print $1 "\t" $3; exit }' "$worktree_records"
}

# ── union of local branch names and remote (origin) branch names ───────────
branch_names=()
while IFS= read -r b; do
  [[ -n "$b" ]] || continue
  branch_names+=("$b")
  printf '%s\n' "$b" >>"$seen_names"
done < <(git for-each-ref refs/heads --format='%(refname:short)')

while IFS= read -r b; do
  [[ -n "$b" && "$b" != "HEAD" ]] || continue
  grep -Fxq "$b" "$seen_names" && continue
  branch_names+=("$b")
  printf '%s\n' "$b" >>"$seen_names"
done < <(git for-each-ref refs/remotes/origin --format='%(refname:short)' | sed 's#^origin/##')

# ── pass 1: gather raw per-branch facts (no classification yet) ────────────
# info_records fields: branch, local_exists, remote_exists, path, locked,
# path_missing, dirty, touched_ts, ahead, behind, vs_primary, never_pushed,
# pr_state, pr_title, pr_url, effective_sha, merged_ancestor
for branch in "${branch_names[@]}"; do
  local_ref="refs/heads/$branch"
  remote_ref="refs/remotes/origin/$branch"
  local_exists=false
  remote_exists=false
  ref_exists "$local_ref" && local_exists=true
  ref_exists "$remote_ref" && remote_exists=true
  { $local_exists || $remote_exists; } || continue

  path="" locked=0
  if $local_exists; then
    IFS=$'\t' read -r path locked < <(lookup_worktree "$branch") || true
    locked=${locked:-0}
  fi

  path_missing=0
  [[ -n "$path" && ! -d "$path" ]] && path_missing=1

  dirty=false
  [[ -n "$path" && "$path_missing" == 0 ]] && is_dirty "$path" && dirty=true

  local_ct=0
  remote_ct=0
  $local_exists && local_ct=$(ref_ct "$local_ref")
  $remote_exists && remote_ct=$(ref_ct "$remote_ref")

  if $dirty; then
    touched_ts=$(dirty_touch_ts "$path")
    ((touched_ts == 0)) && touched_ts=$((local_ct > remote_ct ? local_ct : remote_ct))
  else
    touched_ts=$((local_ct > remote_ct ? local_ct : remote_ct))
  fi

  ahead=0
  behind=0
  vs_primary=0
  never_pushed=false
  if $local_exists && $remote_exists; then
    counts=$(git rev-list --left-right --count "${remote_ref}...${local_ref}" 2>/dev/null || true)
    if [[ "$counts" =~ ^([0-9]+)[[:space:]]+([0-9]+)$ ]]; then
      behind=${BASH_REMATCH[1]}
      ahead=${BASH_REMATCH[2]}
    fi
    [[ -n "$primary_branch" ]] && vs_primary=$(count_between "refs/heads/$primary_branch" "$local_ref")
  elif $local_exists; then
    never_pushed=true
    [[ -n "$primary_branch" ]] && vs_primary=$(count_between "refs/heads/$primary_branch" "$local_ref")
    ahead=$vs_primary
  else
    [[ -n "$primary_branch" ]] && vs_primary=$(count_between "refs/heads/$primary_branch" "$remote_ref")
  fi

  pr_state="" pr_title="" pr_url=""
  IFS="$US" read -r pr_state pr_title pr_url < <(pr_lookup "$branch") || true

  effective_ref=$remote_ref
  $local_exists && effective_ref=$local_ref
  merged_ancestor=false
  if [[ -n "$primary_branch" ]] && is_ancestor "$effective_ref" "refs/heads/$primary_branch"; then
    merged_ancestor=true
  fi
  effective_sha=$(git rev-parse --verify --quiet "$effective_ref" 2>/dev/null || true)

  emit_record \
    "$branch" \
    "$([[ "$local_exists" == true ]] && echo 1 || echo 0)" \
    "$([[ "$remote_exists" == true ]] && echo 1 || echo 0)" \
    "$path" "$locked" "$path_missing" \
    "$([[ "$dirty" == true ]] && echo 1 || echo 0)" \
    "$touched_ts" "$ahead" "$behind" "$vs_primary" \
    "$([[ "$never_pushed" == true ]] && echo 1 || echo 0)" \
    "$pr_state" "$pr_title" "$pr_url" \
    "$effective_sha" \
    "$([[ "$merged_ancestor" == true ]] && echo 1 || echo 0)" >>"$info_records"
done

# ── pass 2: dedup — branches whose tip is the literal same commit are one
# unit of work wearing two names; keep whichever already has a PR (or else
# whichever was seen first) as canonical and mark the rest as duplicates.
# This is a hash match, not name-matching, so it is exact rather than a guess.
awk -F"$US" -v us="$US" '
  $16 == "" { next }
  {
    sha = $16; branch = $1; pr = $13
    if (!(sha in first)) first[sha] = branch
    cnt[sha]++
    if (pr != "" && !(sha in canon)) canon[sha] = branch
  }
  END {
    for (s in cnt) if (cnt[s] > 1) {
      c = (s in canon) ? canon[s] : first[s]
      print s us c
    }
  }
' "$info_records" >"$canon_records"

duplicate_of_for() {
  local sha=$1 branch=$2 canon=""
  if [[ -n "$sha" ]]; then
    canon=$(awk -F"$US" -v s="$sha" '$1==s{print $2; exit}' "$canon_records")
    if [[ -n "$canon" && "$canon" != "$branch" ]]; then
      printf '%s' "$canon"
    fi
  fi
  return 0
}

# ── pass 3+4: classify each branch now that duplicates are known ───────────
while IFS="$US" read -r branch local_exists remote_exists path locked path_missing dirty touched_ts \
  ahead behind vs_primary never_pushed pr_state pr_title pr_url effective_sha merged_ancestor; do

  duplicate_of=$(duplicate_of_for "$effective_sha" "$branch")

  cherry_equiv=false
  if [[ "$dirty" == 0 && "$merged_ancestor" == 0 && -z "$duplicate_of" && -n "$primary_branch" ]] && ((vs_primary > 0)); then
    effective_ref="refs/heads/$branch"
    [[ "$local_exists" == 1 ]] || effective_ref="refs/remotes/origin/$branch"
    if cherry_equivalent "refs/heads/$primary_branch" "$effective_ref"; then
      cherry_equiv=true
    fi
  fi

  dead=false
  reason=""
  if [[ "$dirty" == 0 ]]; then
    if [[ -n "$duplicate_of" ]]; then
      dead=true
      reason="duplicate of $duplicate_of (identical commit)"
    fi
    if ! $dead; then
      case "$pr_state" in
        MERGED | CLOSED)
          dead=true
          reason="PR $pr_state"
          ;;
      esac
    fi
    if ! $dead && [[ "$local_exists" == 1 ]] && upstream_gone "$branch" && ((ahead == 0)); then
      dead=true
      reason="upstream gone"
    fi
    if ! $dead && [[ "$merged_ancestor" == 1 ]] && ((vs_primary == 0)); then
      dead=true
      reason="merged into ${primary_branch:-trunk}"
    fi
    if ! $dead && $cherry_equiv; then
      dead=true
      reason="already in ${primary_branch:-trunk} (content-equivalent)"
    fi
  fi

  # has_signal — is there anything new here at all, once duplicates and
  # content-equivalent commits are excluded
  has_signal=false
  if [[ "$dirty" == 1 ]]; then
    has_signal=true
  elif [[ "$local_exists" == 1 ]] && ((ahead > 0)); then
    has_signal=true
  elif ((vs_primary > 0)) && [[ "$merged_ancestor" == 0 ]] && ! $cherry_equiv; then
    has_signal=true
  fi

  # tier: HOT/WARM/COLD are genuinely local — content not represented on this
  # branch's own remote yet, so it's at risk if forgotten. ELSEWHERE_OPEN/
  # ELSEWHERE_PUSHED are fully pushed already; they need attention on GitHub
  # (a review/merge decision), not here, so they're never red/urgent.
  if $dead || ! $has_signal; then
    tier=DEAD
    rank=9
    [[ -z "$reason" ]] && reason="nothing new"
  elif [[ "$dirty" == 1 ]]; then
    tier=HOT
    rank=0
  elif [[ "$local_exists" == 1 ]] && ((ahead > 0)); then
    age_days=$(((now - touched_ts) / 86400))
    if ((age_days <= 4)); then
      tier=HOT
      rank=0
    elif ((age_days <= 14)); then
      tier=WARM
      rank=1
    else
      tier=COLD
      rank=2
    fi
  elif [[ "$pr_state" == "OPEN" ]]; then
    tier=ELSEWHERE_OPEN
    rank=4
  elif ((vs_primary > 0)); then
    tier=ELSEWHERE_PUSHED
    rank=5
  else
    tier=DEAD
    rank=9
    reason="nothing new"
  fi

  emit_record \
    "$rank" "$touched_ts" "$branch" "$tier" \
    "$dirty" "$local_exists" "$remote_exists" \
    "$ahead" "$behind" "$vs_primary" \
    "$never_pushed" \
    "$pr_state" "$pr_title" "$pr_url" "$path" "$locked" "$reason" "$path_missing" >>"$records"
done <"$info_records"

# ── render helpers ───────────────────────────────────────────────────────────
tier_style() {
  case "$1" in
    HOT) style_text danger "$2" ;;
    WARM) style_text warning "$2" ;;
    COLD) style_text faint "$2" ;;
    ELSEWHERE_OPEN) style_text info "$2" ;;
    ELSEWHERE_PUSHED) style_text faint "$2" ;;
    DEAD) style_text faint "$2" ;;
    *) style_text plain "$2" ;;
  esac
}

tier_label() {
  case "$1" in
    ELSEWHERE_OPEN) printf 'OPEN' ;;
    ELSEWHERE_PUSHED) printf 'PUSHED' ;;
    *) printf '%s' "$1" ;;
  esac
}

render_branch_row() {
  local rank=$1 touched_ts=$2 branch=$3 tier=$4 dirty=$5 local_exists=$6 remote_exists=$7 \
    ahead=$8 behind=$9
  shift 9
  local vs_primary=$1 never_pushed=$2 pr_state=$3 pr_title=$4 pr_url=$5 path=$6 locked=$7 reason=$8 \
    path_missing=$9

  local age_label bits=() head_line detail=()
  age_label=$(relative_time $((now - touched_ts)))

  ((dirty == 1)) && bits+=("$(style_text warning "dirty")")
  if ((local_exists == 1 && remote_exists == 1)); then
    if ((ahead > 0 || behind > 0)); then
      bits+=("ahead $ahead / behind $behind")
    else
      bits+=("up to date")
    fi
  elif ((local_exists == 1 && never_pushed == 1)); then
    if ((vs_primary > 0)); then
      bits+=("$vs_primary unpushed commit$([[ $vs_primary == 1 ]] || echo s) (never pushed)")
    else
      bits+=("never pushed")
    fi
  elif ((remote_exists == 1 && local_exists == 0)); then
    bits+=("remote only, no local branch")
  fi
  if [[ -n "$primary_branch" && "$branch" != "$primary_branch" ]] && ((vs_primary > 0)) && ((local_exists == 0 || never_pushed == 0)); then
    bits+=("$vs_primary ahead of $primary_branch")
  fi

  case "$pr_state" in
    OPEN) bits+=("$(style_text warning "PR open")") ;;
    MERGED) bits+=("PR merged") ;;
    CLOSED) bits+=("PR closed") ;;
  esac

  ((locked == 1)) && bits+=("$(style_text warning "locked")")

  head_line="$(style_text strong "$branch")  $(tier_style "$tier" "$(tier_label "$tier")")  $(style_text faint "$age_label")"
  [[ ${#bits[@]} -gt 0 ]] && head_line+="  $(join_by ' · ' "${bits[@]}")"
  say "$head_line"

  if [[ -n "$path" ]]; then
    if ((path_missing == 1)); then
      detail+=("worktree=$path (gone — stale admin entry; git worktree prune)")
    else
      detail+=("worktree=$path")
    fi
  fi
  # the PR-state reason duplicates the "PR merged/closed" bit already shown above
  [[ "$tier" == DEAD && -n "$reason" && "$reason" != "PR "* ]] && detail+=("$reason")
  [[ ${#detail[@]} -gt 0 ]] && say "  $(style_text faint "$(join_by ' · ' "${detail[@]}")")"

  if [[ -n "$pr_state" && -n "$pr_url" ]]; then
    say "  $(style_text faint "$pr_title ($pr_url)")"
  fi
}

repo_name=$(basename "$main_worktree")
say "$(style_text strong "Repo status: $repo_name")$(style_text faint "  — $main_worktree")"
$have_gh || say "$(style_text faint "(no gh: branches are classified from local/remote divergence only)")"
say ""

# ── Main: whatever is actually checked out in the main worktree ────────────
say "$(style_text accent "Main")$(style_text faint "  — $head_branch")"

main_dirty=false
is_dirty "$main_worktree" && main_dirty=true
main_upstream=""
if git -C "$main_worktree" rev-parse --verify --quiet '@{u}' >/dev/null 2>&1; then
  main_upstream=$(git -C "$main_worktree" rev-parse --abbrev-ref '@{u}')
fi
main_ahead=0
main_behind=0
if [[ -n "$main_upstream" ]]; then
  counts=$(git -C "$main_worktree" rev-list --left-right --count "${main_upstream}...HEAD" 2>/dev/null || true)
  if [[ "$counts" =~ ^([0-9]+)[[:space:]]+([0-9]+)$ ]]; then
    main_behind=${BASH_REMATCH[1]}
    main_ahead=${BASH_REMATCH[2]}
  fi
fi

main_bits=()
if $main_dirty; then
  main_bits+=("$(style_text warning "dirty")")
else
  main_bits+=("$(style_text success "clean")")
fi
if [[ -n "$main_upstream" ]]; then
  if ((main_ahead > 0 || main_behind > 0)); then
    main_bits+=("ahead $main_ahead / behind $main_behind vs $main_upstream")
  else
    main_bits+=("up to date with $main_upstream")
  fi
else
  main_bits+=("no upstream")
fi
[[ -n "$primary_branch" && "$head_branch" != "$primary_branch" ]] &&
  main_bits+=("$(style_text warning "not on $primary_branch")")

IFS="$US" read -r head_pr_state head_pr_title head_pr_url < <(pr_lookup "$head_branch") || true
case "$head_pr_state" in
  OPEN) main_bits+=("$(style_text warning "PR open")") ;;
  MERGED) main_bits+=("PR merged") ;;
  CLOSED) main_bits+=("PR closed") ;;
esac

say "  $(join_by ' · ' "${main_bits[@]}")"
[[ -n "$head_pr_state" && -n "$head_pr_url" ]] && say "  $(style_text faint "$head_pr_title ($head_pr_url)")"
say ""

# ── Branches & worktrees: everything except the currently checked-out one ──
# Records are sorted by rank first (0-2 local, 4-5 elsewhere, 9 dead), so the
# three sections and their subsections stay contiguous in one pass — no need
# to buffer or re-read.

hot_count=0
warm_count=0
cold_count=0
open_count=0
pushed_count=0
dead_count=0
shown_count=0
section=""
subsection=""

while IFS="$US" read -r rank touched_ts branch tier dirty local_exists remote_exists \
  ahead behind vs_primary never_pushed pr_state pr_title pr_url path locked reason path_missing; do
  [[ "$branch" == "$head_branch" ]] && continue

  case "$tier" in
    HOT) hot_count=$((hot_count + 1)); bucket=local ;;
    WARM) warm_count=$((warm_count + 1)); bucket=local ;;
    COLD) cold_count=$((cold_count + 1)); bucket=local ;;
    ELSEWHERE_OPEN) open_count=$((open_count + 1)); bucket=elsewhere ;;
    ELSEWHERE_PUSHED) pushed_count=$((pushed_count + 1)); bucket=elsewhere ;;
    DEAD) dead_count=$((dead_count + 1)); bucket=dead ;;
  esac

  if [[ "$bucket" == dead ]] && ! $show_all; then
    continue
  fi

  if [[ "$bucket" != "$section" ]]; then
    [[ -n "$section" ]] && say ""
    case "$bucket" in
      local) say "$(style_text strong "Needs your attention")" ;;
      elsewhere) say "$(style_text strong "Needs attention elsewhere")" ;;
      dead) say "$(style_text strong "Hidden")$(style_text faint "  — nothing new, still tracked")" ;;
    esac
    say ""
    section=$bucket
    subsection=""
  fi

  if [[ "$bucket" == elsewhere ]]; then
    sub=pushed
    [[ "$tier" == ELSEWHERE_OPEN ]] && sub=open
    if [[ "$sub" != "$subsection" ]]; then
      [[ -n "$subsection" ]] && say ""
      if [[ "$sub" == open ]]; then
        say "$(style_text info "Open PRs")"
      else
        say "$(style_text faint "Pushed, no PR")"
      fi
      say ""
      subsection=$sub
    fi
  fi

  shown_count=$((shown_count + 1))
  render_branch_row "$rank" "$touched_ts" "$branch" "$tier" "$dirty" "$local_exists" "$remote_exists" \
    "$ahead" "$behind" "$vs_primary" "$never_pushed" "$pr_state" "$pr_title" "$pr_url" "$path" "$locked" "$reason" "$path_missing"
  say ""
done < <(sort -t"$US" -k1,1n -k2,2nr "$records")

if ((shown_count == 0)); then
  say "$(style_text faint "Nothing needs your attention.")"
  say ""
fi

# ── detached-HEAD worktrees: no local branch, so invisible to the loop above ─
if [[ -s "$worktree_records" ]] && awk -F"$US" '$2==""{f=1} END{exit !f}' "$worktree_records"; then
  say "$(style_text strong "Detached worktrees")$(style_text faint "  — no local branch")"
  say ""
  # shellcheck disable=SC2034 # o_branch is always empty here (awk filtered on it); kept for field alignment
  while IFS="$US" read -r o_path o_branch o_locked o_head; do
    [[ -n "$o_path" ]] || continue
    o_missing=false
    [[ -d "$o_path" ]] || o_missing=true
    o_dirty=false
    $o_missing || { is_dirty "$o_path" && o_dirty=true; }
    # commit timestamp from the object store (main_worktree), not -C "$o_path":
    # the checkout dir can be gone (stale admin entry) while the commit is still valid
    if $o_dirty; then
      o_touched=$(dirty_touch_ts "$o_path")
      ((o_touched == 0)) && o_touched=$(git -C "$main_worktree" log -1 --format=%ct "$o_head" 2>/dev/null || printf '0')
    else
      o_touched=$(git -C "$main_worktree" log -1 --format=%ct "$o_head" 2>/dev/null || printf '0')
    fi
    o_vs_primary=0
    o_merged=false
    if [[ -n "$primary_branch" && -n "$o_head" ]]; then
      o_vs_primary=$(count_between "refs/heads/$primary_branch" "$o_head")
      is_ancestor "$o_head" "refs/heads/$primary_branch" && o_merged=true
    fi

    if ! $o_dirty && $o_merged && ((o_vs_primary == 0)); then
      dead_count=$((dead_count + 1))
      $show_all || continue
      o_tier="DEAD"
    elif $o_dirty; then
      o_tier="HOT"
      hot_count=$((hot_count + 1))
    else
      o_age_days=$(((now - o_touched) / 86400))
      if ((o_age_days <= 4)); then
        o_tier="HOT"
        hot_count=$((hot_count + 1))
      elif ((o_age_days <= 14)); then
        o_tier="WARM"
        warm_count=$((warm_count + 1))
      else
        o_tier="COLD"
        cold_count=$((cold_count + 1))
      fi
    fi

    short_head=${o_head:0:8}
    age_label=$(relative_time $((now - o_touched)))
    head_line="$(style_text strong "$(basename "$o_path")")  $(tier_style "$o_tier" "$o_tier")  $(style_text faint "detached@${short_head} · ${age_label}")"
    $o_dirty && head_line+="  $(style_text warning "dirty")"
    ((o_vs_primary > 0)) && head_line+="  $o_vs_primary commits ahead of ${primary_branch:-trunk}"
    ((o_locked == 1)) && head_line+="  $(style_text warning "locked")"
    $o_missing && head_line+="  $(style_text warning "path missing")"
    say "$head_line"
    if $o_missing; then
      say "  $(style_text faint "worktree=$o_path (gone — stale admin entry; git worktree prune)")"
    else
      say "  $(style_text faint "worktree=$o_path")"
    fi
    say ""
  done < <(awk -F"$US" '$2==""' "$worktree_records")
fi

summary="$hot_count hot · $warm_count warm · $cold_count cold · $open_count open PR · $pushed_count pushed, no PR"
$show_all || summary+=" · $dead_count hidden (nothing new — use -a to show)"
say "$(style_text faint "$summary")"

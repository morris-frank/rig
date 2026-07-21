#!/usr/bin/env bash
# git-go-status — global overview of active projects under $HOME/code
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
_SELF="$_BIN/git-go-status.sh"
# shellcheck source=.cli-common.sh
source "$_BIN/.cli-common.sh"

base_dir=${GIT_GO_CLONE_BASE:-"$HOME/code"}
default_owners="morris-frank soilytix"
max_age_days=${GIT_GO_STATUS_MAX_AGE_DAYS:-14}
fetch=false show_all=false only_mine=false pick=false emit_lines=false
owners=()

usage() {
  say "Usage: git-go-status [-p] [-a] [-m] [-f] [-h] [owner ...]"
  say "  Global status across $base_dir/<owner>/<repo>"
  say "  -p  pick a repo via fzf and print its absolute path (for cd)"
  say "  -a  show stale repos too (default: hide > ${max_age_days}d old)"
  say "  -m  only repos whose latest commit is yours (or dirty)"
  say "  -f  git fetch each repo first (slower, needs network)"
  say "  -h  show this help"
  say "  owner  restrict to one or more owner folders (default: $default_owners)"
  say "Env: GIT_GO_CLONE_BASE, GIT_GO_STATUS_OWNERS, GIT_GO_STATUS_MAX_AGE_DAYS,"
  say "     GIT_GO_STATUS_ME (comma-separated emails, defaults to git config user.email)"
  say "Tip: cd \"\$(git-go-status -p)\" — most recent repo is pre-highlighted."
  exit "${1:-0}"
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    -p | --pick) pick=true ;;
    --emit-lines) pick=true emit_lines=true ;; # internal: print pick rows for fzf reload, no fzf
    -a | --all) show_all=true ;;
    -m | --mine) only_mine=true ;;
    -f | --fetch) fetch=true ;;
    -h | --help) usage 0 ;;
    -*) die "unknown option: $1" ;;
    *) owners+=("$1") ;;
  esac
  shift
done

((${#owners[@]} == 0)) && IFS=' ' read -r -a owners <<<"${GIT_GO_STATUS_OWNERS:-$default_owners}"

require_cmd git
$pick && require_cmd fzf

[[ -d "$base_dir" ]] || die "base directory not found: $base_dir"
base_dir=$(cd "$base_dir" && pwd)

ME_EMAILS=()
if [[ -n "${GIT_GO_STATUS_ME:-}" ]]; then
  IFS=',' read -r -a ME_EMAILS <<<"$GIT_GO_STATUS_ME"
else
  me_default=$(git config user.email 2>/dev/null || true)
  [[ -n "$me_default" ]] && ME_EMAILS=("$me_default")
fi

now=$(date +%s)
max_age_seconds=$((max_age_days * 86400))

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

author_is_mine() {
  local author=$1 email
  ((${#ME_EMAILS[@]} == 0)) && return 1
  for email in "${ME_EMAILS[@]}"; do
    [[ "$author" == "$email" ]] && return 0
  done
  return 1
}

build_branch_line() {
  local dir=$1
  local branch upstream remote ahead behind counts line
  branch=$(git -C "$dir" rev-parse --abbrev-ref HEAD 2>/dev/null || printf 'HEAD')
  upstream=$(git -C "$dir" rev-parse --abbrev-ref @{u} 2>/dev/null || true)
  if git -C "$dir" remote get-url origin >/dev/null 2>&1; then
    remote=origin
  else
    remote=$(git -C "$dir" remote 2>/dev/null | head -1 || true)
  fi

  ahead=0
  behind=0
  if [[ -n "$upstream" ]]; then
    counts=$(git -C "$dir" rev-list --left-right --count "${upstream}...HEAD" 2>/dev/null || true)
    if [[ "$counts" =~ ^([0-9]+)[[:space:]]+([0-9]+)$ ]]; then
      behind=${BASH_REMATCH[1]}
      ahead=${BASH_REMATCH[2]}
    fi
  fi

  line="branch $branch"
  if [[ -n "$upstream" ]]; then
    line+=" tracking $upstream"
    if ((ahead > 0 || behind > 0)); then
      line+=" (ahead $ahead, behind $behind)"
    else
      line+=" (up to date)"
    fi
  elif [[ -n "$remote" ]]; then
    line+=" with remote $remote (no upstream)"
  else
    line+=" with no remote"
  fi
  printf '%s\t%s\t%s\n' "$line" "$ahead" "$behind"
}

count_lines() {
  awk 'NF { c++ } END { print c + 0 }'
}

build_status_line() {
  local dir=$1 staged unstaged untracked staged_count unstaged_count untracked_count
  staged=$(git -C "$dir" diff --cached --name-only 2>/dev/null || true)
  unstaged=$(git -C "$dir" diff --name-only --diff-filter=M 2>/dev/null || true)
  untracked=$(git -C "$dir" ls-files --others --exclude-standard 2>/dev/null || true)
  staged_count=$(printf '%s\n' "$staged" | count_lines)
  unstaged_count=$(printf '%s\n' "$unstaged" | count_lines)
  untracked_count=$(printf '%s\n' "$untracked" | count_lines)
  printf '%s\t%s\t%s\t%s\n' "$staged_count" "$unstaged_count" "$untracked_count" \
    "$(((staged_count + unstaged_count + untracked_count) > 0 ? 1 : 0))"
}

records=$(mktemp "${TMPDIR:-/tmp}/git-go-status.XXXXXX")
trap 'rm -f "$records"' EXIT

total_scanned=0
total_stale=0
total_shown=0
shown_dirty=0
shown_diverged=0

for owner in "${owners[@]}"; do
  owner_dir="$base_dir/$owner"
  [[ -d "$owner_dir" ]] || continue
  shopt -s nullglob
  repo_dirs=("$owner_dir"/*/)
  shopt -u nullglob
  for repo_dir in "${repo_dirs[@]}"; do
    [[ -d "$repo_dir/.git" ]] || continue
    git -C "$repo_dir" rev-parse --git-dir >/dev/null 2>&1 || continue
    total_scanned=$((total_scanned + 1))

    if $fetch; then
      remote_name=$(git -C "$repo_dir" remote 2>/dev/null | head -1 || true)
      [[ -n "$remote_name" ]] && git -C "$repo_dir" fetch --quiet --prune "$remote_name" 2>/dev/null || true
    fi

    owner_repo="${owner}/$(basename "$repo_dir")"
    ts=$(git -C "$repo_dir" log -1 --format=%ct 2>/dev/null || printf '0')
    [[ "$ts" =~ ^[0-9]+$ ]] || ts=0
    author=$(git -C "$repo_dir" log -1 --format=%ae 2>/dev/null || true)
    if author_is_mine "$author"; then mine=1; else mine=0; fi

    IFS=$'\t' read -r branch_line ahead behind < <(build_branch_line "$repo_dir")
    IFS=$'\t' read -r staged_count unstaged_count untracked_count dirty < <(build_status_line "$repo_dir")

    if ((ts == 0)); then
      reason=empty
      age_label="no commits"
    elif ((dirty == 1)); then
      reason=dirty
      age_label=$(relative_time $((now - ts)))
    elif ((ahead > 0 || behind > 0)); then
      reason=diverged
      age_label=$(relative_time $((now - ts)))
    elif ((now - ts <= max_age_seconds)); then
      reason=recent
      age_label=$(relative_time $((now - ts)))
    else
      reason=stale
      age_label=$(relative_time $((now - ts)))
    fi

    if [[ "$reason" == stale ]]; then
      total_stale=$((total_stale + 1))
      $show_all || continue
    fi

    if $only_mine && ((mine == 0 && dirty == 0)); then
      continue
    fi

    status_line="staged=$staged_count modified=$unstaged_count untracked=$untracked_count"
    printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\n' \
      "$ts" "$owner_repo" "$mine" "$branch_line" "$dirty" "$status_line" "$age_label" "$reason" >>"$records"

    total_shown=$((total_shown + 1))
    ((dirty == 1)) && shown_dirty=$((shown_dirty + 1))
    ((ahead > 0 || behind > 0)) && shown_diverged=$((shown_diverged + 1))
  done
done

if ((total_scanned == 0)); then
  warn "no git repos found under $base_dir/${owners[*]}/"
  exit 0
fi

if ((total_shown == 0)); then
  if $pick; then
    warn "no active repos (scanned $total_scanned, $total_stale stale beyond ${max_age_days}d); use -a to relax"
  else
    say "$(style_text strong "No active repos.")"
    say "$(style_text faint "scanned $total_scanned, $total_stale stale beyond ${max_age_days}d; use -a to show all")"
  fi
  exit 0
fi

# ── pick mode: pipe display\t<path> lines to fzf, print selected path ─────────
if $pick; then
  tab=$'\t'
  pick_lines=()
  while IFS=$tab read -r ts owner_repo mine branch_line dirty status_line age_label reason; do
    display="$owner_repo · $age_label"
    ((mine == 1)) && display+=" · mine"
    ((dirty == 1)) && display+=" · dirty"
    [[ "$reason" == stale ]] && display+=" · stale"
    pick_lines+=("$display${tab}${base_dir}/${owner_repo}")
  done < <(sort -t"$tab" -k1 -rn "$records")

  # emit mode: just print the rows (used by fzf's reload after an in-picker commit)
  if $emit_lines; then
    printf '%s\n' "${pick_lines[@]}"
    exit 0
  fi

  # rebuild this same list on demand — mirrors the flags this invocation ran with
  reload_args=(--emit-lines)
  $show_all && reload_args+=(-a)
  $only_mine && reload_args+=(-m)
  $fetch && reload_args+=(-f)
  reload_args+=("${owners[@]}")
  printf -v reload_cmd '%q ' "$_SELF" "${reload_args[@]}"

  preview_cmd='git -C {2} log --oneline -8 2>/dev/null; echo; git -C {2} status -sb 2>/dev/null'
  # theme-aware palette: adapt to the terminal's background instead of assuming dark
  case "$(cli_terminal_background)" in
    light) fzf_colors='fg:238,bg:254,hl:166,fg+:232,bg+:252,hl+:166,info:244,prompt:166,pointer:166,marker:28,header:238' ;;
    *) fzf_colors='fg:252,bg:236,hl:214,fg+:252,bg+:238,hl+:214,info:240,prompt:214,pointer:214,marker:42,header:252' ;;
  esac

  selection=$(printf '%s\n' "${pick_lines[@]}" \
    | fzf --delimiter="$tab" --with-nth=1 \
        --header="git-go-status — enter to cd · ctrl-o to commit · type to filter" \
        --prompt="repo> " --height=60% --reverse --cycle \
        --color="$fzf_colors" --preview="$preview_cmd" --preview-window=right:50%:wrap \
        --bind="ctrl-o:execute(cd {2} && git-go -y)+reload($reload_cmd)") || exit $?

  [[ -n "$selection" ]] && printf '%s\n' "${selection#*$tab}"
  exit 0
fi
# ─────────────────────────────────────────────────────────────────────────────

say "$(style_text strong "Active projects")$(style_text faint " — $base_dir")"
say ""

header_col=42
print_record() {
  local ts=$1 owner_repo=$2 mine=$3 branch_line=$4 dirty=$5 status_line=$6 age_label=$7 reason=$8
  local head_plain pad spaces mine_str stale_str
  head_plain="$owner_repo"
  pad=$((header_col - ${#head_plain}))
  ((pad < 2)) && pad=2
  printf -v spaces '%*s' "$pad" ''

  mine_str=
  ((mine == 1)) && mine_str="  $(style_text accent "mine")"
  stale_str=
  [[ "$reason" == stale ]] && stale_str="  $(style_text faint "[stale]")"

  say "$(style_text strong "$head_plain")$(style_text faint "$spaces$age_label")$mine_str$stale_str"

  say "  $(style_text faint "$branch_line")"

  if ((dirty == 1)); then
    say "  $(style_text warning "$status_line")"
  else
    say "  $(style_text success "clean")"
  fi
  say ""
}

pin_age_seconds=$((5 * 86400))
pinned_records=$(mktemp "${TMPDIR:-/tmp}/git-go-status-pinned.XXXXXX")
rest_records=$(mktemp "${TMPDIR:-/tmp}/git-go-status-rest.XXXXXX")
trap 'rm -f "$records" "$pinned_records" "$rest_records"' EXIT

while IFS=$'\t' read -r ts owner_repo mine branch_line dirty status_line age_label reason; do
  if ((dirty == 1 && now - ts <= pin_age_seconds)); then
    printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\n' \
      "$ts" "$owner_repo" "$mine" "$branch_line" "$dirty" "$status_line" "$age_label" "$reason" >>"$pinned_records"
  else
    printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\n' \
      "$ts" "$owner_repo" "$mine" "$branch_line" "$dirty" "$status_line" "$age_label" "$reason" >>"$rest_records"
  fi
done < <(sort -t$'\t' -k1 -rn "$records")

if [[ -s "$pinned_records" ]]; then
  while IFS=$'\t' read -r ts owner_repo mine branch_line dirty status_line age_label reason; do
    print_record "$ts" "$owner_repo" "$mine" "$branch_line" "$dirty" "$status_line" "$age_label" "$reason"
  done <"$pinned_records"
  say "$(style_text faint "---")"
  say ""
fi

while IFS=$'\t' read -r ts owner_repo mine branch_line dirty status_line age_label reason; do
  print_record "$ts" "$owner_repo" "$mine" "$branch_line" "$dirty" "$status_line" "$age_label" "$reason"
done <"$rest_records"

summary="$total_shown shown"
$show_all || summary+=" · $total_stale stale hidden (-a)"
((shown_dirty > 0)) && summary+=" · $shown_dirty dirty"
((shown_diverged > 0)) && summary+=" · $shown_diverged diverged"
say "$(style_text faint "$summary")"

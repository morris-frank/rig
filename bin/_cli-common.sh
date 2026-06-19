# Shared helpers for ~/.local/bin bash scripts.
# shellcheck shell=bash

if [[ -t 2 ]]; then
  C_b=$'\033[1m' C_d=$'\033[2m' C_g=$'\033[32m' C_y=$'\033[33m' C_r=$'\033[31m' C_x=$'\033[0m'
else
  C_b= C_d= C_g= C_y= C_r= C_x=
fi

TUI_RESET=$'\033[0m'
TUI_GLOW_COLORS=(202 208 214 220 214 208)
TUI_FLOWER_FRAMES=('*' '✱' '✳' '✹' '✸' '✷' '✶' '✺')
TUI_KEYWORD=${TUI_KEYWORD:-Channelling}

die() { printf '%b%b\n' "${C_r}✗${C_x} " "$*" >&2; exit 1; }
say() { printf '%b\n' "$*" >&2; }
warn() { printf '%b%b\n' "${C_y}!${C_x} " "$*" >&2; }
ok() { printf '%b%b\n' "${C_g}✓${C_x} " "$*" >&2; }
skip() { printf '%b%b\n' "${C_d}−${C_x} " "$*" >&2; }

format_faint_path_tail() {
  local path=${1:-} head tail
  [[ -n "$path" ]] || return 0

  if [[ "$path" == */* ]]; then
    head=${path%/*}/
    tail=${path##*/}
    printf '%s%s%s%s' "${C_d}" "$head" "${C_x}${C_b}" "$tail${C_x}"
  else
    printf '%s%s%s' "${C_b}" "$path" "${C_x}"
  fi
}

say_quiet() {
  [[ "${quiet:-false}" == true ]] && return 0
  say "$@"
}

tui_fg256() {
  printf '\033[38;5;%sm' "$1"
}

tui_style() {
  printf '\033[%sm' "$1"
}

tui_glow_text() {
  local text=${1:-$TUI_KEYWORD} tick=${2:-0}
  local i ch phase color bright rendered=

  if [[ ! -t 2 ]]; then
    printf '%s' "$text"
    return 0
  fi

  for ((i = 0; i < ${#text}; i++)); do
    ch=${text:i:1}
    phase=$(((tick - i) % ${#TUI_GLOW_COLORS[@]}))
    (( phase < 0 )) && phase=$((phase + ${#TUI_GLOW_COLORS[@]}))
    color=${TUI_GLOW_COLORS[$phase]}
    if (( phase == 2 || phase == 3 )); then
      bright=$(tui_style 1)
    else
      bright=$(tui_style 22)
    fi
    rendered+=$(printf '%s%s%s%s' "$(tui_fg256 "$color")" "$bright" "$ch" "$TUI_RESET")
  done

  printf '%s' "$rendered"
}

tui_spinner_frame() {
  local tick=${1:-0} settled=${2:-false}
  local frame color

  if $settled; then
    frame='*'
    color=214
  else
    frame=${TUI_FLOWER_FRAMES[$((tick % ${#TUI_FLOWER_FRAMES[@]}))]}
    color=${TUI_GLOW_COLORS[$((tick % ${#TUI_GLOW_COLORS[@]}))]}
  fi

  if [[ ! -t 2 ]]; then
    printf '%s' "$frame"
    return 0
  fi

  printf '%s%s%s%s' "$(tui_fg256 "$color")" "$(tui_style 1)" "$frame" "$TUI_RESET"
}

tui_keyword_text() {
  local text=${1:-$TUI_KEYWORD} tick=${2:-0} settled=${3:-false}
  if [[ ! -t 2 ]]; then
    printf '%s' "$text"
    return 0
  fi

  if $settled; then
    printf '%s%s%s%s' "$(tui_fg256 214)" "$(tui_style 1)" "$text" "$TUI_RESET"
  else
    tui_glow_text "$text" "$tick"
  fi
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

tui_trim_plain() {
  local text=${1:-} width=${2:-0}
  local ellipsis='...'
  (( width <= 0 )) && return 0
  if (( ${#text} <= width )); then
    printf '%s' "$text"
  elif (( width <= ${#ellipsis} )); then
    printf '%s' "${text:0:width}"
  else
    printf '%s' "${text:0:$((width - ${#ellipsis}))}$ellipsis"
  fi
}

tui_pad_plain() {
  local text=${1:-} width=${2:-0} align=${3:-left}
  local trimmed pad_len
  trimmed=$(tui_trim_plain "$text" "$width")
  pad_len=$(( width - ${#trimmed} ))
  (( pad_len < 0 )) && pad_len=0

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
  local kind=${1:-plain} text=${2:-} tick=${3:-0} settled=${4:-false}
  if [[ ! -t 2 ]]; then
    printf '%s' "$text"
    return 0
  fi

  case "$kind" in
    lead)
      local spinner keyword
      spinner=$(tui_spinner_frame "$tick" "$settled")
      keyword=$(tui_keyword_text "$TUI_KEYWORD" "$tick" "$settled")
      printf '%s %s' "$spinner" "$keyword"
      ;;
    stage)
      printf '%s%s%s' "$(tui_fg256 252)" "$text" "$TUI_RESET"
      ;;
    progress)
      printf '%s%s%s' "$(tui_fg256 244)" "$text" "$TUI_RESET"
      ;;
    status-working)
      printf '%s%s%s' "$(tui_fg256 81)" "$text" "$TUI_RESET"
      ;;
    status-waiting)
      printf '%s%s%s' "$(tui_fg256 220)" "$text" "$TUI_RESET"
      ;;
    detail)
      printf '%s%s%s' "$(tui_fg256 245)" "$text" "$TUI_RESET"
      ;;
    elapsed)
      printf '%s%s%s' "$(tui_fg256 240)" "$text" "$TUI_RESET"
      ;;
    *)
      printf '%s' "$text"
      ;;
  esac
}

build_log_line() {
  local tick=0 stage= detail= waiting_on_llm=false elapsed_seconds= current= total= settled=false
  local status=working width sep_count remaining
  local lead_width stage_width progress_width status_width detail_width elapsed_width
  local lead_plain stage_plain progress_plain status_plain detail_plain elapsed_plain
  local lead_col stage_col progress_col status_col detail_col elapsed_col
  local rendered parts=()

  while [[ $# -gt 0 ]]; do
    case "$1" in
      --tick) tick=$2; shift 2 ;;
      --stage) stage=$2; shift 2 ;;
      --detail) detail=$2; shift 2 ;;
      --waiting-on-llm) waiting_on_llm=$2; shift 2 ;;
      --elapsed-seconds) elapsed_seconds=$2; shift 2 ;;
      --current) current=$2; shift 2 ;;
      --total) total=$2; shift 2 ;;
      --settled) settled=$2; shift 2 ;;
      *) die "unknown build_log_line arg: $1" ;;
    esac
  done

  if $waiting_on_llm; then
    status="waiting for LLM"
  fi

  width=$(tui_terminal_width)
  (( width < 64 )) && width=64

  lead_plain="* $TUI_KEYWORD"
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

  if (( remaining > 0 )); then
    local add

    add=$((24 - lead_width))
    (( add > remaining )) && add=$remaining
    lead_width=$((lead_width + add))
    remaining=$((remaining - add))

    add=$((16 - stage_width))
    (( add > remaining )) && add=$remaining
    stage_width=$((stage_width + add))
    remaining=$((remaining - add))

    add=$((10 - progress_width))
    (( add > remaining )) && add=$remaining
    progress_width=$((progress_width + add))
    remaining=$((remaining - add))

    add=$((18 - status_width))
    (( add > remaining )) && add=$remaining
    status_width=$((status_width + add))
    remaining=$((remaining - add))

    add=$((8 - elapsed_width))
    (( add > remaining )) && add=$remaining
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

  parts+=("$(tui_colorize_field lead "$lead_col" "$tick" "$settled")")
  parts+=("$(tui_colorize_field stage "$stage_col" "$tick" "$settled")")
  parts+=("$(tui_colorize_field progress "$progress_col" "$tick" "$settled")")
  if $waiting_on_llm; then
    parts+=("$(tui_colorize_field status-waiting "$status_col" "$tick" "$settled")")
  else
    parts+=("$(tui_colorize_field status-working "$status_col" "$tick" "$settled")")
  fi
  parts+=("$(tui_colorize_field detail "$detail_col" "$tick" "$settled")")
  parts+=("$(tui_colorize_field elapsed "$elapsed_col" "$tick" "$settled")")

  rendered=$(printf '%s %s %s %s %s %s' "${parts[0]}" "${parts[1]}" "${parts[2]}" "${parts[3]}" "${parts[4]}" "${parts[5]}")
  printf '%s' "$rendered"
}

git_progress_enabled() {
  [[ "${GIT_GO_PROGRESS:-false}" == true ]]
}

git_progress_state_reset() {
  GIT_PROGRESS_TICK=0
  GIT_PROGRESS_STARTED_AT=$(date +%s)
}

git_progress_log() {
  git_progress_enabled || return 0
  local stage=$1 detail=${2:-} waiting=${3:-false} current=${4:-} total=${5:-}
  local elapsed
  elapsed=$(( $(date +%s) - ${GIT_PROGRESS_STARTED_AT:-$(date +%s)} ))
  if [[ -n "$current" && -n "$total" ]]; then
    say "$(build_log_line --tick "${GIT_PROGRESS_TICK:-0}" --stage "$stage" --detail "$detail" --waiting-on-llm "$waiting" --elapsed-seconds "$elapsed" --current "$current" --total "$total" --settled true)"
  else
    say "$(build_log_line --tick "${GIT_PROGRESS_TICK:-0}" --stage "$stage" --detail "$detail" --waiting-on-llm "$waiting" --elapsed-seconds "$elapsed" --settled true)"
  fi
  GIT_PROGRESS_TICK=$(( ${GIT_PROGRESS_TICK:-0} + 1 ))
}

spin() {
  local pid=$1 label=${2:-} i=0 s='|/-\'
  [[ "${quiet:-false}" == true ]] && return 0
  while kill -0 "$pid" 2>/dev/null; do
    printf '\r%s  %s %s' "${C_d}…${C_x}" "$label" "${s:i++%4:1}" >&2
    sleep .08
  done
  printf '\r\033[K' >&2
}

confirm() {
  # confirm "Prompt text" — returns 0 on yes, 1 on no/no-tty. Never exits.
  local prompt=${1:-Proceed?}
  [[ -t 0 ]] || return 0
  printf '%b%s [Y/n] %b' "${C_y}?${C_x} " "$prompt" "${C_x}" >&2
  local ans; read -r ans </dev/tty || ans=
  [[ "$(printf '%s' "${ans:-Y}" | tr '[:upper:]' '[:lower:]')" != n* ]]
}

confirm_yes() {
  local yes_flag=${1:-false}
  $yes_flag && return 0
  confirm "Proceed?" || { skip "cancelled"; exit 0; }
}

require_cmd() {
  # require_cmd git jq curl — die if any listed command is missing
  local cmd
  for cmd in "$@"; do
    command -v "$cmd" >/dev/null 2>&1 || die "required command not found: $cmd"
  done
}

file_size() {
  # Cross-platform file size in bytes (macOS stat -f%z / Linux stat -c%s)
  stat -f%z "$1" 2>/dev/null || stat -c%s "$1"
}

count_nonempty_lines() {
  local input=${1:-}
  [[ -z "$input" ]] && { printf '0'; return 0; }
  printf '%s\n' "$input" | awk 'NF {count++} END {print count+0}'
}

show_path_list_shared() {
  local label=$1 input=${2:-}
  [[ -n "$input" ]] || return 0
  say "${C_b}${label}:${C_x}"
  while IFS= read -r path; do
    [[ -n "$path" ]] || continue
    say "  $(format_faint_path_tail "$path")"
  done < <(printf '%s\n' "$input")
}

require_git_repo() {
  git rev-parse --git-dir >/dev/null 2>&1 || die "not a git repository"
}

git_has_remote() {
  [[ -n "$(git remote 2>/dev/null | head -1)" ]]
}

git_default_remote() {
  local remote=origin
  if git remote get-url "$remote" >/dev/null 2>&1; then
    printf '%s\n' "$remote"
    return 0
  fi

  remote=$(git remote 2>/dev/null | head -1)
  [[ -n "$remote" ]] || return 1
  printf '%s\n' "$remote"
}

git_branch_name() {
  git rev-parse --abbrev-ref HEAD
}

git_upstream_ref() {
  git rev-parse --abbrev-ref @{u} 2>/dev/null || true
}

git_fetch_remote_state() {
  local remote=${1:-}
  [[ -n "$remote" ]] || return 1
  run_quiet "fetch" git fetch --prune "$remote" || die "fetch failed"
}

git_ahead_behind_counts() {
  local upstream=${1:-}
  if [[ -z "$upstream" ]]; then
    printf '0 0\n'
    return 0
  fi
  git rev-list --left-right --count "${upstream}...HEAD"
}

show_git_status_summary() {
  local detail=${1:-working tree summary}
  local branch upstream remote ahead behind staged_count unstaged_count untracked_count
  local staged unstaged untracked branch_line

  branch=$(git_branch_name 2>/dev/null || printf 'HEAD')
  upstream=$(git_upstream_ref)
  remote=$(git_default_remote 2>/dev/null || true)
  ahead=0
  behind=0

  if [[ -n "$upstream" ]]; then
    read -r behind ahead < <(git_ahead_behind_counts "$upstream")
  fi

  branch_line="branch $branch"
  if [[ -n "$upstream" ]]; then
    branch_line+=" tracking $upstream"
    if (( ahead > 0 || behind > 0 )); then
      branch_line+=" (ahead $ahead, behind $behind)"
    else
      branch_line+=" (up to date)"
    fi
  elif [[ -n "$remote" ]]; then
    branch_line+=" with remote $remote (no upstream)"
  else
    branch_line+=" with no remote"
  fi

  say "$(build_log_line --tick 0 --stage status --detail "$detail" --waiting-on-llm false --elapsed-seconds 0 --settled true)"
  say "${C_b}${branch_line}${C_x}"

  staged=$(git diff --cached --name-only)
  unstaged=$(git diff --name-only --diff-filter=M)
  untracked=$(git ls-files --others --exclude-standard)

  staged_count=$(count_nonempty_lines "$staged")
  unstaged_count=$(count_nonempty_lines "$unstaged")
  untracked_count=$(count_nonempty_lines "$untracked")

  if (( staged_count == 0 && unstaged_count == 0 && untracked_count == 0 )); then
    ok "working tree clean"
    return 0
  fi

  say "${C_b}Status:${C_x} staged=$staged_count modified=$unstaged_count untracked=$untracked_count"
  show_path_list_shared "Staged" "$staged"
  show_path_list_shared "Modified" "$unstaged"
  show_path_list_shared "Untracked" "$untracked"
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
  local title=$1; shift
  if [[ "${verbose:-false}" == true ]]; then
    say "${C_d}→${C_x} $title"
    "$@"
    return
  fi
  local log pid
  log=$(mktemp "${TMPDIR:-/tmp}/run-quiet.XXXXXX")
  "$@" >"$log" 2>&1 & pid=$!
  spin "$pid" "$title"
  wait "$pid" || { cat "$log" >&2; rm -f "$log"; return 1; }
  rm -f "$log"
}

has_node_project() {
  local root=${1:-.}
  [[ -f "$root/package.json" || -f "$root/pnpm-lock.yaml" || -f "$root/package-lock.json" || -f "$root/yarn.lock" ]]
}

has_python_project() {
  local root=${1:-.}
  [[ -f "$root/pyproject.toml" || -f "$root/requirements.txt" || -f "$root/environment.yml" || -f "$root/environment.yaml" || -f "$root/conda.yml" || -f "$root/conda.yaml" ]] && return 0
  find "$root" -maxdepth 1 -type f -name '*.py' -print -quit | grep -q .
}

detect_project_runtimes() {
  local root=${1:-.} found=false
  if has_node_project "$root"; then
    printf '%s\n' node
    found=true
  fi
  if has_python_project "$root"; then
    printf '%s\n' python
    found=true
  fi
  $found || printf '%s\n' bare
}

detect_project_type() {
  local root=${1:-.}
  local runtimes=()
  while IFS= read -r runtime; do
    runtimes+=("$runtime")
  done < <(detect_project_runtimes "$root")

  case "${#runtimes[@]}" in
    0) printf '%s\n' bare ;;
    1) printf '%s\n' "${runtimes[0]}" ;;
    *) printf '%s\n' mixed ;;
  esac
}

choose_project_type() {
  local root=${1:-.} yes_flag=${2:-false} guessed choice
  guessed=$(detect_project_type "$root")
  if $yes_flag || [[ ! -t 0 ]]; then
    case "$guessed" in
      node|python|bare) printf '%s' "$guessed" ;;
      *) printf '%s' node ;;
    esac
    return 0
  fi

  say "${C_b}Project type:${C_x}"
  say "  1) bare"
  say "  2) node"
  say "  3) python"
  case "$guessed" in
    bare) choice=1 ;;
    python) choice=3 ;;
    *) choice=2 ;;
  esac

  while true; do
    printf '%bSelect type [%s]: %b' "${C_y}?${C_x} " "$choice" "${C_x}" >&2
    read -r reply </dev/tty || reply=""
    reply=${reply:-$choice}
    case "$reply" in
      1) printf '%s' bare; return 0 ;;
      2) printf '%s' node; return 0 ;;
      3) printf '%s' python; return 0 ;;
      *) say "enter 1, 2, or 3" ;;
    esac
  done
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

have_mise_node_config() {
  local root=${1:-.}
  [[ -f "$root/mise.toml" || -f "$root/.mise.toml" ]] && return 0
  [[ -f "$root/.tool-versions" ]] && grep -Eq '^[[:space:]]*node(js)?[[:space:]]' "$root/.tool-versions"
}

have_nvm_config() {
  local root=${1:-.}
  [[ -f "$root/.nvmrc" || -f "$root/.node-version" ]]
}

env_lock_path() {
  local root=${1:-.} runtime=${2:-}
  if [[ -n "$runtime" ]]; then
    printf '%s/.no-%s-env\n' "$root" "$runtime"
  else
    printf '%s/.no-env\n' "$root"
  fi
}

env_lock_exists() {
  local root=${1:-.} runtime=${2:-}
  [[ -f "$(env_lock_path "$root")" ]] && return 0
  [[ -n "$runtime" && -f "$(env_lock_path "$root" "$runtime")" ]]
}

write_env_lock() {
  local root=${1:-.} runtime=${2:-}
  local lock_path
  lock_path=$(env_lock_path "$root" "$runtime")
  printf 'Created by git-go-env to skip %s environment setup for this repo.\nDelete this file to be prompted again.\n' "${runtime:-runtime}" >"$lock_path"
  say_quiet "created $(basename "$lock_path")"
}

clear_env_lock() {
  local root=${1:-.} runtime=${2:-}
  rm -f "$(env_lock_path "$root" "$runtime")"
}

activate_node_env() {
  local root=${1:-.}
  if have_mise_node_config "$root" && command -v mise >/dev/null 2>&1; then
    eval "$(mise activate bash)" >/dev/null 2>&1 || return 1
    if mise current node >/dev/null 2>&1 || mise current nodejs >/dev/null 2>&1; then
      ok "activated node env via mise"
      return 0
    fi
  fi

  if have_nvm_config "$root"; then
    local nvm_dir=${NVM_DIR:-$HOME/.nvm}
    if [[ -s "$nvm_dir/nvm.sh" ]]; then
      # shellcheck disable=SC1090
      source "$nvm_dir/nvm.sh"
      if [[ -f "$root/.nvmrc" ]]; then
        nvm use >/dev/null 2>&1 && { ok "activated node env via nvm"; return 0; }
      elif [[ -f "$root/.node-version" ]]; then
        nvm use "$(cat "$root/.node-version")" >/dev/null 2>&1 && { ok "activated node env via nvm"; return 0; }
      fi
    fi
  fi
  return 1
}

prepare_repo_runtime() {
  local root=${1:-.} yes_flag=${2:-false}
  local used_git_go_env=false
  if [[ -x "$_BIN/git-go-env" ]]; then
    used_git_go_env=true
    if ! source "$_BIN/git-go-env" --activate-existing -q; then
      if $yes_flag; then
        "$_BIN/git-go-env" --yes -q || true
      else
        "$_BIN/git-go-env" -q || true
      fi
      source "$_BIN/git-go-env" --activate-existing -q || true
    fi
  fi
  $used_git_go_env || source_repo_dotenv "$root" || true
}

push_if_remote() {
  # push_if_remote [confirm_push] — fetch, push when ahead, else show styled status
  local confirm_push=${1:-true}
  local remote branch upstream ahead behind action_desc

  remote=$(git_default_remote 2>/dev/null || true)
  if [[ -z "$remote" ]]; then
    show_git_status_summary "no remote configured"
    return 0
  fi

  branch=$(git_branch_name)
  upstream=$(git_upstream_ref)

  git_fetch_remote_state "$remote"

  ahead=0
  behind=0
  if [[ -n "$upstream" ]]; then
    read -r behind ahead < <(git_ahead_behind_counts "$upstream")
  elif git rev-parse --verify HEAD >/dev/null 2>&1; then
    ahead=$(git rev-list --count HEAD 2>/dev/null || printf '0')
  fi

  if (( ahead == 0 )); then
    show_git_status_summary "nothing to push"
    return 0
  fi

  action_desc="pushing $branch to $remote"

  if $confirm_push; then
    confirm "Push to $remote?" || { skip "not pushed"; return 0; }
  else
    say "${C_b}${action_desc}${C_x}"
  fi

  if [[ -n "$upstream" ]]; then
    run_quiet "pull --rebase" git pull --rebase --autostash || die "rebase failed"
    run_quiet "push" git push || die "push failed"
  else
    run_quiet "push" git push -u "$remote" "$branch" || die "push failed"
  fi
  ok "pushed to $remote"
}

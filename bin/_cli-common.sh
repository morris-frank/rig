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

require_git_repo() {
  git rev-parse --git-dir >/dev/null 2>&1 || die "not a git repository"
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

detect_project_type() {
  local root=${1:-.}
  if [[ -f "$root/package.json" || -f "$root/pnpm-lock.yaml" || -f "$root/package-lock.json" || -f "$root/yarn.lock" ]]; then
    printf '%s\n' node
    return 0
  fi
  if [[ -f "$root/pyproject.toml" || -f "$root/requirements.txt" || -f "$root/environment.yml" || -f "$root/environment.yaml" || -f "$root/conda.yml" || -f "$root/conda.yaml" ]]; then
    printf '%s\n' python
    return 0
  fi
  if compgen -G "$root/*.py" >/dev/null; then
    printf '%s\n' python
    return 0
  fi
  printf '%s\n' bare
}

source_repo_dotenv() {
  local root status dotenv
  root=${1:-.}
  dotenv="$root/.env"
  [[ -f "$dotenv" ]] || return 1
  set -a
  # shellcheck disable=SC1090
  if source "$dotenv"; then
    status=0
  else
    status=$?
  fi
  set +a
  [[ $status -eq 0 ]] || return "$status"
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

ensure_python_env() {
  local root=${1:-.} yes_flag=${2:-false}
  [[ -x "$_BIN/git-go-mamba" ]] || { warn "git-go-mamba not found in $_BIN"; return 1; }

  if source "$_BIN/git-go-mamba" --activate-existing -q; then
    return 0
  fi

  if $yes_flag || confirm "Create/update Python environment (git-go-mamba)?"; then
    "$_BIN/git-go-mamba" -q || { warn "git-go-mamba failed"; return 1; }
    source "$_BIN/git-go-mamba" --activate-existing -q || { warn "created Python env but could not activate it"; return 1; }
    ok "created Python environment"
    return 0
  fi

  skip "skipped Python environment"
  return 1
}

ensure_node_env() {
  local root=${1:-.} yes_flag=${2:-false}
  if activate_node_env "$root"; then
    return 0
  fi

  if ! command -v mise >/dev/null 2>&1; then
    warn "mise not found; skipping Node environment setup"
    return 1
  fi

  if $yes_flag || confirm "Create/use Node environment with mise (node@lts)?"; then
    run_quiet "configuring node env" mise use -y node@lts || { warn "mise use failed"; return 1; }
    activate_node_env "$root" || { warn "node env configured but could not activate it"; return 1; }
    ok "created Node environment"
    return 0
  fi

  skip "skipped Node environment"
  return 1
}

prepare_repo_runtime() {
  local root=${1:-.} yes_flag=${2:-false} project_type
  project_type=$(detect_project_type "$root")
  case "$project_type" in
    python) ensure_python_env "$root" "$yes_flag" || true ;;
    node) ensure_node_env "$root" "$yes_flag" || true ;;
  esac
  source_repo_dotenv "$root" || true
}

push_if_remote() {
  # push_if_remote [confirm_push] — pull --rebase then push when a remote exists
  local confirm_push=${1:-true}
  local remote branch upstream
  remote=origin
  git remote get-url "$remote" >/dev/null 2>&1 || remote=$(git remote | head -1)
  [[ -n "$remote" ]] || return 0

  branch=$(git rev-parse --abbrev-ref HEAD)
  upstream=$(git rev-parse --abbrev-ref @{u} 2>/dev/null || true)

  if $confirm_push; then
    confirm "Push to $remote?" || { skip "not pushed"; return 0; }
  else
    say "${C_b}Nothing to commit. Pushing to $remote...${C_x}"
  fi

  if [[ -n "$upstream" ]]; then
    run_quiet "pull --rebase" git pull --rebase --autostash || die "rebase failed"
    run_quiet "push" git push || die "push failed"
  else
    run_quiet "push" git push -u "$remote" "$branch" || die "push failed"
  fi
  ok "pushed to $remote"
}

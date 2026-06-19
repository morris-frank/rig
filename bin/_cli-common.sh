# Shared helpers for ~/.local/bin bash scripts.
# shellcheck shell=bash

if [[ -t 2 ]]; then
  C_b=$'\033[1m' C_d=$'\033[2m' C_g=$'\033[32m' C_y=$'\033[33m' C_r=$'\033[31m' C_x=$'\033[0m'
else
  C_b= C_d= C_g= C_y= C_r= C_x=
fi

die() { printf '%b%b\n' "${C_r}✗${C_x} " "$*" >&2; exit 1; }
say() { printf '%b\n' "$*" >&2; }
warn() { printf '%b%b\n' "${C_y}!${C_x} " "$*" >&2; }
ok() { printf '%b%b\n' "${C_g}✓${C_x} " "$*" >&2; }
skip() { printf '%b%b\n' "${C_d}−${C_x} " "$*" >&2; }

say_quiet() {
  [[ "${quiet:-false}" == true ]] && return 0
  say "$@"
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
  [[ -x "$_BIN/git-mamba" ]] || { warn "git-mamba not found in $_BIN"; return 1; }

  if source "$_BIN/git-mamba" --activate-existing -q; then
    return 0
  fi

  if $yes_flag || confirm "Create/update Python environment (git-mamba)?"; then
    "$_BIN/git-mamba" -q || { warn "git-mamba failed"; return 1; }
    source "$_BIN/git-mamba" --activate-existing -q || { warn "created Python env but could not activate it"; return 1; }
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

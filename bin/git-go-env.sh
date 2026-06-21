#!/usr/bin/env bash
# git-go-env — detect repo runtime, activate existing env, or offer to create one]

git_go_env_is_sourced() {
  if [[ -n "${BASH_SOURCE[0]:-}" ]]; then
    [[ "${BASH_SOURCE[0]}" != "${0}" ]]
    return
  fi
  if [[ -n "${ZSH_VERSION:-}" ]]; then
    [[ "${ZSH_EVAL_CONTEXT:-}" == *:file* ]]
    return
  fi
  return 1
}

if git_go_env_is_sourced; then
  set -uo pipefail
  _GIT_GO_ENV_SOURCED=true
else
  set -euo pipefail
  _GIT_GO_ENV_SOURCED=false
fi

resolve_script_dir() {
  local source
  if [[ -n "${BASH_SOURCE[0]:-}" ]]; then
    source="${BASH_SOURCE[0]}"
  elif [[ -n "${ZSH_VERSION:-}" ]]; then
    source=$(eval 'printf "%s" "${funcfiletrace[1]%:*}"')
  else
    source=$0
  fi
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

CONDA_SPECS=(environment.yml environment.yaml conda.yml conda.yaml)

quiet=false
force=false
yes=false
print_activate=false
activate_existing=false
runtime_override=""
env_name_override=""
git_progress_state_reset

usage() {
  say_quiet "Usage: git-go-env [-f] [-q] [-y] [--runtime python|node] [-n NAME] [--print-activate] [--activate-existing]"
  say_quiet "  detects node/python repos, activates an existing env, or offers to create one"
  say_quiet "  writes .no-env, .no-python-env, or .no-node-env when creation is declined"
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    -f | --force) force=true ;;
    -q | --quiet) quiet=true ;;
    -y | --yes) yes=true ;;
    --print-activate) print_activate=true ;;
    --activate-existing) activate_existing=true ;;
    --runtime)
      runtime_override=$2
      shift 2
      continue
      ;;
    -n | --name | --env-name)
      env_name_override=$2
      shift 2
      continue
      ;;
    -h | --help)
      usage 0
      if $_GIT_GO_ENV_SOURCED; then return 0; else exit 0; fi
      ;;
    *) die "unknown option: $1" ;;
  esac
  shift
done

mamba_bin() {
  command -v mamba >/dev/null 2>&1 && {
    echo mamba
    return
  }
  command -v micromamba >/dev/null 2>&1 && {
    echo micromamba
    return
  }
  return 1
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

sanitize_env_name() {
  local n
  n=$(printf '%s' "$1" | tr -c '[:alnum:]_-' '_' | sed -E 's/^_+|_+$//g')
  printf '%s' "${n:-repo}"
}

detect_project_runtimes() {
  local root=${1:-.} found=false
  if [[ -f "$root/package.json" || -f "$root/pnpm-lock.yaml" || -f "$root/package-lock.json" || -f "$root/yarn.lock" ]]; then
    printf '%s\n' node
    found=true
  fi
  if [[ -f "$root/pyproject.toml" || -f "$root/requirements.txt" || -f "$root/environment.yml" || -f "$root/environment.yaml" || -f "$root/conda.yml" || -f "$root/conda.yaml" ]]; then
    printf '%s\n' python
    found=true
  elif find "$root" -maxdepth 1 -type f -name '*.py' -print -quit | grep -q .; then
    printf '%s\n' python
    found=true
  fi
  $found || printf '%s\n' bare
}

python_env_exists() {
  local bin=$1 env_name=$2
  "$bin" run -n "$env_name" true &>/dev/null
}

find_python_specs() {
  conda_spec="" req_spec="" pyproject_spec=""
  local f
  for f in "${CONDA_SPECS[@]}"; do
    [[ -f "$repo_root/$f" ]] && {
      conda_spec="$repo_root/$f"
      break
    }
  done
  [[ -f "$repo_root/requirements.txt" ]] && req_spec="$repo_root/requirements.txt"
  [[ -f "$repo_root/pyproject.toml" ]] && pyproject_spec="$repo_root/pyproject.toml"
}

create_pyproject_spec() {
  local project_name=$1 target="$repo_root/pyproject.toml"
  if ! $yes && ! confirm "No Python spec found. Create pyproject.toml?"; then
    write_env_lock "$repo_root" python
    say_quiet "skipped Python environment"
    return 1
  fi
  cat >"$target" <<EOF
[build-system]
requires = ["setuptools>=68"]
build-backend = "setuptools.build_meta"

[project]
name = "$project_name"
version = "0.1.0"
requires-python = ">=3.10"
dependencies = []
EOF
  pyproject_spec="$target"
  say_quiet "created: $target"
}

run_mamba() {
  local title=$1 bin=$2
  shift 2
  if $quiet; then
    "$bin" "$@"
  else
    run_quiet "$title" "$bin" "$@"
  fi
}

python_pip_install() {
  local bin=$1
  [[ -z "${req_spec:-}" && -z "${pyproject_spec:-}" ]] && return 0
  run_mamba "upgrading pip" "$bin" run -n "$env_name" python -m pip install -U pip
  [[ -n "${req_spec:-}" ]] && run_mamba "installing requirements" "$bin" run -n "$env_name" python -m pip install -r "$req_spec"
  [[ -n "${pyproject_spec:-}" ]] && run_mamba "installing project" "$bin" run -n "$env_name" python -m pip install "$repo_root"
}

create_python_env() {
  local bin=$1
  if [[ -n "${conda_spec:-}" ]]; then
    run_mamba "creating environment" "$bin" env create -n "$env_name" -f "$conda_spec" -y || return 1
    [[ -z "${req_spec:-}" && -z "${pyproject_spec:-}" ]] && return 0
  else
    run_mamba "creating environment" "$bin" create -n "$env_name" python -y || return 1
  fi
  python_pip_install "$bin"
}

reinstall_python_env() {
  local bin=$1
  [[ -n "${conda_spec:-}" ]] && run_mamba "updating environment" "$bin" env update -n "$env_name" -f "$conda_spec" -y
  python_pip_install "$bin"
}

shell_hook_and_activate_python() {
  local bin=$1
  [[ -n "${ZSH_VERSION:-}" ]] && eval "$("$bin" shell hook -s zsh)" || eval "$("$bin" shell hook -s bash)"
  "$bin" activate "$env_name"
}

print_python_activate() {
  local bin=$1 shell_name
  shell_name=bash
  [[ -n "${ZSH_VERSION:-}" ]] && shell_name=zsh
  printf 'eval "$(%s shell hook -s %s)" && %s activate %s\n' "$bin" "$shell_name" "$bin" "$env_name"
}

print_node_activate() {
  local root=$1 nvm_dir shell_name
  shell_name=bash
  [[ -n "${ZSH_VERSION:-}" ]] && shell_name=zsh
  if have_mise_node_config "$root" && command -v mise >/dev/null 2>&1; then
    printf 'eval "$(mise activate %s)"\n' "$shell_name"
    return 0
  fi

  nvm_dir=${NVM_DIR:-$HOME/.nvm}
  if have_nvm_config "$root" && [[ -s "$nvm_dir/nvm.sh" ]]; then
    if [[ -f "$root/.nvmrc" ]]; then
      printf 'source %q && nvm use >/dev/null\n' "$nvm_dir/nvm.sh"
    else
      printf 'source %q && nvm use %q >/dev/null\n' "$nvm_dir/nvm.sh" "$(cat "$root/.node-version")"
    fi
    return 0
  fi
  return 1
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
        nvm use >/dev/null 2>&1 && {
          ok "activated node env via nvm"
          return 0
        }
      elif [[ -f "$root/.node-version" ]]; then
        nvm use "$(cat "$root/.node-version")" >/dev/null 2>&1 && {
          ok "activated node env via nvm"
          return 0
        }
      fi
    fi
  fi
  return 1
}

print_dotenv_activate() {
  local root=$1
  [[ -f "$root/.env" ]] || return 1
  printf ' && set -a && source %q && set +a' "$root/.env"
}

finalize_repo_env() {
  local root=$1
  if $_GIT_GO_ENV_SOURCED; then
    source_repo_dotenv "$root" || true
  elif ! $print_activate; then
    source_repo_dotenv "$root" || true
  fi
}

choose_runtime() {
  local root=$1
  local runtimes=()
  local runtime

  while IFS= read -r runtime; do
    [[ "$runtime" == bare ]] || runtimes+=("$runtime")
  done < <(detect_project_runtimes "$root")

  case "${#runtimes[@]}" in
    0) return 1 ;;
    1)
      printf '%s' "${runtimes[0]}"
      return 0
      ;;
  esac

  if [[ -n "$runtime_override" ]]; then
    printf '%s' "$runtime_override"
    return 0
  fi

  if $yes || [[ ! -t 0 ]]; then
    printf '%s' "${runtimes[0]}"
    return 0
  fi

  cli_gum choose --header "Runtime" --selected "${runtimes[0]}" "${runtimes[@]}"
}

activate_existing_python() {
  local bin
  bin=$(mamba_bin) || return 1
  env_name=$([[ -n "$env_name_override" ]] && sanitize_env_name "$env_name_override" || sanitize_env_name "$(repo_basename "$repo_root")")
  python_env_exists "$bin" "$env_name" || return 1
  say_quiet "activating existing mamba env: $env_name"
  if $_GIT_GO_ENV_SOURCED; then
    shell_hook_and_activate_python "$bin"
  elif $print_activate; then
    print_python_activate "$bin"
  else
    say_quiet "$(style_text success "ready"): mamba activate $env_name  (or: source git-go-env --runtime python --activate-existing)"
  fi
}

activate_existing_node() {
  if $_GIT_GO_ENV_SOURCED; then
    activate_node_env "$repo_root" && return 0
    return 1
  fi

  if $print_activate; then
    print_node_activate "$repo_root" && return 0
  fi

  if have_mise_node_config "$repo_root" && command -v mise >/dev/null 2>&1; then
    local shell_name=bash
    [[ -n "${ZSH_VERSION:-}" ]] && shell_name=zsh
    say_quiet "$(style_text success "ready"): eval \"\$(mise activate $shell_name)\""
    return 0
  fi

  local nvm_dir=${NVM_DIR:-$HOME/.nvm}
  if have_nvm_config "$repo_root" && [[ -s "$nvm_dir/nvm.sh" ]]; then
    say_quiet "$(style_text success "ready"): source $nvm_dir/nvm.sh && nvm use"
    return 0
  fi

  return 1
}

create_runtime() {
  case "$runtime" in
    python)
      if env_lock_exists "$repo_root" python && ! $force; then
        say_quiet "skipped Python environment ($(basename "$(env_lock_path "$repo_root" "python")"))"
        return 1
      fi
      local bin
      bin=$(mamba_bin) || {
        warn "mamba or micromamba not in PATH"
        return 1
      }
      env_name=$([[ -n "$env_name_override" ]] && sanitize_env_name "$env_name_override" || sanitize_env_name "$(repo_basename "$repo_root")")
      find_python_specs
      if [[ -z "${conda_spec:-}" && -z "${req_spec:-}" && -z "${pyproject_spec:-}" ]]; then
        create_pyproject_spec "$env_name" || return 1
      fi
      say_quiet "repo: $repo_root · runtime: python · env: $env_name"
      if python_env_exists "$bin" "$env_name"; then
        if $force; then
          say_quiet "reinstall (-f)"
          reinstall_python_env "$bin" || die "reinstall failed"
        else
          say_quiet "env exists; skip install (use -f)"
        fi
      else
        if ! $yes && ! confirm "Create/update Python environment?"; then
          write_env_lock "$repo_root" python
          say_quiet "skipped Python environment"
          return 1
        fi
        create_python_env "$bin" || die "create failed"
      fi
      clear_env_lock "$repo_root" python
      ;;
    node)
      if env_lock_exists "$repo_root" node && ! $force; then
        say_quiet "skipped Node environment ($(basename "$(env_lock_path "$repo_root" "node")"))"
        return 1
      fi
      if activate_existing_node; then
        clear_env_lock "$repo_root" node
        return 0
      fi
      command -v mise >/dev/null 2>&1 || {
        warn "mise not found; skipping Node environment setup"
        return 1
      }
      if ! $yes && ! confirm "Create/use Node environment with mise (node@lts)?"; then
        write_env_lock "$repo_root" node
        say_quiet "skipped Node environment"
        return 1
      fi
      run_quiet "configuring node env" mise use -y node@lts || die "mise use failed"
      activate_existing_node || {
        warn "node env configured but could not activate it"
        return 1
      }
      clear_env_lock "$repo_root" node
      ;;
    *)
      return 1
      ;;
  esac
}

repo_root=$(git rev-parse --show-toplevel 2>/dev/null || pwd)
git_progress_log detect "repo_root=$repo_root" false 1 3
runtime=${runtime_override:-$(choose_runtime "$repo_root" || true)}
if [[ -z "$runtime" ]]; then
  if [[ -f "$repo_root/.env" ]]; then
    git_progress_log runtime "no language runtime; sourcing .env only" false 2 3
    finalize_repo_env "$repo_root"
    if $_GIT_GO_ENV_SOURCED; then return 0; else exit 0; fi
  fi
  if $_GIT_GO_ENV_SOURCED; then return 1; else exit 1; fi
fi

if $activate_existing; then
  git_progress_log runtime "activating existing $runtime env" false 2 3
  status=1
  case "$runtime" in
    python) activate_existing_python && status=0 ;;
    node) activate_existing_node && status=0 ;;
    *) status=1 ;;
  esac
  [[ $status -eq 0 ]] && finalize_repo_env "$repo_root"
  if $_GIT_GO_ENV_SOURCED; then return "$status"; else exit "$status"; fi
fi

if create_runtime; then
  git_progress_log runtime "runtime ready: $runtime" false 3 3
  if $print_activate; then
    case "$runtime" in
      python)
        bin=$(mamba_bin) || { if $_GIT_GO_ENV_SOURCED; then return 1; else exit 1; fi; }
        print_python_activate "$bin"
        print_dotenv_activate "$repo_root" || true
        ;;
      node)
        print_node_activate "$repo_root" || true
        print_dotenv_activate "$repo_root" || true
        ;;
    esac
  elif $_GIT_GO_ENV_SOURCED; then
    case "$runtime" in
      python)
        bin=$(mamba_bin) || return 1
        shell_hook_and_activate_python "$bin"
        ;;
      node)
        activate_existing_node || true
        ;;
    esac
    finalize_repo_env "$repo_root"
  else
    finalize_repo_env "$repo_root"
  fi
else
  if $_GIT_GO_ENV_SOURCED; then return 1; else exit 1; fi
fi

if $_GIT_GO_ENV_SOURCED; then return 0; else exit 0; fi

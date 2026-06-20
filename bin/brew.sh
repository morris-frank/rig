#!/usr/bin/env bash
# brew — wrap install so the global Brewfile stays in sync
set -euo pipefail

resolve_script_path() {
  local source="${BASH_SOURCE[0]:-$0}"
  while [[ -L "$source" ]]; do
    local dir
    dir="$(cd "$(dirname "$source")" && pwd)"
    source="$(readlink "$source")"
    [[ "$source" == /* ]] || source="$dir/$source"
  done
  printf '%s\n' "$(cd "$(dirname "$source")" && pwd)/$(basename "$source")"
}

SCRIPT_PATH="$(resolve_script_path)"
SCRIPT_DIR="$(cd "$(dirname "$SCRIPT_PATH")" && pwd)"
# shellcheck source=_cli-common.sh
source "$SCRIPT_DIR/_cli-common.sh"

find_real_brew() {
  if [[ -n "${BREW_REAL_BIN:-}" ]]; then
    [[ -x "$BREW_REAL_BIN" ]] || die "BREW_REAL_BIN is not executable: $BREW_REAL_BIN"
    printf '%s\n' "$BREW_REAL_BIN"
    return 0
  fi

  if [[ -x /opt/homebrew/bin/brew ]]; then
    printf '%s\n' /opt/homebrew/bin/brew
    return 0
  fi

  if [[ -x /usr/local/bin/brew ]]; then
    printf '%s\n' /usr/local/bin/brew
    return 0
  fi

  die "Could not find the real brew binary"
}

main() {
  local real_brew
  real_brew="$(find_real_brew)"

  case "${1:-}" in
    install)
      shift
      (($# > 0)) || die "brew install requires at least one package"
      warn "Intercepting brew install to keep the global Brewfile in sync."
      say "Running: brew bundle add --global $*"
      "$real_brew" bundle add --global "$@"
      say "Running: brew bundle install --global"
      exec "$real_brew" bundle install --global
      ;;
    uninstall | remove | rm)
      local subcommand="$1"
      local arg bundle_remove_args=()
      local names=()
      shift
      (($# > 0)) || die "brew $subcommand requires at least one package"
      for arg in "$@"; do
        case "$arg" in
          --formula | --formulae)
            bundle_remove_args+=(--formula)
            ;;
          --cask | --casks)
            bundle_remove_args+=(--cask)
            ;;
          -*) ;;
          *)
            names+=("$arg")
            ;;
        esac
      done
      ((${#names[@]} > 0)) || die "brew $subcommand requires at least one package name"
      warn "Intercepting brew $subcommand to keep the global Brewfile in sync."
      say "Running: brew $subcommand $*"
      "$real_brew" "$subcommand" "$@"
      say "Running: brew bundle remove --global ${bundle_remove_args[*]} ${names[*]}"
      exec "$real_brew" bundle remove --global "${bundle_remove_args[@]}" "${names[@]}"
      ;;
    *)
      exec "$real_brew" "$@"
      ;;
  esac
}

main "$@"

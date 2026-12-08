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
# shellcheck source=.cli-common.sh
source "$SCRIPT_DIR/.cli-common.sh"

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

# Resolve the global Brewfile the same way `brew bundle --global` does.
global_brewfile() {
  if [[ -n "${HOMEBREW_BUNDLE_FILE_GLOBAL:-}" ]]; then
    printf '%s\n' "$HOMEBREW_BUNDLE_FILE_GLOBAL"
  elif [[ -f "$HOME/.homebrew/Brewfile" ]]; then
    printf '%s\n' "$HOME/.homebrew/Brewfile"
  else
    printf '%s\n' "$HOME/.Brewfile"
  fi
}

# True if $2 is already listed as a brew/cask entry in the Brewfile at $1,
# matching either the full token or its base name after any tap prefix.
brewfile_has() {
  local file="$1" name="$2"
  [[ -f "$file" ]] || return 1
  awk -v name="$name" '
    /^[[:space:]]*(brew|cask)[[:space:]]+"/ {
      s = index($0, "\"")
      rest = substr($0, s + 1)
      tok = substr(rest, 1, index(rest, "\"") - 1)
      n = split(tok, parts, "/")
      if (tok == name || parts[n] == name) { found = 1; exit }
    }
    END { exit(found ? 0 : 1) }
  ' "$file"
}

main() {
  local real_brew
  real_brew="$(find_real_brew)"

  case "${1:-}" in
    install)
      shift
      (($# > 0)) || die "brew install requires at least one package"
      warn "Intercepting brew install to keep the global Brewfile in sync."
      local brewfile arg add_flags=() names_to_add=()
      brewfile="$(global_brewfile)"
      for arg in "$@"; do
        case "$arg" in
          --cask | --casks) add_flags+=(--cask) ;;
          --formula | --formulae) add_flags+=(--formula) ;;
          -*) ;;
          *)
            if brewfile_has "$brewfile" "$arg"; then
              skip "$arg already in the global Brewfile"
            else
              names_to_add+=("$arg")
            fi
            ;;
        esac
      done
      if ((${#names_to_add[@]} > 0)); then
        say "Running: brew bundle add --global ${add_flags[*]:-} ${names_to_add[*]}"
        "$real_brew" bundle add --global ${add_flags[@]+"${add_flags[@]}"} "${names_to_add[@]}"
      else
        say "Nothing new to add to the global Brewfile."
      fi
      # Install only what was asked; `bundle install` would also upgrade everything else.
      say "Running: brew install $*"
      exec "$real_brew" install "$@"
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
      say "Running: brew bundle remove --global ${bundle_remove_args[*]:-} ${names[*]}"
      exec "$real_brew" bundle remove --global ${bundle_remove_args[@]+"${bundle_remove_args[@]}"} "${names[@]}"
      ;;
    *)
      exec "$real_brew" "$@"
      ;;
  esac
}

main "$@"

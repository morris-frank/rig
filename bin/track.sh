#!/usr/bin/env bash
# track — file something into the vault inbox, date-prefixed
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

vault="${SOILYTIX_VAULT:-${MARIO_VAULT_DIR:?neither SOILYTIX_VAULT nor MARIO_VAULT_DIR is set}}"
inbox="${vault%/}/private/_inbox"
[[ -d "$inbox" ]] || die "no inbox: $inbox"

files=("$@")
if [[ ${#files[@]} -eq 0 ]]; then
  require_cmd fzf
  picked="$(find . -maxdepth 1 -mindepth 1 ! -name '.*' | sed 's|^\./||' | sort | fzf --multi --prompt='track > ')" ||
    die "nothing picked"
  [[ -n "$picked" ]] || die "nothing picked"
  IFS=$'\n' read -r -d '' -a files < <(printf '%s\0' "$picked")
fi

if confirm "Move (No = copy)?"; then
  action=(mv)
  verb="moved"
else
  action=(cp -R)
  verb="copied"
fi

for src in "${files[@]}"; do
  [[ -e "$src" ]] || die "no such file: $src"
  name="$(basename "$src")"
  [[ "$name" =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2} ]] || name="$(date +%F) $name"
  dest="$inbox/$name"
  [[ -e "$dest" ]] && die "already in the inbox: $name"
  "${action[@]}" "$src" "$dest"
  ok "$verb → _inbox/$name"
done

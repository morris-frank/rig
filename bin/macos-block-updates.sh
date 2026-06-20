#!/usr/bin/env bash
# macos-block-updates — toggle /etc/hosts blocks for Apple software update servers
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
# shellcheck source=_cli-common.sh
source "$_BIN/_cli-common.sh"

HOSTS="/etc/hosts"
BEGIN_MARKER="# >>> macos-block-updates >>>"
END_MARKER="# <<< macos-block-updates <<<"

DOMAINS=(
  swscan.apple.com
  swcdn.apple.com
  swdownload.apple.com
  mesu.apple.com
  appldnld.apple.com
)

yes=false
usage() {
  say "Usage: macos-block-updates [-y]"
  say "  Toggle Apple software-update host blocks in /etc/hosts (requires sudo)."
  exit "${1:-0}"
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    -y | --yes) yes=true ;;
    -h | --help) usage 0 ;;
    *) die "unknown option: $1 (macos-block-updates -h)" ;;
  esac
  shift
done

[[ -r "$HOSTS" ]] || die "cannot read $HOSTS"

block_active() {
  grep -qF "$BEGIN_MARKER" "$HOSTS"
}

show_state() {
  if block_active; then
    say "$(style_text strong "State")  $(style_text success "blocked") — Apple software update hosts resolve to 127.0.0.1"
  else
    say "$(style_text strong "State")  $(style_text faint "not blocked") — Apple software update hosts use normal DNS"
  fi
  for d in "${DOMAINS[@]}"; do
    say "  ${d}"
  done
}

build_block() {
  printf '%s\n' "$BEGIN_MARKER"
  for d in "${DOMAINS[@]}"; do
    printf '127.0.0.1 %s\n' "$d"
  done
  printf '%s\n' "$END_MARKER"
}

write_hosts() {
  local src_file=$1
  if ! sudo cp "$src_file" "$HOSTS"; then
    die "failed to write $HOSTS (sudo required)"
  fi
}

enable_block() {
  local tmp content
  tmp=$(mktemp "${TMPDIR:-/tmp}/macos-block-updates.XXXXXX")
  if block_active; then
    rm -f "$tmp"
    die "block already active"
  fi
  content=$(cat "$HOSTS")
  [[ -n "$content" && "$content" != *$'\n' ]] && content+=$'\n'
  {
    printf '%s' "$content"
    build_block
  } >"$tmp"
  write_hosts "$tmp"
  rm -f "$tmp"
}

disable_block() {
  local tmp
  tmp=$(mktemp "${TMPDIR:-/tmp}/macos-block-updates.XXXXXX")
  if ! block_active; then
    rm -f "$tmp"
    die "block not active"
  fi
  awk -v begin="$BEGIN_MARKER" -v end="$END_MARKER" '
    $0 == begin { skip = 1; next }
    $0 == end { skip = 0; next }
    skip { next }
    { print }
  ' "$HOSTS" >"$tmp"
  write_hosts "$tmp"
  rm -f "$tmp"
}

show_state

if block_active; then
  say ""
  say "$(style_text strong "Plan")  $(style_text warning "unblock") — remove managed entries from $HOSTS"
else
  say ""
  say "$(style_text strong "Plan")  $(style_text warning "block") — add managed entries to $HOSTS"
  for d in "${DOMAINS[@]}"; do
    say "  127.0.0.1 ${d}"
  done
fi

confirm_yes "$yes"

if block_active; then
  disable_block
  ok "Apple software update hosts unblocked"
else
  enable_block
  ok "Apple software update hosts blocked"
fi

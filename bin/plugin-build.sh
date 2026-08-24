#!/usr/bin/env bash
# plugin-build — package plugin/ for Claude, and optionally install it.
#
# Extracted verbatim in behaviour from `maurice cowork` / `maurice claude`,
# which were the only two subcommands of the deleted CLI that nothing else
# replaced. Kept as its own script rather than folded into relink, because
# linking dotfiles and packaging a plugin have nothing to do with each other.
#
#   plugin-build          build dist/<name>.plugin for Claude CoWork
#   plugin-build claude   register the marketplace and install via the CLI
#
# Sources nothing, so it works before the dotfiles are linked.
set -euo pipefail

self=${BASH_SOURCE[0]:-$0}
while [[ -L $self ]]; do
  d=$(cd -- "$(dirname -- "$self")" && pwd -P)
  self=$(readlink -- "$self")
  [[ $self == /* ]] || self=$d/$self
done
repo=$(cd -- "$(dirname -- "$self")/../../.." && pwd -P)

plugin_dir=$repo/plugin
plugin_manifest=$plugin_dir/.claude-plugin/plugin.json
market_manifest=$repo/.claude-plugin/marketplace.json
dist=$repo/dist

die() { printf 'plugin-build: %s\n' "$1" >&2; exit 1; }

# First top-level "name": "..." value in a JSON file.
json_name() {
  grep -oE '"name"[[:space:]]*:[[:space:]]*"[^"]*"' "$1" | head -1 | sed -E 's/.*"([^"]*)"$/\1/'
}

[[ -f $plugin_manifest ]] || die "missing plugin manifest: $plugin_manifest"
name=$(json_name "$plugin_manifest")
[[ -n $name ]] || die "could not read a plugin name from $plugin_manifest"

if [[ ${1:-cowork} == claude ]]; then
  market=$(json_name "$market_manifest")
  [[ -n $market ]] || die "could not read a marketplace name from $market_manifest"
  command -v claude >/dev/null 2>&1 || {
    printf 'plugin-build: no claude CLI. Run these by hand:\n'
    printf '  claude plugin marketplace add %s\n' "$repo"
    printf '  claude plugin install %s@%s\n' "$name" "$market"
    exit 1
  }
  # Add the marketplace, or refresh it if it is already registered.
  claude plugin marketplace add "$repo" 2>/dev/null ||
    claude plugin marketplace update "$market" ||
    true
  claude plugin install "$name@$market"
  printf 'installed %s@%s — restart Claude Code to load it\n' "$name" "$market"
  exit 0
fi

command -v rsync >/dev/null 2>&1 || die "rsync is required"
command -v zip >/dev/null 2>&1 || die "zip is required"
if command -v claude >/dev/null 2>&1; then
  claude plugin validate "$plugin_dir" >/dev/null 2>&1 ||
    printf 'plugin-build: manifest validation reported issues\n' >&2
fi

stage=$(mktemp -d)
trap 'rm -rf "$stage"' EXIT

# -L dereferences the skills/agents symlinks into real files, so the bundle is
# self-contained. .system/ is local-only and never published.
rsync -aL \
  --exclude='.system' \
  --exclude='.DS_Store' \
  --exclude='.gitignore' \
  "$plugin_dir"/ "$stage"/

mkdir -p "$dist"
out=$dist/$name.plugin
rm -f "$out"
tmp=$(mktemp -u).zip
(cd "$stage" && zip -rq "$tmp" . -x '*.DS_Store')
mv "$tmp" "$out"

printf 'built %s\n' "$out"
printf 'Open it in Claude CoWork and accept the plugin.\n'
[[ -t 1 ]] && command -v open >/dev/null 2>&1 && open -R "$out" >/dev/null 2>&1 || true

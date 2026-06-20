#!/usr/bin/env bash
# git blame-share — line counts and share by author email at rev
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

usage() {
  printf '%s\n' \
    "Usage: git blame-share 'email' [email ...] [rev]" \
    "Example: git blame-share 'mfr@mbfr.de' HEAD" >&2
  exit 1
}

[[ $# -ge 1 ]] || usage
git rev-parse --git-dir >/dev/null 2>&1 || die "not a git repository"

possible_rev="${!#}"
if git rev-parse --verify "$possible_rev" >/dev/null 2>&1; then
  rev="$possible_rev"
  author_emails=("${@:1:$(($# - 1))}")
else
  rev="HEAD"
  author_emails=("$@")
fi

results="$({
  git ls-files \
    '*.ts' '*.tsx' '*.js' '*.jsx' '*.mjs' '*.cjs' \
    '*.css' '*.scss' '*.md' '*.sql' '*.sh' '*.py' | while IFS= read -r f; do
    grep -Iq . "$f" || continue
    git blame --line-porcelain "$rev" -- "$f" | awk -v file="$f" -v emails="$(
      IFS=\|
      echo "${author_emails[*]}"
    )" '
      BEGIN {
        n=split(emails, email_arr, /\|/)
        for (i=1;i<=n;i++) email_map[email_arr[i]]=1
        mine=0; total=0
      }
      /^author-mail / { a=substr($0,13); gsub(/[<>]/, "", a) }
      /^\t/ { total++; if (email_map[a]) mine++ }
      END { if (total > 0) printf "%8d\t%8d\t%s\n", mine, total, file }
    '
  done
} | sort -nr -k1,1)"

if [[ -n "$results" ]]; then
  printf '%s\n' "$results" | awk '
    { mine += $1; total += $2; if ($1 > 0) printf "%8d  %s\n", $1, $3 }
    END { if (total > 0) printf "\n%8d / %d lines (%.2f%%)\n", mine, total, 100 * mine / total }
  '
else
  echo "0 / 0 lines (0.00%)"
fi

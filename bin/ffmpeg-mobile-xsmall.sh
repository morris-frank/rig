#!/usr/bin/env bash
# ffmpeg-mobile-xsmall — batch H.264 max-1080p into mobile_encodings/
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

OUTPUT_DIR="mobile_encodings"
VIDEO_EXTENSIONS=(mkv mp4 avi mov wmv flv webm m4v mpg mpeg ts)

yes=false trash_after=false pixel_only=false verbose=false
input_dir="."

usage() {
  say "Usage: ffmpeg-mobile-xsmall [options] [dir]"
  say "  -y --yes  -v verbose  --trash  --pixel  -h"
  exit "${1:-0}"
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    -y|--yes) yes=true ;;
    --trash) trash_after=true ;;
    --pixel) pixel_only=true ;;
    -v|--verbose) verbose=true ;;
    -h|--help) usage 0 ;;
    -*) die "unknown option: $1" ;;
    *)
      [[ "$input_dir" == "." ]] || die "extra arg: $1"
      input_dir=$1
      ;;
  esac
  shift
done

[[ -d "$input_dir" ]] || die "not a directory: $input_dir"
input_dir=$(cd "$input_dir" && pwd)
$trash_after && command -v trash >/dev/null || die "--trash needs trash(1)"
command -v ffmpeg >/dev/null || die "ffmpeg not in PATH"

candidates=()
while IFS= read -r -d '' file; do candidates+=("$file"); done < <(
  for ext in "${VIDEO_EXTENSIONS[@]}"; do
    find "$input_dir" -type f \( -iname "*.${ext}" \) -print0
  done | sort -z -u
)

should_encode() {
  local file=$1 base rel out
  base=$(basename "$file")
  rel=${file#"$input_dir"/}; rel=${rel#/}
  [[ "$rel" == "${OUTPUT_DIR}"/* || "$rel" == "${OUTPUT_DIR}" ]] && return 1
  $pixel_only && [[ "$base" != PXL* ]] && return 1
  out="${input_dir}/${OUTPUT_DIR}/${base%.*}.mp4"
  [[ -f "$out" ]] && return 1
}

to_encode=()
for file in "${candidates[@]}"; do should_encode "$file" && to_encode+=("$file"); done
[[ ${#to_encode[@]} -gt 0 ]] || { say "nothing to encode"; exit 0; }

say "${C_b}Plan${C_x} (${#to_encode[@]}):"
for file in "${to_encode[@]}"; do
  rel=${file#"$input_dir"/}; rel=${rel#/}
  printf '  %s (%s)\n' "$rel" "$(du -h "$file" | cut -f1)" >&2
done

confirm_yes "$yes"

mkdir -p "${input_dir}/${OUTPUT_DIR}"
fail=0

encode_video() {
  local input_file=$1 base out rel log pid
  base=$(basename "$input_file")
  out="${input_dir}/${OUTPUT_DIR}/${base%.*}.mp4"
  rel=${input_file#"$input_dir"/}; rel=${rel#/}
  local -a ff=(ffmpeg -hide_banner -i "$input_file" -c:v libx264 -preset medium -crf 23
    -vf "scale='min(1920,iw)':'min(1080,ih)':force_original_aspect_ratio=decrease"
    -c:a aac -b:a 192k "$out")

  if $verbose; then
    say "${C_d}→${C_x} $rel"
    "${ff[@]}" -loglevel info || return 1
  else
    log=$(mktemp "${TMPDIR:-/tmp}/ffmpeg-mobile.XXXXXX")
    "${ff[@]}" -loglevel error >"$log" 2>&1 & pid=$!
    spin "$pid" "$rel"
    wait "$pid" || { cat "$log" >&2; rm -f "$log"; return 1; }
    rm -f "$log"
  fi
  $trash_after && trash "$input_file"
  say "${C_g}✓${C_x} $rel"
}

for file in "${to_encode[@]}"; do
  encode_video "$file" || fail=$((fail + 1))
done
(( fail == 0 )) || die "$fail failed"
say "${C_g}done${C_x} → ${input_dir}/${OUTPUT_DIR}/"

#!/usr/bin/env bash
# transcribe — OpenAI audio transcription with chunking for large files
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

verbose=false
usage() {
  say "Usage: transcribe [-v] INPUT_AUDIO [OUTPUT_BASENAME]"
  exit "${1:-1}"
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    -v | --verbose)
      verbose=true
      shift
      ;;
    -h | --help) usage 0 ;;
    -*) die "unknown option: $1" ;;
    *) break ;;
  esac
done

[[ $# -ge 1 && $# -le 2 ]] || usage
INPUT="$1"
[[ -f "$INPUT" ]] || die "not found: $INPUT"
: "${OPENAI_API_KEY:?OPENAI_API_KEY not set}"
require_cmd jq ffmpeg ffprobe curl

OUT_BASE="${2:-${INPUT%.*}.transcript}"
OUT_JSON="${OUT_BASE}.json"
OUT_TXT="${OUT_BASE}.txt"
PARTS_DIR="${OUT_BASE}.parts"
MODEL="gpt-4o-transcribe"
MAX_BYTES=$((25 * 1024 * 1024))
MAX_DURATION=1400
TARGET_DURATION=1320
AAC_BITRATE="64k"
SAFETY_NUM=85
SAFETY_DEN=100

transcribe_one() {
  local in_file=$1 out_json=$2
  curl -sS --fail-with-body https://api.openai.com/v1/audio/transcriptions \
    -H "Authorization: Bearer $OPENAI_API_KEY" \
    -F "file=@${in_file}" -F "model=${MODEL}" -F "response_format=json" \
    >"$out_json"
}

duration_seconds_int() {
  local dur
  dur=$(ffprobe -v error -show_entries format=duration -of default=nw=1:nk=1 "$1")
  awk -v d="$dur" 'BEGIN { printf "%d\n", (d < 1 ? 1 : int(d + 0.999999)) }'
}

size_based_chunk_seconds() {
  local kbps
  kbps="${AAC_BITRATE%k}"
  awk -v max="$MAX_BYTES" -v kbps="$kbps" -v n="$SAFETY_NUM" -v d="$SAFETY_DEN" '
    BEGIN {
      bps = (kbps * 1000) / 8
      c = int((max * n / d) / bps)
      print (c < 30 ? 30 : c)
    }'
}

DURATION=$(duration_seconds_int "$INPUT")
SIZE_BYTES=$(file_size "$INPUT")

if ((SIZE_BYTES <= MAX_BYTES && DURATION <= MAX_DURATION)); then
  run_quiet "transcribe" transcribe_one "$INPUT" "$OUT_JSON" || die "transcribe failed"
  jq -r '.text' "$OUT_JSON" >"$OUT_TXT"
  ok "$OUT_TXT"
  exit 0
fi

mkdir -p "$PARTS_DIR"
SIZE_SAFE_CHUNK=$(size_based_chunk_seconds)
CHUNK_SECONDS=$((SIZE_SAFE_CHUNK < TARGET_DURATION ? SIZE_SAFE_CHUNK : TARGET_DURATION))
((CHUNK_SECONDS >= 30)) || die "chunk too small: ${CHUNK_SECONDS}s"

say "chunk ${CHUNK_SECONDS}s · ${DURATION}s · ${SIZE_BYTES} bytes"

run_quiet "segment" ffmpeg -v error -y -i "$INPUT" -ac 1 -c:a aac -b:a "$AAC_BITRATE" \
  -f segment -segment_time "$CHUNK_SECONDS" -reset_timestamps 1 \
  "${PARTS_DIR}/part_%04d.m4a" || die "ffmpeg segment failed"

: >"$OUT_TXT"
echo '[' >"$OUT_JSON"
first=1
for part in "${PARTS_DIR}"/part_*.m4a; do
  [[ -e "$part" ]] || continue
  part_json="${part%.m4a}.json"
  part_txt="${part%.m4a}.txt"
  part_size=$(file_size "$part")
  part_duration=$(duration_seconds_int "$part")
  ((part_size <= MAX_BYTES)) || die "chunk too large: $part"
  ((part_duration <= MAX_DURATION)) || die "chunk too long: $part"
  run_quiet "$(basename "$part")" transcribe_one "$part" "$part_json" || die "chunk failed: $part"
  jq -r '.text' "$part_json" >"$part_txt"
  cat "$part_txt" >>"$OUT_TXT"
  printf '\n' >>"$OUT_TXT"
  ((first)) || echo ',' >>"$OUT_JSON"
  first=0
  cat "$part_json" >>"$OUT_JSON"
done
echo ']' >>"$OUT_JSON"
ok "$OUT_TXT · $OUT_JSON"

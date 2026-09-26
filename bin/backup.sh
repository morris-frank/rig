#!/usr/bin/env bash
# backup — tiered rclone sync (default cloud+immich; --media --local --all)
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

# --- paths
B2_CLOUD="/Users/mfr/b2/morris-cloud/"
B2_MEDIA="/Users/mfr/b2/morris-media/"
B2_MOTIONSTILLS="/Users/mfr/b2/motionstills/"
B2_MUSEUM="/Users/mfr/b2/morris-museum/"
PICTURES="${B2_CLOUD}pictures"
WD="/Volumes/Morris WD"
TIDOREVILLE="tidoreville:/mnt/tidoreville_hdd/Pictures"
YEAR="$(date +%Y)"

# --- parse
media=false use_local=false all=false verbose=false yes=false
usage() {
  say "Usage: backup [options]"
  say "  default: morris-cloud→B2, pictures→immich (each confirmed separately)"
  say "  --media  morris-media→B2 (+ WD with --local)"
  say "  --local  tidoreville (if up), morris-cloud→WD"
  say "  --all    --media --local + motionstills/museum if present"
  say "  -v       show rclone output · -y skip confirm"
  exit "${1:-0}"
}
while [[ $# -gt 0 ]]; do
  case $1 in
    --media) media=true ;;
    --local) use_local=true ;;
    --all) all=true ;;
    -v | --verbose) verbose=true ;;
    -y | --yes) yes=true ;;
    -h | --help) usage 0 ;;
    *) die "unknown option: $1 (backup -h)" ;;
  esac
  shift
done
$all && media=true && use_local=true

command -v rclone >/dev/null || die "rclone not in PATH"

# --- jobs (title|rclone args…)
jobs=()
add() { jobs+=("$1|$2"); }
pick() {
  # pick "title" — true if job should run (asks unless -y)
  $yes && return 0
  confirm "Run: $1?"
}

pick "morris-cloud → B2" && add "morris-cloud → B2" "copy|${B2_CLOUD}|B2:morris-cloud" || skip "morris-cloud → B2"
# Only the current year mirrors deletions; older years are archive — copied, never
# pruned, so they can be deleted locally to free space and stay in immich.
if pick "pictures → immich"; then
  add "pictures → immich (archive)" "copy|${PICTURES}|immich:libraries|--exclude|/${YEAR}/**"
  [[ -d "${PICTURES}/${YEAR}" ]] && add "pictures/${YEAR} → immich" "sync|${PICTURES}/${YEAR}|immich:libraries/${YEAR}"
else
  skip "pictures → immich"
fi
default_count=${#jobs[@]}

$media && add "morris-media → B2" "copy|${B2_MEDIA}|B2:morris-media"

if $use_local; then
  if ping -c 1 -t 1 tidoreville.local &>/dev/null; then
    add "pictures → tidoreville" "copy|${PICTURES}/|${TIDOREVILLE}"
  else
    skip "tidoreville (unreachable)"
  fi
  if [[ -d $WD && -w $WD ]]; then
    add "morris-cloud → WD" "sync|${B2_CLOUD}|${WD}/morris-cloud/"
    $media && add "morris-media → WD" "copy|${B2_MEDIA}|${WD}/morris-media/"
  else
    skip "Morris WD (not mounted)"
  fi
fi

if $all; then
  [[ -d $B2_MOTIONSTILLS ]] && add "motionstills → B2" "copy|${B2_MOTIONSTILLS}|B2:motionstills" ||
    skip "motionstills (no source)"
  [[ -d $B2_MUSEUM ]] && add "morris-museum → B2" "sync|${B2_MUSEUM}|B2:morris-museum" ||
    skip "morris-museum (no source)"
  if [[ -d $WD && -w $WD ]]; then
    [[ -d $B2_MOTIONSTILLS ]] && add "motionstills → WD" "copy|${B2_MOTIONSTILLS}|${WD}/motionstills/"
    [[ -d $B2_MUSEUM ]] && add "morris-museum → WD" "sync|${B2_MUSEUM}|${WD}/morris-museum/"
  fi
fi

[[ ${#jobs[@]} -gt 0 ]] || die "nothing to run"

# --- confirm extras (media/local/all jobs) as a group; defaults were picked above
if ((${#jobs[@]} > default_count)); then
  say "$(style_text strong "Plan") (${#jobs[@]}):"
  for j in "${jobs[@]}"; do say "  ${j%%|*}"; done
  confirm_yes "$yes"
fi

run_job() {
  local title=$1
  shift
  local -a cmd=(rclone "$@")
  $verbose && cmd+=(-P) || cmd+=(--quiet --stats 0)

  if $verbose; then
    say "$(style_text faint "→ ${title}")"
    "${cmd[@]}" || return 1
  else
    local log
    log=$(mktemp "${TMPDIR:-/tmp}/backup.XXXXXX")
    run_capture_quiet "$title" "$log" "${cmd[@]}" || {
      say "$(style_text danger "── rclone ──")"
      cat "$log" >&2
      rm -f "$log"
      return 1
    }
    rm -f "$log"
  fi
  ok "$title"
}

fail=0
for j in "${jobs[@]}"; do
  title=${j%%|*}
  IFS='|' read -r -a args <<<"${j#*|}"
  run_job "$title" "${args[@]}" || fail=$((fail + 1))
done

((fail == 0)) || die "$fail job(s) failed"
ok "done"

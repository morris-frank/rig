#!/usr/bin/env bash
# backup — tiered rclone sync (default cloud+immich+gdrive; --media --local --all)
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
GDRIVE="Gdrive mrtukkin:"
TIDOREVILLE="tidoreville:/mnt/tidoreville_hdd/Pictures"
YEAR="$(date +%Y)"
# Paths (relative to morris-cloud, one per line, # comments) deleted locally on
# purpose. While gone locally they are excluded from every morris-cloud job, so
# no sync ever prunes them remotely; if one reappears it is backed up as normal.
ARCHIVED="${B2_CLOUD}.backup-archived"

# --- parse
media=false use_local=false all=false verbose=false yes=false no_b2=false
TARGETS="cloud immich media gdrive tidoreville wd motionstills museum"
targets=()
usage() {
  say "Usage: backup [options] [target…]"
  say "  default: morris-cloud→B2, pictures→immich, gdrive (each confirmed separately)"
  say "  targets: ${TARGETS// /, } — run only these (wd+media also copies media→WD)"
  say "  --media  morris-media→B2 (+ WD with --local)"
  say "  --local  tidoreville (if up), morris-cloud→WD"
  say "  --all    --media --local + motionstills/museum if present"
  say "  gdrive: morris-cloud + morris-media → Google Drive (copy, never prunes)"
  say "  --no-b2  skip every B2 job (local copy is incomplete)"
  say "  -v       show rclone output · -y skip confirm"
  exit "${1:-0}"
}
while [[ $# -gt 0 ]]; do
  case $1 in
    --media) media=true ;;
    --local) use_local=true ;;
    --all) all=true ;;
    --no-b2) no_b2=true ;;
    -v | --verbose) verbose=true ;;
    -y | --yes) yes=true ;;
    -h | --help) usage 0 ;;
    -*) die "unknown option: $1 (backup -h)" ;;
    *)
      [[ " $TARGETS " == *" $1 "* ]] || die "unknown target: $1 (backup -h)"
      targets+=("$1")
      ;;
  esac
  shift
done
$all && media=true && use_local=true
# want TARGET — true if TARGET was named on the command line
want() { [[ " ${targets[*]-} " == *" $1 "* ]]; }

command -v rclone >/dev/null || die "rclone not in PATH"

# --- jobs (title|rclone args…)
jobs=()
add() {
  if $no_b2 && [[ $2 == *"|B2:"* ]]; then skip "$1 (--no-b2)"; return 0; fi
  jobs+=("$1|$2")
}
pick() {
  # pick "title" — true if job should run (asks unless -y)
  $yes && return 0
  confirm "Run: $1?"
}

# --- archived paths: gone locally → excluded; present → warned and backed up
archived=()
if [[ -e $ARCHIVED ]]; then
  [[ -r $ARCHIVED ]] || die "cannot read $ARCHIVED"
  while IFS= read -r line || [[ -n $line ]]; do
    line=${line%%#*}
    line=$(printf '%s' "$line" | sed 's/^[[:space:]]*//; s/[[:space:]]*$//; s#^/##; s#/$##')
    [[ -n $line ]] || continue
    if [[ -e ${B2_CLOUD}${line} ]]; then
      warn "archived but present locally, backing up: $line"
    else
      archived+=("$line")
    fi
  done <"$ARCHIVED"
fi
FILTERS=$(mktemp -d "${TMPDIR:-/tmp}/backup-filter.XXXXXX")
trap 'rm -rf "$FILTERS"' EXIT
# filter ROOT — "|--exclude-from|FILE" for archived paths under ROOT ("" = morris-cloud)
filter() {
  local root=$1 f rel
  ((${#archived[@]})) || return 0
  f="$FILTERS/$(printf '%s' "${root:-root}" | tr '/' '_')"
  : >"$f"
  for rel in "${archived[@]}"; do
    if [[ -n $root ]]; then
      [[ $rel == "$root"/* ]] || continue
      rel=${rel#"$root"/}
    fi
    printf '/%s\n/%s/**\n' "$rel" "$rel" >>"$f"
  done
  printf '|--exclude-from|%s' "$f"
}

add_cloud() { add "morris-cloud → B2" "copy|${B2_CLOUD}|B2:morris-cloud$(filter "")"; }
# Only the current year mirrors deletions; older years are archive — copied, never
# pruned, so they can be deleted locally to free space and stay in immich.
add_immich() {
  add "pictures → immich (archive)" "copy|${PICTURES}|immich:libraries|--exclude|/${YEAR}/**$(filter pictures)"
  [[ -d "${PICTURES}/${YEAR}" ]] && add "pictures/${YEAR} → immich" "sync|${PICTURES}/${YEAR}|immich:libraries/${YEAR}$(filter "pictures/${YEAR}")"
  return 0
}
# One-way: copy only, so nothing deleted locally is ever removed from Drive.
# Drive caps file creation per connection, so many small files need parallelism.
DRIVE_OPTS="|--transfers|16|--checkers|16|--fast-list|--drive-chunk-size|64M"
add_gdrive() {
  add "morris-cloud → Drive" "copy|${B2_CLOUD}|${GDRIVE}morris-cloud${DRIVE_OPTS}$(filter "")"
  add "morris-media → Drive" "copy|${B2_MEDIA}|${GDRIVE}morris-media${DRIVE_OPTS}"
}
if ((${#targets[@]})); then
  # named targets are confirmed together in the plan below
  want cloud && add_cloud
  want immich && add_immich
  want gdrive && add_gdrive
  want media && media=true
  if want tidoreville || want wd; then use_local=true; fi
  default_count=0
else
  if $no_b2; then skip "morris-cloud → B2 (--no-b2)"; else pick "morris-cloud → B2" && add_cloud || skip "morris-cloud → B2"; fi
  pick "pictures → immich" && add_immich || skip "pictures → immich"
  pick "morris-cloud + media → Drive" && add_gdrive || skip "Google Drive"
  default_count=${#jobs[@]}
fi

$media && add "morris-media → B2" "copy|${B2_MEDIA}|B2:morris-media"

if $use_local; then
  if ((${#targets[@]})) && ! want tidoreville; then
    :
  elif ping -c 1 -t 1 tidoreville.local &>/dev/null; then
    add "pictures → tidoreville" "copy|${PICTURES}/|${TIDOREVILLE}$(filter pictures)"
  else
    skip "tidoreville (unreachable)"
  fi
  if ((${#targets[@]})) && ! want wd; then
    :
  elif [[ -d $WD && -w $WD ]]; then
    add "morris-cloud → WD" "sync|${B2_CLOUD}|${WD}/morris-cloud/$(filter "")"
    $media && add "morris-media → WD" "copy|${B2_MEDIA}|${WD}/morris-media/"
  else
    skip "Morris WD (not mounted)"
  fi
fi


if $all || want motionstills; then
  [[ -d $B2_MOTIONSTILLS ]] && add "motionstills → B2" "copy|${B2_MOTIONSTILLS}|B2:motionstills" ||
    skip "motionstills (no source)"
  [[ -d $B2_MOTIONSTILLS && -d $WD && -w $WD ]] && add "motionstills → WD" "copy|${B2_MOTIONSTILLS}|${WD}/motionstills/"
fi
if $all || want museum; then
  [[ -d $B2_MUSEUM ]] && add "morris-museum → B2" "sync|${B2_MUSEUM}|B2:morris-museum" ||
    skip "morris-museum (no source)"
  [[ -d $B2_MUSEUM && -d $WD && -w $WD ]] && add "morris-museum → WD" "sync|${B2_MUSEUM}|${WD}/morris-museum/"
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

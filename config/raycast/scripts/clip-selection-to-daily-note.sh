#!/bin/zsh

# Required parameters:
# @raycast.schemaVersion 1
# @raycast.title Clip Selection to Daily Note
# @raycast.mode silent

# Optional parameters:
# @raycast.icon text
# @raycast.packageName Obsidian
# @raycast.description Copy the current text selection into today's Obsidian daily note.

set -euo pipefail

VAULT="$HOME/vault"
OBSIDIAN="/usr/local/bin/obsidian" # Raycast runs scripts with a bare PATH
DAILY_TEMPLATE="team/templates/daily-note.md"
NOW="$(date +%H:%M)"

# Today's note, as Obsidian's daily-notes settings name it; the literal path is
# only the fallback for when Obsidian (which the CLI talks to) is not running.
REL="$("$OBSIDIAN" daily:path 2>/dev/null | tr -d '\r' | tail -1 || true)"
[[ $REL == *.md ]] || REL="private/diary/$(date +%F).md"
NOTE="$VAULT/$REL"

osascript_text() {
  /usr/bin/osascript "$@" 2>/dev/null || true
}

frontmost_app() {
  osascript_text -e 'tell application "System Events" to get name of first application process whose frontmost is true'
}

browser_source() {
  local app="$1"

  case "$app" in
    Safari)
      osascript_text \
        -e 'tell application "Safari"' \
        -e 'if not (exists front window) then return ""' \
        -e 'set pageTitle to name of current tab of front window' \
        -e 'set pageUrl to URL of current tab of front window' \
        -e 'return pageTitle & linefeed & pageUrl' \
        -e 'end tell'
      ;;
    "Google Chrome"|"Google Chrome Canary"|Chromium|Brave|"Microsoft Edge"|Arc)
      osascript_text \
        -e "tell application \"$app\"" \
        -e 'if not (exists front window) then return ""' \
        -e 'set pageTitle to title of active tab of front window' \
        -e 'set pageUrl to URL of active tab of front window' \
        -e 'return pageTitle & linefeed & pageUrl' \
        -e 'end tell'
      ;;
  esac
}

markdown_escape_link_text() {
  sed 's/\\/\\\\/g; s/]/\\]/g; s/[/\\[/g'
}

metadata_line() {
  local app="$1"
  local source title url title_escaped

  source="$(browser_source "$app")"
  title="$(printf '%s\n' "$source" | sed -n '1p')"
  url="$(printf '%s\n' "$source" | sed -n '2p')"

  if [[ -n "$title" && -n "$url" ]]; then
    title_escaped="$(printf '%s' "$title" | markdown_escape_link_text)"
    printf '**%s** - [%s](%s)' "$NOW" "$title_escaped" "$url"
  elif [[ -n "$app" ]]; then
    printf '**%s** - %s' "$NOW" "$app"
  else
    printf '**%s**' "$NOW"
  fi
}

quote_markdown() {
  sed 's/^/> /'
}

# Wait (max 3 s) until every modifier key is physically up, or the ⌘C below goes
# out as another shortcut. Raycast's Hyper key is an event tap on Caps Lock: it
# sets no modifier flag but adds ⌃⌥⇧⌘ to every key event while held, so read the
# hardware (HID) state. Key codes: 54-62 are ⌘/⇧/⌥/⌃ left and right, 57 Caps Lock.
osascript -l JavaScript -e '
ObjC.import("CoreGraphics");
function run() {
  const keys = [54, 55, 56, 57, 58, 59, 60, 61, 62];
  for (let i = 0; i < 60; i++) {
    if (!keys.some((k) => $.CGEventSourceKeyState(1, k))) return "up";
    delay(0.05);
  }
  return "held";
}' | grep -qx up || exit 0

APP="$(frontmost_app)"
OLD_CLIP="$(pbpaste || true)"
SENTINEL="__raycast_clip_selection_to_daily_note_$$__"

printf '%s' "$SENTINEL" | pbcopy
osascript_text -e 'tell application "System Events" to keystroke "c" using command down' >/dev/null
sleep 0.25

TEXT="$(pbpaste || true)"
printf '%s' "$OLD_CLIP" | pbcopy

if [[ -z "${TEXT//[$'\t\r\n ']/}" || "$TEXT" == "$SENTINEL" ]]; then
  osascript_text -e 'display notification "No selected text was copied" with title "Daily Note Clipper"' >/dev/null
  exit 0
fi

# A missing note is created through Templater, so it gets the daily template and
# its carry-forward instead of starting bare. The clip itself is appended by the
# shell, not `obsidian append`: the CLI turns every "\n" in content into a
# newline and has no escape for a literal one, so it would alter clipped code.
if [[ ! -s $NOTE ]]; then
  "$OBSIDIAN" templater:create-from-template template="$DAILY_TEMPLATE" file="$REL" >/dev/null 2>&1 || true
  for _ in {1..50}; do [[ -s $NOTE ]] && break; sleep 0.1; done
fi
mkdir -p "$(dirname "$NOTE")"
touch "$NOTE"

{
  printf '\n%s\n\n' "$(metadata_line "$APP")"
  printf '%s\n' "$TEXT" | quote_markdown
} >> "$NOTE"

osascript_text -e 'display notification "Clipped selection to daily note" with title "Daily Note Clipper"' >/dev/null

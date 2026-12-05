#!/bin/bash

# Required parameters:
# @raycast.schemaVersion 1
# @raycast.title Type Clipboard
# @raycast.mode silent
# @raycast.packageName Claude Code
# @raycast.description Type the clipboard as keystrokes (Shift+Return between lines) so Claude Code shows the real text, not a collapsed paste.

# Wait (max 3 s) until every modifier key is physically up: typing while one is held
# fires shortcuts (⌘P print, splits). Read from the hardware (HID) state, because
# Raycast's Hyper key is an event tap on Caps Lock: holding it sets no modifier
# flag anywhere, yet the tap adds ⌃⌥⇧⌘ to every key event, the typed ones too.
# Key codes: 54-62 are ⌘/⇧/⌥/⌃ left and right, 57 is Caps Lock.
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

# Typed, not pasted: no bracketed-paste sequence, so Claude Code never collapses it.
osascript <<'EOF'
use scripting additions
set txt to the clipboard as text
set AppleScript's text item delimiters to {return & linefeed, linefeed, return}
set ls to text items of txt
set AppleScript's text item delimiters to ""
delay 0.3 -- let Raycast hand focus back to the terminal
tell application "System Events"
  set target to name of first process whose frontmost is true
  repeat with i from 1 to count of ls
    if name of first process whose frontmost is true is not target then exit repeat -- focus moved: stop typing
    keystroke (item i of ls)
    if i < (count of ls) then key code 36 using shift down -- newline, not submit
    delay 0.02
  end repeat
end tell
EOF

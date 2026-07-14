#!/bin/bash

# Required parameters:
# @raycast.schemaVersion 1
# @raycast.title Reminder in 120 Minutes
# @raycast.mode silent

# Optional parameters:
# @raycast.packageName Reminders
# @raycast.icon ⏰
# @raycast.argument1 { "type": "text", "placeholder": "What should I remind you about?" }

osascript - "$1" <<'APPLESCRIPT'
on run argv
	set reminderTitle to item 1 of argv
	set dueAt to (current date) + (120 * minutes)

	tell application "Reminders"
		make new reminder at end of reminders of default list ¬
			with properties {name:reminderTitle, due date:dueAt}
	end tell
end run
APPLESCRIPT
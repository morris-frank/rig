#!/bin/bash

# Required parameters:
# @raycast.schemaVersion 1
# @raycast.title Reminder tomorrow 10 AM
# @raycast.mode silent

# Optional parameters:
# @raycast.packageName Reminders
# @raycast.icon 🌅
# @raycast.argument1 { "type": "text", "placeholder": "What should I remind you about?" }

osascript - "$1" <<'APPLESCRIPT'
on run argv
	set reminderTitle to item 1 of argv
	set now to current date
	set dueAt to now

	set hours of dueAt to 10
	set minutes of dueAt to 0
	set seconds of dueAt to 0

	-- If today's 10 AM has passed, use tomorrow at 10 AM.
	if dueAt ≤ now then
		set dueAt to dueAt + (1 * days)
	end if

	tell application "Reminders"
		make new reminder at end of reminders of default list ¬
			with properties {name:reminderTitle, due date:dueAt}
	end tell
end run
APPLESCRIPT
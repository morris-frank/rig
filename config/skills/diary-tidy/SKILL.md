---
name: diary-tidy
description: Create, repair and tidy my daily diary note in the vault (private/diary/YYYY-MM-DD.md). Fixes a note the Templater carry-forward missed, backfills open tasks dropped over the last two weeks, regroups tasks without rewording them, condenses agent-written summaries (HubSpot, meetings, storage sweeps) to what still matters today, and moves done or outdated items to a footer. Use for "tidy today's diary", "clean up the daily note", "the diary is messy", "backfill my tasks", "fix today's note". Not for filing other notes (use obsidian-note) or writing the work rollup.
---

# Diary tidy

Target: `$VAULT/private/diary/<date>.md` (vault is `~/vault`; date defaults to today). Template: `private/templates/daily-note.md`.

The note is edited live in Obsidian. **Read it immediately before every write** and keep any change the user made since your last read. Back up the original to the session scratchpad first.

## 1. Create or repair

- **Missing note:** create it through Templater so the carry-forward runs, then edit:
  `obsidian templater:create-from-template template=private/templates/daily-note.md file=private/diary/<date>.md`
  If Obsidian isn't running, apply the template's carry-forward logic yourself (copy the newest earlier note with content below its frontmatter; drop `- [x]` items with their indented children and the sections the template's `dropped` list names).
- **Broken note:** no `carried_from`, leftover `<% … %>` template code, a duplicated frontmatter block, or only a few lines an agent (`/park`, rollup) wrote before Obsidian opened the day. Rebuild it as above and merge back whatever was already in it. Set `carried_from: "[[<source date>]]"`.

## 2. Backfill tasks

Look back 14 days of diary notes. A task is a candidate when it was open (`- [ ]`) in an earlier note, is not in today's note in any state, and was never ticked or struck through in a later one. Compare on normalised text (trim, ignore checkbox and trailing whitespace). Typical cause: a day whose carry-forward broke.

Restore candidates into the matching group and **list them in your reply** so the user can drop any they removed on purpose. Don't restore a task the user plainly deleted by hand (it disappears between two well-formed, carried notes with no break in between); mention it instead.

## 3. Tasks: regroup, never reword

- **Task text stays verbatim**: wording, links, tags, bold, `%%comments%%`, nesting of sub-tasks. You may move tasks, reorder them, and change the headings over them; nothing else. Notes the user appended to a task (`--- Is this still needed…`) are part of the task.
- Tasks go first, under `###` group headings, no extra `## Tasks` wrapper. Keep the user's existing groups and their order; only add a group when nothing fits. The user's own groups so far: Platform and infra · Haydn: staging (ee-soilytix) ownership · Looms (#cto) · Personal. Tasks scattered under carried headings (`Carried from …`, `Recovered`, `Open`, `Enablement`) are folded into these groups; those headings go.
- De-duplicate only exact repeats.

## 4. Done, outdated, noise

- **Footer `## Done or no longer relevant`**, last in the note: ticked items, items the user struck through, and items you can show are done or moot. Mark done `- [x]`, cancelled `- [-]` (Minimal theme), and add a short dated reason, e.g. `— cancelled in Linear on 2026-11-19`.
- **Strikethrough (`~~…~~`) is mine and means irrelevant, erroneous or wrong**, not done. A struck-through task, ticked or not, is settled: footer, never carried or backfilled again. Never add strikethrough yourself, and never to a task that was simply done; done is `- [x]` only.
- Check cheaply before declaring anything done: Linear (`get_issue`), GitHub (`gh issue/pr view`), a local path that should exist or not. If you can't verify, leave it open. Never tick on a guess.
- **Delete outright** (not even the footer): noise counts ("60 items, 24 dropped as noise"), sync status lines, newsletters, tool notifications, closed threads with no follow-up, duplicates.

## 5. Notes: condense to today's core

Agent-written sections (HubSpot conversations, meeting summaries, storage sweeps, run reports) go below the tasks, one `###` section per topic, merged across days (e.g. `### HubSpot, 2–3 Dec`).

- Keep what still matters as of today: open asks, owners, decisions, deadlines, numbers someone will need, restore windows, links to source notes.
- Cut process narration (how a sweep ran, what was checked) and anything resolved. Admin, internal items and a dates list stay when they are interesting to me (company, customers, money, people decisions, deadlines I act on); drop the routine ones (invoice receipts, office logistics, travel claims).
- Grouped by customer or topic, one bullet each, bold lead. Keep the wiki-links.
- **When unsure, keep it.** Too much beats too little: deleting later is easy, remembering something that was cut is not.
- Stay conservative: don't upgrade a hint into a claim, and keep "not crc-checked", "date not in the mail" style caveats.

## 6. Finish

Leave the change uncommitted unless asked; Obsidian Sync carries it. Reply in a few lines: what was repaired, which tasks were backfilled (verbatim), what moved to the footer and why, and anything you couldn't verify.

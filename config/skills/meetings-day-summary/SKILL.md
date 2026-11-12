---
name: meetings-day-summary
description: >-
  Write one synthesis note of all of a day's meetings captured by mario
  (~/.local/share/mario/meetings), as a section appended to
  that day's diary note (private/diary/YYYY-MM-DD.md). Use for "summarise today's meetings",
  "meetings day summary", "what happened in my meetings on <date>", or the
  scheduled evening run. Takes an optional date (default today). Not for a
  single meeting's recap (use meeting-notes).
---

# Meetings day summary

One note per day that synthesises every Soilytix meeting mario captured that
day: themes across meetings first, not one recap per meeting. The reference
output is `inbox/2026-11-09 Meetings day summary.md` in the vault; match its
shape and tone.

Apply the `meeting-notes` skill's working principles to every meeting you read:
its attribution guide (who is who), team vocabulary kept as spoken, no invented
owners or decisions, association never drifting into causation, AI/maturity
claims captured as stated and not amplified. Its eight-section per-meeting
layout is **not** the output here; this note is cross-meeting.

## Inputs

- `DATE` = the argument if given (`YYYY-MM-DD`), else `date +%F`.
- `VAULT` = `/Users/mfr/vault`.
- **Which meetings:** `~/.local/share/mario/meetings/index.jsonl`, one JSON row
  per line. It is append-only: keep the last row per `meetingHash`, then the
  rows whose `date == DATE`. Use `label`, `title`, `occurredAt`,
  `participants`, `sources`, `status`, `duplicateCandidates`, `summary`.
- **Content:** the rendered note `VAULT/meetings/<label>.md` (transcript plus
  mario's summary). Labels with `:` or other characters may be sanitised in the
  filename, so fall back to globbing `VAULT/meetings/DATE *`. If no note exists,
  `~/.local/share/mario/meetings/store/<hash>.meeting.json` holds the same
  meeting; say so under Flags if you had to use it.
- Read the transcripts, not only mario's one-line `summary`. Long transcripts:
  read in parts, skim small talk.

## Filter before summarising

- **Duplicates:** the same meeting recorded twice (same title and overlapping
  time, or listed in `duplicateCandidates`) counts once; state "N meetings in M
  files" when they differ.
- **Not Soilytix work:** private or personal recordings (relationships, family,
  housing, personal contracts, anything with no Soilytix participant or topic)
  are left out entirely. Do not name, title, link or describe them; at most one
  line under Flags: "K personal recordings were left out."
- `status` other than `ready` (transcript not held yet): list the meeting under
  Flags as not yet summarisable, no content.
- No Soilytix meetings for DATE: write nothing; reply with one line saying so.

## Output

Append to the daily note `VAULT/private/diary/DATE.md` as one section headed
`## Meetings day summary (auto)` at the end of the note. Re-read the note right
before writing (mario, cappy and Maurice write to it during the day). If the
heading already exists from an earlier run, replace only that section (up to
the next `##` heading or end of file). Never touch any other section,
including mario's sealed `## Work rollup (auto)` block. The daily template
drops this section when it carries the note forward, so it stays on its day.

If the daily note does not exist, do not create it (a hand-made note breaks the
template's carry-forward); write `VAULT/inbox/DATE Meetings day summary.md`
instead, with frontmatter `type: note`, `title`, `description`,
`tags: [meetings, daily-summary]`, `date: DATE`, and the body below with
`##` in place of `###`.

Section content, in this order (sub-headings are `###`):

1. **Opening paragraph** (2–3 sentences, no heading): how many meetings, in how
   many files, and the two or three themes that ran through the day.
2. `### Open items to act on` — the few things that block progress or need a
   person to move: unnamed owners, missing data, decisions not taken. Bold label,
   one line each. Put this first; it is why the note is read.
3. **Theme sections** (`### <specific theme>`), grouped by subject, not by
   meeting: e.g. a customer project, strategy and organisation, lab and
   engineering, marketing, external calls. Merge what several meetings said
   about one subject. Bullets with a bold lead-in; sub-bullets for decisions /
   gaps / asks / risks where a section has several. Name which meeting a point
   came from only when it matters (disagreement, two meetings, an external).
   Numbers and dates as spoken; note when a figure is a gut-feel estimate rather
   than a costing or measurement.
4. `### External` — calls with people outside Soilytix: who, topic, what was
   (not) decided, follow-up. Tag data-sharing or partner topics that touch an
   unresolved decision (e.g. the bioassets data boundary).
5. `### Flags` — tensions with Soilytix rules (overclaiming, causal language on
   microbiome data, uncosted pricing, sprawl, capacity concentrated on one
   person), transcript quality (garbled names, unidentified speakers),
   meetings skipped or not yet ready.
6. `### Sources` — one wikilink per meeting note used,
   `- [[meetings/<filename without .md>]]`, in time order.

## Rules

- One screen to two screens. Trim narrative, keep structure.
- Write in English even when a meeting was in German; keep German proper nouns
  and quoted terms.
- Decisions only where the room converged; floated ideas are "floated, not
  agreed". Unowned actions say so.
- Candid people-commentary, HR, personnel, legal and personal-financial detail
  stays out, even from work meetings. Customer-restricted specifics: name the
  workstream, not the numbers, unless the customer is the meeting's subject.
- No em dashes in prose; no "leverage, ensure, robust, seamless, crucial".
- Write nothing besides that one section. Do not edit meeting notes, other
  diary sections, or mario's data. Finish with one line: the note path and
  the meeting count.

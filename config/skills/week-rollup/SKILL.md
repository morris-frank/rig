---
name: week-rollup
description: Collapse one scope's dated work notes in the vault (deltas, "what landed", plans, review findings, feedback) into one dated weekly status note that carries forward from the previous rollup, and mark the notes it absorbed as superseded. Use for "/week-rollup <folder or topic>", "roll up this week's Workbench notes", "collapse the delta notes". Not for daily diary tidying (diary-tidy), Linear issue proposals (work-rollup) or filing a single note (obsidian-note).
---

# Week rollup

Process notes lose value within days. Once a week, fold one scope's notes into a single **dated** note that states where things stand. Writing stays frictionless: nobody maintains an undated hub; the newest rollup *is* the current status.

## Inputs

- **Scope** (required): a vault folder (`eng/platform`) or a topic (`Workbench`). There is no project registry yet; never invent one. If no scope is given, ask.
- **Window**: from the day after the previous rollup's `date` up to today. No previous rollup: the last 7 days.

Vault root is `$SOILYTIX_VAULT` (`~/vault`). Read `team/index.md` for the frontmatter contract and the lifecycle rule before writing.

## 1. Find the previous rollup

Search the vault for notes tagged `rollup` whose `title` names the scope. The newest one is the baseline; read it in full.

## 2. Collect the window's notes

- Folder scope: every `.md` in that folder and its subfolders dated (filename prefix) inside the window.
- Topic scope: dated notes in the window anywhere under `team/eng`, `team/lab`, `team/rnd`, `team/cust`, `team/ops` whose filename, `title` or `tags` match the topic; add neighbours in the same folders they link to through `related:`.
- Skip notes already `status: superseded`, other rollups, CSVs and PDFs that have a same-named `.md`.
- Also list `eng/decisions/` ADRs dated or changed in the window; link them, never restate them.

Read every candidate in full. Sort each into one of three:

- **Absorb**: its content is now history: deltas, "what landed", feedback-as-understood, executed plans, review findings a later note acted on.
- **Link, keep current**: still live or a reference: open asks, plans not yet executed, unsent drafts, specs and how-tos, decision lists awaiting a person. The rollup links these from *Open items* or *Next*; they are not superseded.
- **Out of scope**: with a one-clause reason. The user corrects scope from this list.

## 3. Write the rollup

File: `<folder>/<TODAY> <Scope> — week <ISO week> status.md`, in the folder where most absorbed notes live.

Frontmatter: `type: report`, `title`, `description` (one line), `resource: authored`, `tags` (`rollup` plus the absorbed notes' common tags), `author` (the person running it), `date: TODAY`, `status: current`, `related:` the previous rollup.

Body, short and decision-shaped — aim for under two screens:

1. **Bottom line** — two to four sentences: where it stands now versus the previous rollup.
2. **State** — what works and is in use, what is built but unverified, what is broken. Keep "verified live" apart from "reported done".
3. **Changed this window** — the few changes that matter, each with its source note linked.
4. **Decisions** — taken (link the ADR or note) and still open, with who decides.
5. **Open items** — carried forward from the previous rollup plus new ones; drop items the window's notes show closed, and say so in one line each.
6. **Next** — what is planned, only where a note says so.
7. **Absorbed** and **Kept current** — wiki-link lists of the notes folded in and the live ones linked.

Rules: no new facts, no checks of your own — every claim traces to an absorbed note or the previous rollup. When notes conflict, prefer the newer and more decision-shaped one and state the conflict. Do not upgrade "planned" to "done" or "reported" to "verified". No people-commentary.

## 4. Confirm, then write

`team/` is auto-synced (`cappy watch` commits and pushes on save), so a write is a publish. Show the draft path, the absorbed list and the out-of-scope list, and write only after the user confirms. In a scheduled run, write the draft to `private/` instead and leave team notes untouched.

## 5. Supersede the absorbed notes

Per the vault lifecycle rule, absorbed notes (never the kept-current ones) **stay in place**: set `status: superseded` and `superseded_by: "[[<rollup path without .md>]]"` in their frontmatter, changing nothing else. Do not move them to `archive/`. Rollups themselves are superseded only by the next rollup.

Run the link check after writing: `python3 "team/.bin/2026-07-28 check_obsidian_links.py" team` — dead links must not increase.

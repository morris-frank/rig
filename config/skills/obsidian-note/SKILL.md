---
name: obsidian-note
description: >-
  Create, normalize, rename, move, route, or file Obsidian notes in the
  canonical vault at ~/code/morris-frank/vault. Trigger only when the user
  explicitly requests a note-lifecycle change such as creating a note, fixing
  its frontmatter, filing or moving it, renaming it, or deciding where it
  belongs. Do not trigger merely because Markdown, an Obsidian note, or a vault
  path is mentioned. Do not use for read-only analysis, summarization,
  citation review, comparison, extraction, research, or answering questions
  about content unless the user also requests a note-lifecycle change.
---

# obsidian-note — create, format, and file vault notes

## Trigger gate

Use this skill only when the requested outcome changes the lifecycle or
organization of a vault note:

- create a note;
- normalize its metadata or structure;
- rename, move, route, or file it;
- determine where it should be filed.

The presence of Markdown, frontmatter, wiki-links, an Obsidian note, or a path
inside the vault is not sufficient.

Do not use this skill for read-only work such as:

- analyzing or summarizing a note;
- comparing a note with another source;
- checking claims, citations, or factual support;
- extracting information;
- reviewing prose or answering questions about its contents.

If no lifecycle operation was requested, stop applying this skill and handle
the request with the relevant analysis or file-format workflow.

One skill for the whole note lifecycle in the **single vault** at
`~/code/morris-frank/vault`. You decide *what a note is, how it's shaped, and
where it goes*; the vault's `index.md` files decide *what the structure is*.
Never invent structure — read it, follow it, grow it only on confirmation.

## The vault

The only vault root is `~/code/morris-frank/vault`. Do not route notes to legacy
Soilytix or personal vault paths; there is no longer a vault split.

The root `index.md` L1 table is the single source of truth for the vault,
including its domains, inbox, archive, and filing schemes.
`CLAUDE.md` / `AGENTS.md` / triage policies defer to it — never re-derive domains
from them.

## Pick the operation

The request maps to one of three operations; they chain naturally
(**create → format → file**) and you may run several in one pass.

- **File / route** — place existing note(s) into the right folder → *§ File*.
- **Format / normalize** — complete and clean frontmatter → *§ Format*.
- **Create** — author a new note with contract-complete frontmatter → *§ Create*.

## Shared foundations (all operations)

**Never touch an `index.md`.** Those are folder cards / the root taxonomy
(`type: taxonomy` / `folder-card` / `index`), not notes. Never file, normalize,
or overwrite them. Skip `templates/` — never file notes into it, never treat a
template as a note.

**Frontmatter contract (OKF).** Metadata is always a `---` YAML block at the top,
never inline body text. "Required" means *the key is present* — an honest
sentinel beats a fabricated value. Recommended key order: `type` → `title` →
`description` → `resource` → `tags` → `date` → other extras.

```yaml
---
type:        note             # REQUIRED. Inferred from content; fallback `note`.
title:       "Readable Title" # recommended. Synthesized if absent; NOT a body H1.
description: "..."             # optional — one-line orientation; omit if redundant.
resource:    unknown          # recommended — canonical URI or provenance label.
tags:
  - existing-meaningful-tag   # Preserve supported tags; do not add a vault tag.
date:        2025-03          # meaningful (written/published) date, NOT received.
related:                      # optional wiki-links, quoted form inside arrays.
  - "[[eng/meetings/2026-06-23 Meeting with Traian Popescu]]"
---
```

- **type** — infer: `meeting`, `report`, `research`, `proposal`, `reference`,
  `transcript`, `strategy`, `profile`, `note`, … If genuinely unclear, `note`.
- **title** — filename + frontmatter carry the title; the body starts at **H2**.
  A leading body H1 that just repeats the title is demoted to H2 (or removed) so
  three titles don't compete.
- **resource** — canonical URI when bound (ChatGPT/Notion URL, etc.), else a
  provenance label (`meeting`, a customer/partner name, `authored`, `unknown`).
  For Notion exports, lift `Created by` / `Created time` / `Last edited time` /
  `Tags` into frontmatter and strip the export preamble from the body.
- **date** — resolve in order: date stated in body/resource → date in filename →
  else leave empty. Never substitute today's or a received date. Partial
  precision (`2025`, `2025-03`, `2025-03-11`) is valid. Distinct from OKF
  `timestamp` (last-modified) — use `timestamp` only when actually known.
- **tags** — preserve existing meaningful tags; don't invent topical tags
  unsupported by content.
- Never invent metadata unsupported by filename or content.

**Filename convention.** `YYYY-MM-DD Title With Spaces.ext` — date-prefixed,
human title (spaces, not slugs), original extension. With only a partial date,
use what is known (`YYYY` / `YYYY-MM`) rather than padding a guess.

**Modes.** **Interactive** (a person is present) — ask one focused, *reusable*
question when genuinely ambiguous. **Unattended / batch / scheduled** — never
ask: fill what is non-contradictory, use sentinels for the rest, leave ambiguous
notes where they are (or in the inbox), and record them in the run summary. If
unsure which, assume interactive.

**Learning loop.** When the user confirms a durable rule ("files from this folder
are always `resource: X`", "this author's notes are `type: research`", "X always
files under Y"), save a memory so you stop re-asking. Structure grows the same
way: a confirmed new subdivision is written back into the relevant `index.md`
(see *§ File* step G).

## File / route

Place existing note(s) via the cascade. Input: explicit paths, or "the inbox"
(everything in the vault's inbox folder). Filing is by **purpose, not title**.

A. **Load the taxonomy** — read the vault-root `index.md` (L1 canonical). Read
   candidate folder cards lazily in step C.
B. **Understand the note** — read enough (frontmatter + body, or a safe preview
   for binaries) to know what it is *about*. If content can't be safely
   determined (sensitive, binary-opaque, unreadable) → ambiguous (step F).
C. **Cascade to a destination:**
   1. Pick the L1 domain by purpose according to the root `index.md`.
   2. If the domain folder has an `index.md`, read its `scheme` + children.
      Children = the card's `children:`/`categories:` lists **plus**, for open-set
      schemes like `category+effort`, every subfolder not named as a category
      (those are efforts — read each effort's own `index.md`). Match to exactly
      one child by purpose; recurse into a matched child that has its own card.
   3. No card, `scheme: none`, or no child clearly fits → destination is the
      **current folder root** (flat). This is a correct outcome, not a failure.
D. **Confidence gate** — a destination is "clear" only if exactly one
   domain/child fits. Two plausible homes, or none at the domain level →
   ambiguous (step F). Never create a child folder on your own; a note that fits
   a domain but no child is a *candidate for a new child* (step G), not a licence
   to invent a path.
E. **Place it** — move the file; apply the filename convention if off (preserve
   partial dates). Never overwrite: on a name collision compare content —
   deduplicate only if clearly identical, else pick a collision-safe name. If
   frontmatter is missing/incomplete, run *§ Format* (filing and normalizing pair
   naturally). Move organized asset bundles whole, not loose members.
F. **Ambiguity** — interactive: ask one focused question (which domain/child, or
   whether a new child is warranted), then place. Unattended: leave the file in
   the inbox defined by the root `index.md` and record it with the reason.
   Follow any sensitivity or reserved-folder rules declared by the vault's
   taxonomy or local instructions.
G. **Grow the taxonomy (on confirmation only):** append the new child to the
   relevant `index.md` `children:` list with a one-line `desc` and bump
   `updated:`; if the folder had no card, create one (set `scheme` to what the
   user confirmed, list the child(ren), write the "how files are filed here"
   note). *Exception — open-set efforts (`category+effort`):* a new **effort**
   is not added to the parent card — create the effort folder with its own
   self-describing `index.md`; only a new **category** edits the parent's
   `categories:`. Then move the file, and memorize any durable rule.

## Format / normalize

Bring a note's frontmatter up to the vault's OKF contract (above).

1. Read the note; parse existing frontmatter (or detect its absence/malformation).
2. Fill every key you can resolve **without contradiction**, silently.
   Non-contradictory inference is filled, not asked.
3. If a value is genuinely ambiguous *and* a clarification would be reusable, ask
   one focused question (interactive only). Otherwise use the sentinel (`note` /
   empty `date` / `resource: unknown`).
4. Demote a redundant leading H1 to H2; convert Notion export preambles into
   frontmatter and strip them from the body. Preserve real content otherwise.
5. Never invent metadata. In unattended/batch mode, list in the run summary any
   note whose `type`/`date`/`resource` fell back to a sentinel and may want review.
6. On a confirmed durable rule, memorize it (learning loop).

## Create

Author a new vault note, then **enforce the OKF-aligned frontmatter contract**
(*§ Format*) on it and give it a convention-correct filename before filing
(*§ File*). Every created `.md` (except reserved `index.md` / `log.md`) carries
contract-complete frontmatter — a present key with an honest sentinel where a
value is genuinely unknown, never a fabricated one.

Body starts at **H2** (the title lives in filename + frontmatter, not a body H1).
Cross-link related notes with Obsidian wikilinks carrying the folder path
(`[[people/Bruno Steinkraus]]`), quoted inside frontmatter arrays.

## Report

Summarize what changed: notes created / normalized / placed (with destinations);
keys filled vs left as sentinel; H1s demoted and Notion preambles converted;
files left in the inbox and why; any `index.md` created or updated; and open
questions or rules memorized.

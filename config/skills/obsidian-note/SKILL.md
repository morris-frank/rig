---
name: obsidian-note
description: >-
  Create, format, or file notes in either Obsidian vault (the Soilytix work
  vault or the personal notes vault), enforcing Open Knowledge Format
  (OKF)-aligned frontmatter throughout. Trigger on any note lifecycle request:
  FILE / route / sort / place / "where does this go" / "sort the inbox" /
  scheduled inbox filing; FORMAT / normalize / "fix the frontmatter" / "tidy the
  header" / "this note is missing metadata"; or CREATE a new note. Places by
  purpose via the cascading taxonomy, completes frontmatter against the vault's
  OKF contract without fabricating, grows the taxonomy only on confirmation, asks
  when interactive and parks in the inbox when unattended, and memorizes durable
  rules so it stops re-asking.
---

# obsidian-note — create, format, and file vault notes

One skill for the whole note lifecycle across **two vaults**. You decide *what a
note is, how it's shaped, and where it goes*; the vault's `index.md` files decide
*what the structure is*. Never invent structure — read it, follow it, grow it
only on confirmation.

## The two vaults

Detect which vault a note belongs to from its path, then use that vault's own
`index.md` files as canonical — do **not** carry one vault's domains or scheme
vocabulary into the other.

| Vault | Root | Character |
| --- | --- | --- |
| **Soilytix (work)** | `~/b2/morris-cloud/docs/work/Soilytix` | OKF v0.1 bundle. Domains `eng/ org/ com/ cust/ eco/ svc/ lib/ ops/ brand/ v3/`. Inbox `_inbox/`, archive `_archive/`. Sensitive/HR/legal material stays in `_inbox/`. |
| **Personal notes** | `~/b2/morris-cloud/docs/notes` | Private, never-shared. Streams (`diary/ transcripts/ mail/ log/`, filed by type + dated) vs projects (`reflection/ reports/ soilytix/ people/ reference/`, filed by topic/person). Inbox `inbox/`. Whole vault is private — sensitivity is not a filing axis. |

The root `index.md` L1 table is the single source of truth for that vault.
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
or overwrite them. `log.md` is likewise reserved in the Soilytix vault. Skip
`templates/` — never file notes into it, never treat a template as a note.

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
  - soilytix                  # Soilytix vault keeps `soilytix`; notes vault does not.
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
- **tags** — Soilytix vault keeps `soilytix`; preserve existing meaningful tags;
  don't invent topical tags unsupported by content.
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
   1. Pick the L1 domain by purpose. In the notes vault, decide streams-vs-projects
      first (append-only aggregate = stream, filed by type; bounded deliverable =
      project, filed by topic/person).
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
   the inbox and record it with the reason. In the Soilytix vault, always leave
   sensitive/private/legal/HR/contractual material in `_inbox/` regardless of
   mode. Never touch the Soilytix `bookmarks/` (web-clipper dump) during
   normal/scheduled filing — only when explicitly asked to sort bookmarks.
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

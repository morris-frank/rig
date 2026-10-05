---
name: obsidian-note
description: >-
  Create, normalize, rename, move, route, or file Obsidian notes in the
  vault ($SOILYTIX_VAULT: team/ and private/ checkouts). Trigger only when the user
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

## The vault owns the rules; this skill owns the moves

The vault is a root folder that is **not** a git repository. Resolve it once,
first match wins:

1. `$SOILYTIX_VAULT`, when set;
2. `$MARIO_VAULT_DIR`, when set;
3. the parent of `git rev-parse --show-toplevel`, when the working directory is
   inside its `team/` or `private/` checkout.

If none resolves, ask for the root; unattended, stop and report. Under it:

- **`team/`** — the `Soilytix/vault` checkout, shared with the team and kept in
  sync by the tooling, not by you. Anything here is shared.
- **`private/`** — the `morris-frank/vault` checkout. The private-only paths live
  here and nowhere else: `diary/`, `reflection/`, `me/`, `people/`, `mail/`,
  `_archive/`, `_inbox/`, `bookmarks/`, `_sources/`.
- **`meetings/`** and the other publisher folders — written by the publishers
  outside every repository. Not a filing target.

Every note lives in exactly one checkout; pick it before anything else. A note
whose home is unclear goes to `private/`. Moving a note into `team/` is its
owner's decision — never yours, and never a tool's — so do it only when the
owner asks for that move.

**Read `index.md` at the root of the destination checkout before deciding
anything.** It is the single source of truth for that checkout and it is
versioned with the content it governs. It owns:

- the **L1 domain table** and the **cascade** that places a file;
- the **frontmatter contract** (OKF v0.1 + Soilytix keys, and the required key order);
- the **type vocabulary** — a closed set, each type with a one-line test;
- the **filename convention**, its **exemptions**, and the **explicit list of
  standing documents** that legitimately carry no date.

This skill deliberately does **not** restate any of that. A rule copied into a
skill is a rule that goes stale silently — the two would drift and you would have
no way to tell which was current. If you find yourself reciting a type list or a
folder name from memory, stop and read `index.md`.

`AGENTS.md` at the checkout root (`CLAUDE.md` is a symlink to it — read one, not
both) owns the **unattended sweep**: scope, guardrails, leave-and-flag classes.
When the request is "sort the inbox" on a schedule, that section is the SOP and
this skill is how you execute it. Both files defer to `index.md`; never re-derive
domains or types from either.

## Pick the operation

The request maps to one of three operations; they chain naturally
(**create → format → file**) and you may run several in one pass.

- **File / route** — place existing note(s) into the right folder → *§ File*.
- **Format / normalize** — complete and clean frontmatter → *§ Format*.
- **Create** — author a new note with contract-complete frontmatter → *§ Create*.

## Shared foundations (all operations)

**Territory you never touch.**

- **`index.md`** — folder cards and the root taxonomy. Never file, normalize or
  overwrite one. You *append* to a card only in *§ File* step G, on confirmation.
- **`templates/`** — never file notes into it, never treat a template as a note.
- **`transcripts/`** — **generator-only.** Never write into it and never rename
  inside it. A badly named transcript is a *generator* bug: report it, do not fix
  it in place, or the generator re-emits the bad name on its next run.
- **`private/_inbox/transcripts/`** — the generator's queue, not a filing target.
- **`meetings/`** and the other publisher folders at the root — outside every
  repository and written only by their publishers. Never write, rename, or file
  into them.
- **`bookmarks/`** — out of scope unless the user explicitly asks for bookmarks.
  It keeps its clipper schema, including `author:` wikilinks that point at person
  notes which may not exist. Those are not broken links to repair.
- Reserved filenames, exempt from the contract and never renamed: `index.md`,
  `log.md`, `README.md`, `AGENTS.md`, `CLAUDE.md`, `RUN-STATUS.md`, `INGEST*.md`.

**Folder-prefix invariant.** `_name/` is a content queue under `private/` — always gitignored,
always *visible* in Obsidian (`_inbox/`, `_archive/`, `_sources/`). `.name/` is
tooling or machine config — *invisible* to Obsidian, which ignores every
dot-folder. Never convert one prefix into the other: `_inbox/` must stay visible
in the app, and a dot-folder cannot be.

**Never delete.** The only removable files are `~$*` Office lock files and
`.DS_Store`. Two versions of the same artifact are **both kept**: mark the older
one `status: superseded` and `superseded_by: "[[path/to/newer]]"`. Deduplicate
only when two files are byte-identical, and say which copy you dropped.

**Never overwrite.** On a name collision, compare content; if not identical,
leave the source where it is and report the collision.

**Never commit or push.** Leave changes in the working tree for review.

**Modes.** *Interactive* (a person is present) — ask one focused, **reusable**
question when genuinely ambiguous. *Unattended / batch / scheduled* — never ask:
fill what is non-contradictory, use sentinels for the rest, leave ambiguous notes
where they are, and record them in the run summary. If unsure which, assume
interactive.

**Sensitivity.** `team/` is the shared set: if a path is in it, it is already
shared. Legal and contractual documents, personal financial, health or study
material, HR and personnel matters, and unreviewed candid people-commentary stay
in the untracked `private/_inbox/` — never routed into a tracked folder. `me/` is
personal scope but *is* tracked in `private/`, so non-sensitive personal
material only.

**Learning loop.** When the user confirms a durable rule ("files from this folder
are always `resource: X`", "this author's notes are `type: research`", "X always
files under Y"), save a memory so you stop re-asking. Structure grows the same
way: a confirmed new subdivision is written back into the relevant `index.md`
(*§ File* step G).

## File / route

Place existing note(s) via the cascade. Input: explicit paths, or "the inbox"
(everything directly in `private/_inbox/`). Filing is by **purpose, not title**.

A. **Load the taxonomy** — pick the checkout, then read its root `index.md`. Read candidate folder
   cards lazily in step C.
B. **Understand the note** — read enough (frontmatter + body, or a safe preview
   for binaries) to know what it is *about*. If content cannot be safely
   determined (sensitive, binary-opaque, unreadable) → ambiguous (step F).
C. **Cascade to a destination** — follow the cascade exactly as `index.md`
   defines it. Two things people get wrong: for open-set schemes like
   `category+effort`, the children are the card's lists **plus every subfolder
   that is not a named category** (those are efforts — read each effort's own
   card); and landing at a folder **root** because no child fits is a *correct*
   outcome, not a failure.
D. **Confidence gate** — a destination is "clear" only if exactly one
   domain/child fits. Two plausible homes, or none at the domain level →
   ambiguous (step F). Never create a folder on your own. A note that fits a
   domain but no child is a *candidate* for a new child (step G), not a licence to
   invent a path.
E. **Place it** — move the file; apply the filename convention if it is off,
   preserving partial dates, and check the note against the exemption and
   standing-document lists in `index.md` before adding a date prefix. If
   frontmatter is missing or incomplete, run *§ Format* — filing and normalizing
   pair naturally. Move organized asset bundles whole, not loose members: a
   document bundle carries its own vendored copies of shared assets on purpose,
   and de-duplicating them breaks the reproducibility of a delivered artifact.
F. **Ambiguity** — interactive: ask one focused question (which domain/child, or
   whether a new child is warranted), then place. Unattended: leave the file in
   `private/_inbox/` and record it with the reason.
G. **Grow the taxonomy (on confirmation only)** — append the new child to the
   relevant `index.md` `children:` list with a one-line `desc` and bump
   `updated:`; if the folder had no card, create one (set `scheme` to what the
   user confirmed, list the children, write the "how files are filed here" note).
   *Exception — open-set efforts (`category+effort`):* a new **effort** is not
   added to the parent card — create the effort folder with its own
   self-describing `index.md`; only a new **category** edits the parent's
   `categories:`. Then move the file, and memorize any durable rule.

## Format / normalize

Bring a note's frontmatter up to the contract in `index.md`.

1. Read the note; parse existing frontmatter, or detect its absence or
   malformation. **The block must start at byte 0.** A YAML block sitting after a
   heading is not frontmatter — Obsidian renders it as two horizontal rules and
   the note has *no* metadata at all. Move it to the top and demote the displaced
   heading. Conversely, `---` used as a horizontal rule after a preamble is *not*
   misplaced frontmatter: only treat a block as frontmatter if it contains real
   `key:` lines.
2. Fill every key you can resolve **without contradiction**, silently.
   Non-contradictory inference is filled, not asked.
3. If a value is genuinely ambiguous *and* the clarification would be reusable,
   ask one focused question (interactive only). Otherwise use the sentinel the
   contract names. A present key with an honest sentinel beats a fabricated value.
4. Demote a leading H1 that merely repeats the title. A leading H1 that says
   something *different* is real content — leave it. Convert exporter preambles
   (Notion `Created by` / `Created time` / `Last edited time` / `Tags`) into
   frontmatter and strip them from the body.
5. **Footer chrome, carefully.** Strip exporter chrome and a genuine trailing AI
   handoff sign-off. Do **not** strip AI-voice text inside a transcript — lines
   like "Let me know if you need further detail" are usually *transcribed speech*
   from an AI-assisted session, and removing them deletes record. Never strip
   anything inside `transcripts/`.
6. Never invent metadata. In unattended mode, list any note whose
   `type` / `date` / `resource` fell back to a sentinel and may want review.
7. On a confirmed durable rule, memorize it (learning loop).

## Create

Author a new vault note, then enforce the contract (*§ Format*) on it and give it
a convention-correct filename before filing (*§ File*). Body starts at **H2** —
the title lives in the filename and frontmatter, not a body H1. Cross-link with
wikilinks carrying the folder path (`[[people/Bruno Steinkraus]]`), quoted inside
frontmatter arrays.

## Verify before you report

Two checks, both cheap, both non-negotiable on any batch touching more than a
handful of files. Skipping them is how a bulk edit ships broken.

1. **Parse what you wrote.** Load every frontmatter block you touched with a real
   YAML parser (`yaml.safe_load`) and confirm it is a mapping. Do not trust a
   diff that looks reasonable — a flattened list (`tags: - soilytix` instead of a
   block) reads fine to a human and is invalid YAML, which means Obsidian shows
   no metadata at all.
2. **Link check before and after**, from the root of each checkout you touched:
   `python3 ".bin/2026-07-28 check_obsidian_links.py" .`
   The net dead-link count must not increase. That is the pass condition for a
   batch; if a batch raises it, revert that batch. When you rename a file, rewrite
   the links pointing at it — **both** `[[wikilinks]]` and `[markdown](links)`.

## Report

Summarize what changed: notes created / normalized / placed, with destinations;
keys filled versus left as a sentinel; H1s demoted and exporter preambles
converted; files left in `private/_inbox/` and why; any `index.md` created or updated;
before/after dead-link counts; and open questions or rules memorized.
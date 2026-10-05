---
name: file-this
description: >-
  Write the preceding output, rephrased as a terse reminder, into the vault
  inbox at $SOILYTIX_VAULT/private/_inbox. Trigger aggressively on any
  intent to park something for later — "file this", "file that", "inbox
  this", "note this", "track this", "vault this", "save this for later",
  "remind me to look at this", "don't forget this", "park this", "capture
  this", "add to the inbox", "for later". The note is a pointer back in for
  an operator who already has the context, not a summary for a stranger.
  Do not use for filing into a tracked vault folder, renaming, or
  normalizing existing notes — that is obsidian-note.
---

# file-this — park the last output in the vault inbox

Trigger on the intent, not the phrasing. "File this" is enough; so is a
bare "file it". Do not ask what to file — it is whatever was just produced
or just discussed. Do not ask whether to file — you were told to.

Write **one** file:

```
$SOILYTIX_VAULT/private/_inbox/YYYY-MM-DD Title.md
```

The vault root is `$SOILYTIX_VAULT`, else `$MARIO_VAULT_DIR`; if neither is
set, ask for it rather than guess. Then print the path. Nothing else.

## Write for the operator

The reader is the person who was just in this conversation. They will read
it days later with the context faded but recoverable.

- **No background.** No restating the problem, no explaining terms, no
  "as discussed", no framing sentence.
- **Lead with the action.** What to do or look at, imperative, first line.
- **Keep the hooks.** Paths with line numbers, URLs, commands, names,
  numbers, the one constraint that decides it. These are what make the
  note usable; drop them and it is worthless.
- **Do not paste the output.** If the material is long and already lives
  somewhere (a file, a PR, a note), link it and write the reminder. The
  note is a way back in, not a copy.
- **Cut the reasoning.** Keep a conclusion or an open question, not the
  argument that produced it.
- Uncertainty stays marked. "Probably X" filed as "X" is a fabrication.

Target under 15 lines of body. If it wants to be longer, it is a note for
someone else — say so and write the short version anyway.

## Shape

Body starts at H2 (the filename and frontmatter carry the title; no H1).
Under ~5 bullets, drop the headings and just write the bullets.

```markdown
---
type: note
title: "Readable Title"
description: "One line — the action, not the topic."
resource: authored
date: 2026-09-04
tags: []
---

- Check the retime chain guard — off-hours burst rolls into a future
  timestamp and the commit silently stays local.
- `home/.local/bin/git-go-commit.sh:210`, reproduced with 6 commits at 02:xx.
- Open: does `git-go-retime` already cover this, or only after the fact?
```

Frontmatter follows the vault contract in `private/index.md` — read it if
anything beyond the keys above is in question. Key order:
`type` → `title` → `description` → `resource` → `tags` → `date`.

- `type` — `note` unless a stronger type in the vocabulary plainly fits.
- `resource` — provenance. `authored` for something produced in the
  session; the canonical URI or repo when the thing to look at is
  external. Never fabricate one.
- `date` — today. The note is dated when it is written.

## Filename

`YYYY-MM-DD Title.md`, today's date, human title, no `< > : " / \ | ? *`,
no `>>`, no trailing space or dot. Title names the thing to act on, not
the fact that it was filed.

## Rules

- **Inbox only.** Never route into a tracked folder, never rename or touch
  an existing note. Filing out of `_inbox/` is `obsidian-note`'s job.
- **Never overwrite.** If the name is taken, compare: same subject, append
  the new bullets to it; different subject, extend the title until unique.
- **Never commit the vault.** Leave the file in the working tree.
- **Never `team/`.** Moving a note into the shared checkout is its owner's
  decision, not this skill's.
- `_inbox/` is untracked, so sensitive material is fine here — and must
  stay here.

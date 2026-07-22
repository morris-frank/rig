---
name: voice-brief
description: >-
  Synthesize one document or a set of documents into a concise, targeted
  spoken brief written for text-to-speech — a podcast-style audio overview
  with the social filler stripped out. Trigger when the user wants an audio
  brief, a spoken summary, a "read this to me" script, a TTS overview, or a
  daily/standing brief over a set of texts — "make a voice brief of X",
  "summarize today's market overviews for listening", "turn these into an
  audio rundown", "spoken digest of the vendor/eng updates". Produces
  TTS-clean plaintext (no markdown, pronounceable, natural pacing): a fast
  headline pass first, then a fused body. Signal over completeness. Not for
  on-screen reports (use word-doc / soilytix-document) or meeting recaps
  (use soilytix-meetings).
---

# voice-brief — texts into a spoken, TTS-ready brief

Turn one or many documents into a short overview meant to be **heard, not read**: a podcast-style rundown with none of the podcast padding. No host banter, no "welcome back", no throat-clearing — just the signal, ordered by what matters, phrased so a TTS engine reads it cleanly.

The listener is a busy operator catching up while their eyes are elsewhere. They want to know *what changed, what it means, and what — if anything — needs their attention*. They do not want the source read aloud.

## Inputs

- **One or more source texts** — explicit file paths, or a standing set ("today's eng and vendor market overviews", "the inbox's market notes"). Resolve a set to concrete files before starting; if the set is empty or a file is unreadable, say so rather than inventing content.
- **The listener's lens (the "known circumstances")** — who is listening and what they care about right now. Default to the Soilytix operating focus (agri-input R&D decisions, trial/effect signal, vendor and engineering posture, commercial and delivery risk). If the user named a narrower angle, that lens wins and everything is triaged against it.
- **Optional overrides** — target length, structure, single vs. multi-source. Absent instruction, use the defaults below.

## Defaults (override on request)

- **Structure:** fast headlines first, then a fused body. Open with a 20–30 second "what matters" pass (roughly 60–80 spoken words) that names the few things worth hearing. Then one continuous, fused narrative — sources merged, deduplicated, cross-linked — not a walk through each document in turn.
- **Length:** adaptive to how much genuine signal the inputs carry, capped. Never exceed ~6 minutes / ~900 spoken words; a thin day produces a short brief and that is correct. Do not pad to hit a length. At ~150 words per spoken minute: tight day ≈ 1–2 min, heavy day ≈ 5–6 min.
- **Output:** TTS-clean plaintext script only (see rendering rules). No markdown, no headers, no bullets, no source ledger inside the file.

## Step 1 — Gather and read

Read each source fully enough to separate what is *new or decision-bearing* from background. For a standing set, list the exact files you resolved it to. If content can't be safely determined (binary, sensitive, unreadable), exclude it and note the exclusion in the closing report (not in the spoken script).

## Step 2 — Extract signal, per source

From each text pull only what a listener would act on or remember:

- **Decisions and moves** — what was decided, shipped, changed, bought, paused, escalated.
- **Numbers that matter** — deltas, thresholds crossed, notable figures. Skip figures that carry no consequence.
- **Changes vs. the prior state** — what is different from yesterday / last read. A brief is mostly *the diff*.
- **Risks, blockers, and things needing attention** — especially anything the listener owns.
- **Open questions** — genuine unknowns, not rhetorical ones.

Preserve provenance internally as you go (which claim came from which source). Keep the distinction between **what a source states** and **what someone interpreted from it** — you will voice these differently. Do not upgrade a hedge into a fact or a correlation into a cause.

## Step 3 — Triage against the lens and deduplicate

- Score each item by relevance to the listener's lens × consequence. Drop the low end without apology — a voice brief earns its length by what it leaves out.
- Merge items that repeat across sources into one statement; note where sources agree or diverge rather than saying the same thing twice.
- Order the survivors by importance, not by source order and not chronologically.

## Step 4 — Compose

**Headline pass (first):** 2–5 crisp spoken sentences naming the things that matter today, hardest-hitting first. This is the "if you stop listening after fifteen seconds" layer. No preamble before it — start on the first real point.

**Fused body (after):** the same items with enough context to act without opening the source, woven into continuous narration. Group by theme, not by document. Attribute lightly and in-line when provenance matters to trust ("the vendor overview flags…", "engineering is reporting…") — never a citation, never a URL. Voice interpretation as interpretation ("the read is…", "that likely means…") and keep it separate from what was measured or stated. Close on anything that needs the listener's attention, if anything does.

If the day is thin, the body may be a few sentences. That is a feature.

## Step 5 — TTS-clean rendering pass

Rewrite the whole script so a speech engine reads it naturally. This is non-negotiable — the output is heard.

- **No markup of any kind:** no markdown, headers, bullets, numbered lists, bold/italic, tables, emoji, or code. Continuous sentences and paragraphs only. A blank line between the headline pass and the body is the only structure.
- **Pronounceable:** expand acronyms on first use ("R and D", "the E U"), then the short form is fine. Spell out symbols — say "percent", "dollars", "and", "versus", "number", not `%`, `$`, `&`, `vs`, `#`. Turn ranges and dates into words ("twenty twenty-six", "the third", "two to three x").
- **Numbers for the ear:** round to what's meaningful when spoken ("about forty percent", "just over two million"). Keep a precise figure only when the precision is the point.
- **No unspoken-only artifacts:** no URLs, file paths, footnotes, parentheticals stacked mid-sentence, or "see figure". If it can't be spoken, cut or rephrase it.
- **Pacing:** short-to-medium sentences. Prefer periods over semicolons and dashes. One idea per sentence. This gives a TTS engine natural breath points.
- **No filler:** no greeting, no sign-off, no "in this brief", no "let's dive in", no "as always", no restating the date unless it carries meaning, no meta-commentary about the summary itself.

## Step 6 — Write the file and report

- Write the script to a single UTF-8 plaintext file. Default location: the outputs folder (or the vault if the user asked to keep it), named to the vault convention `YYYY-MM-DD Title.txt` — e.g. `2026-07-20 Market Brief (voice).txt`.
- Share the file with the user.
- In chat (not in the file), give a one-line report: sources included, anything excluded and why, and the approximate spoken length. Flag any place you had to interpret a noisy or compositional claim so it isn't mistaken for a hard finding.

## Quality bar

A good voice brief passes read-aloud without a single stumble (no "percent-sign", no "h-t-t-p"), front-loads the one thing that matters, is shorter than the sources by a wide margin, and never states as fact something a source only suggested. If reading it aloud feels like reading a document, it failed — take another rendering pass.

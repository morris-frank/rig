---
name: read
description: >-
  Turn whatever is in focus right now into a spoken audio brief and play it —
  a thin wrapper that runs the `voice-brief` skill over the source, speaks the
  script with the `text-to-speech` CLI, and opens the audio in the default
  player. Trigger on "read that back to me", "read this to me", "brief me",
  "say that out loud", "make that a voice brief", "audio version of this",
  "/read" — with or without a named source. Default source is the last substantive assistant
  response in the conversation; a named file, a recently opened document, or
  an explicit path wins over that. Use `voice-brief` directly when the user
  only wants the script file and no audio. Never trigger on "read this file"
  or "read the docs" in the ordinary sense of loading a file into context —
  this skill is about producing sound.
group: narrative-rewriting
---

# read — the thing in focus, spoken aloud

A wrapper, not a method. The writing rules live in `voice-brief`; this skill only decides *what* to brief, then carries the result through TTS to a playing audio file. Do not restate or reinvent `voice-brief`'s composition rules here — load it and follow it.

Three steps that must all happen: script → audio → open. A run that produces a script but no sound has failed.

## Step 1 — Resolve the source

Pick one source, highest match first:

1. **An explicit path or named document in the request** — brief that.
2. **A document the conversation is visibly working on** — one just opened, written, pasted, or discussed at length.
3. **Your own last substantive response** — the default in a plain chat. Skip acknowledgements, tool reports, and one-liners; walk back to the last response that actually carried content. If the last few responses form one continuous answer, take them together.

If two candidates are genuinely close, pick the more recent one and name the choice in the closing report. Do not ask. If nothing briefable exists (empty conversation, unreadable file), say so plainly and stop — never invent material to speak.

Arguments after the skill name are read as: a path → the source; a `text-to-speech` flag (`-p`, `--voice`, `--speaker`, `--format`, …) → forwarded verbatim in Step 3; anything else → the listener's lens, passed to `voice-brief`.

## Step 2 — Run voice-brief

Load `voice-brief` and follow it end to end. Resolve it in this order, first hit wins:

1. The `voice-brief` skill, if it is available in this environment.
2. `~/code/soilytix/claude-plugin/general/skills/voice-brief/SKILL.md` — plus `references/speakers.md` alongside it when the two-speaker call is made.
3. Any installed copy under `~/.claude/plugins/`.

If none resolve, stop and say the skill is missing. Do not write a brief from memory of what `voice-brief` does.

Two deviations from its defaults, and only these:

- **Output location** is the cache path in Step 3, not the outputs folder or the vault.
- **Do not share the script file with the user** as the deliverable — the audio is the deliverable.

Everything else is unchanged: triage against the lens, the speaker call, the length cap, the TTS-clean rendering pass. A single chat response is usually thin material — expect a short brief, often 60–200 words and one voice. Thin input produces a short brief; that is correct, do not pad it up.

## Step 3 — Write the script, then speak it

```bash
mkdir -p ~/.cache/briefs
```

Write the plaintext script to `~/.cache/briefs/YYYY-MM-DD HH_mm <slug> (voice).txt`, where `<slug>` is two to four plain words naming the subject. Then:

```bash
text-to-speech "<script path>" --print-output
```

Add any TTS flags the user passed. Otherwise take the CLI's defaults — do not pick a provider, voice, or format on your own. Two-speaker scripts need no flag; the `Name:` labels are detected.

If the call fails, report the actual error (missing key, API refusal, bad voice name) and the script path, and stop. Do not silently fall back to another provider or a different voice — a brief in the wrong voice is worse than none.

## Step 4 — Open it

```bash
open "<audio path>"
```

The default media player takes it from there.

## Step 5 — Report

One or two lines in chat: what was briefed and why that source, one voice or two, approximate spoken length, and the audio path. Do not paste the script — it was written to be heard, and reading it in chat defeats the point. Carry forward anything `voice-brief` flagged about interpretation or excluded sources.

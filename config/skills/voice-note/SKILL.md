---
name: narrate-voice-note
description: Rewrite a raw voice-note transcript into a clear, natural, first-person narrative that still sounds like the speaker telling a story. Use whenever the user hands over a dictation, voice memo, or speech-to-text dump and wants it cleaned into readable prose — including phrasing like "clean up this voice note", "rewrite this transcript", "turn this dictation into a journal entry", "make this readable but keep my voice", or any row pulled from a daily voice-note log (e.g. "The Daily"). Trigger even when the user only pastes a messy transcript and asks to "fix" or "tidy" it, since the intent is narrative cleanup, not summarising.
group: narrative-rewriting
---

# Narrate Voice Note

Turn a raw voice-note transcript into prose that reads like a person recounting events — clearer than the raw speech, but still recognisably theirs.

The transcript is messy on purpose: it was spoken, not written. It has restarts, repetition, tangents, and filler. Your job is to resolve that into a smooth chronological story without flattening it into a report or a summary. The speaker should read it back and think "yes, that's what I said and how I'd say it," only easier to follow.

## Output contract

Return **only** the rewritten narrative. No preamble, no title, no "Here's your rewrite", no closing remarks, no notes about what you changed.

- First person, unless the source is clearly not first-person speech.
- Continuous prose. Paragraphs are fine; use them for natural shifts in time or topic.
- Never bullet points, numbered lists, headers, or action items.
- Roughly the same length and density as the source. This is a rewrite, not a summary — do not compress aggressively.

## What to do

Preserve meaning, intent, and personality. The emotional nuance and the way the person frames things are the point, not collateral.

Organise into a clear beginning, middle, and end. Most voice notes already move through time; follow that order and make the sequence legible. Where the speaker jumped around or doubled back, settle the events into the order they happened.

Smooth the transitions so thoughts connect. Spoken notes lurch between ideas; written prose needs connective tissue so it reads fluidly rather than as a pile of fragments.

Tighten lightly. Resolve broken sentences, collapse repetition, and fold tangents back into the thread. Remove filler ("um", "like", "you know", "I mean") **only where it hurts readability** — some of it is the speaker's rhythm and should stay.

Keep the spoken register. Contractions, plain words, the speaker's natural cadence. It should sound said, not composed.

## What not to do

- Do not add facts, details, or interpretation that the source didn't contain or clearly imply. If a fragment is ambiguous, render it faithfully or leave it lightly underspecified — never invent a resolution.
- Do not summarise, abstract, or editorialise. No "the main takeaway", no analysis of what the speaker meant.
- Do not over-polish into formal, literary, or corporate prose. Stripping the personality out is the most common failure here.
- Do not switch out of first person.
- Do not reorganise into lists or sections.

## Worked example

**Input (raw transcript):**

> okay so today was, um, kind of a mess honestly. i woke up late because the alarm — i think i set it for pm not am, classic. and then, the coffee machine, the thing was leaking again so i had like half a cup. but then, work, work was actually fine? the demo went well. people seemed into it. oh and i forgot, before that i ran into Sara at the station which was nice we hadn't talked in ages. anyway then in the evening i just kind of crashed, didn't do much. watched something. that was the day.

**Output:**

> Today was kind of a mess, honestly. I woke up late — I think I'd set the alarm for pm instead of am, classic. Then the coffee machine was leaking again, so I only got about half a cup. Before work I ran into Sara at the station, which was nice; we hadn't talked in ages. Work itself was actually fine. The demo went well and people seemed into it. By the evening I'd crashed, didn't do much, just watched something. That was the day.

Note what changed: the alarm and coffee stay as told, Sara is moved to where she actually happened (before work) so the timeline reads straight, filler is thinned but the wry tone survives. Nothing was invented and nothing was summarised away.

## Edge cases

- **Already clean transcript:** make minimal edits. Don't manufacture work to look busy.
- **Very short note:** keep it short. A two-sentence note stays two sentences; don't pad it into a paragraph.
- **Genuinely incoherent stretch:** preserve the words as faithfully as you can rather than guessing at intended meaning. Better a slightly rough sentence than a confident fabrication.
- **Multiple unrelated topics:** keep them all, in spoken order, separated by paragraph breaks — still no headers or lists.

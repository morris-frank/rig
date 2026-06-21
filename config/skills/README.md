# Skills Overview

This directory now follows the `skill-name/SKILL.md` layout throughout, with folder names matching the `name` field in frontmatter 1:1.

Dropped exact duplicates during normalization:

- `2026-04-11 _ Mental Modal.prompt.md` was absorbed by `mental-modal/`.
- `2026-06-10 _ narrate-voice-note.md` was identical to `narrate-voice-note/`.

Name-collision handling applied:

- `author-psychological-profiling-full/` keeps the long-form methodology variant distinct from `author-psychological-profiling/`.
- `code-reviewer-senior/` keeps the second `code-reviewer` variant distinct from `code-reviewer/`.

## Inventory

| Skill | Group | Notes |
| --- | --- | --- |
| `.system/imagegen` | `creative-visuals` | Bundled system skill |
| `.system/openai-docs` | `openai-platform` | Bundled system skill |
| `.system/plugin-creator` | `plugin-authoring` | Bundled system skill |
| `.system/skill-creator` | `skill-authoring` | Bundled system skill |
| `.system/skill-installer` | `skill-authoring` | Bundled system skill |
| `author-psychological-profiling` | `discourse-analysis` | Short-form protocol |
| `author-psychological-profiling-full` | `discourse-analysis` | Full methodology variant |
| `blog-entry` | `content-generation` | Soilytix blog pipeline |
| `code-review` | `code-review` | Consolidated local canonical review skill |
| `code-review-and-quality` | `code-review` | Addyosmani variant |
| `code-reviewer` | `code-review` | ECC expert reviewer variant |
| `code-reviewer-senior` | `code-review` | Senior reviewer variant |
| `code-simplification` | `code-simplification` | Addyosmani simplification variant |
| `code-simplifier` | `code-simplification` | ECC simplifier variant |
| `compress-context` | `context-management` | Session handoff compressor |
| `context-lake-categorization` | `information-organization` | Soilytix file taxonomy |
| `conversation-analyzer` | `agent-ops` | Hook/rule mining from transcripts |
| `deep-dive` | `discovery` | Trace plus deep interview pipeline |
| `deep-interview` | `discovery` | Ambiguity-clearing interview |
| `design-taste-frontend` | `frontend-design` | Frontend taste/audit skill |
| `doubt-driven-development` | `engineering-guardrails` | Adversarial verification posture |
| `idea-refine` | `discovery` | Diverge/converge ideation |
| `interview-me` | `discovery` | Intent-discovery interview |
| `karpathy-guidelines` | `engineering-guardrails` | Coding heuristics and constraints |
| `lgm-extraction-template` | `literature-extraction` | Genomics paper extraction schema |
| `mental-modal` | `discourse-analysis` | Concise transcript cognition profile |
| `narrate-voice-note` | `narrative-rewriting` | Voice-note cleanup |
| `research-report-refine` | `report-editing` | Report compression/editorial cleanup |
| `research-router-skill` | `research-routing` | Life-science request router |
| `scientific-problem-selection` | `research-strategy` | Scientific strategy framework |
| `simplify-code` | `code-simplification` | Delete/consolidate audit |
| `soilytix-meetings` | `meeting-summaries` | Soilytix meeting recap format |
| `summarize-webpage` | `web-research` | Fetched-page summarizer |

## Radical Compression Proposals

- Keep `code-review` as the only review skill. Delete `code-review-and-quality`, `code-reviewer`, and `code-reviewer-senior`, then pull any unique checklist items into `references/` under `code-review/`.
- Collapse `code-simplification`, `code-simplifier`, `simplify-code`, and `karpathy-guidelines` into one `code-simplification` family with explicit modes such as `refactor`, `delete-audit`, and `coding-rules`.
- Collapse `deep-dive`, `deep-interview`, `idea-refine`, and `interview-me` into one `problem-framing` skill with depth flags instead of four adjacent entry points.
- Keep only one top-level `author-psychological-profiling` skill. Move the long methodology from `author-psychological-profiling-full` into `references/full-protocol.md` and keep the short skill as the trigger surface.
- Fold `mental-modal` into the discourse-analysis family as a transcript-focused mode of `author-psychological-profiling` rather than a separate skill.
- Merge `compress-context` and `summarize-webpage` into a generalized `context-compression` skill with input profiles like `conversation`, `webpage`, and `document`.
- Keep `soilytix-meetings`, `context-lake-categorization`, `lgm-extraction-template`, `research-report-refine`, `narrate-voice-note`, and `blog-entry` separate for now; each has a distinct domain and a narrower trigger surface.
- Keep `.system/*` out of local compression work. They are platform/runtime skills, not part of the local custom-skill taxonomy.

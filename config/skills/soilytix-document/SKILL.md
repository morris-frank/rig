---
name: soilytix-document
description: >
  Build a Soilytix-branded document (report, memo, whitepaper, proposal) as
  a Typst (.typ) file, compiled to PDF with the bundled
  soilytix-document.typ template (white surface, Obsidian ink, Mint
  accent, Inter, A4 portrait). Use this skill whenever the user asks for a
  written report, trial write-up, proposal, memo, or printed document in
  Soilytix's visual language — phrases like "write up this trial as a
  report", "make a proposal doc", "Typst report", "soilytix-themed memo".
  Not for slides/decks (use soilytix-slides), not for Word .docx (use
  word-doc or the design system's Soilytix Report.dotx), not for generic
  unbranded Typst documents.
---

# Soilytix Typst document

Produces a `.typ` report by importing `assets/soilytix-document.typ`, a
dependency-free Typst template (no packages) for print/PDF documents:
title block, four heading levels, callouts, notes, warnings, code blocks,
a blueprint spec-grid, and a bordered data table. A4 portrait, 1in
margins, white page, Obsidian ink, Mint accent, Inter body / IBM Plex
Mono code.

This mirrors the canonical **Soilytix Report.dotx** Word template and the
design system's "blueprint grid" table language — same type scale, same
palette rule (reports sit on pure white, never Bone or Obsidian).

## How to use

1. Pick a working directory for the document (ask the user if unclear;
   default to the scratchpad if this is a throwaway/preview render).
2. Copy the template and fonts alongside the new document — the template
   has no external dependencies but does need Inter on the font path:
   ```bash
   cp "<skill-dir>/assets/soilytix-document.typ" "<workdir>/"
   cp -r "<skill-dir>/assets/fonts" "<workdir>/fonts"
   cp "<skill-dir>/assets/logo-dark.png" "<workdir>/"   # only if using logo: true
   ```
3. Read `references/example.typ` for a full worked report (title block →
   sections → lead → callout → warning → note → code → spec-grid →
   data-table) and use it as the starting structure:
   ```typst
   #import "soilytix-document.typ": *
   #show: soilytix-document.with(
     eyebrow: "Soilytix · Report",
     title: [Document title],
     subtitle: "One plain-language sentence describing what this covers.",
     meta: (("Project", "..."), ("Prepared by", "..."), ("Date", "...")),
     footer-context: "Report v1.0.0",
   )
   = Section heading
   Body text...
   ```
4. Compile and verify:
   ```bash
   typst compile --font-path fonts doc.typ doc.pdf
   ```
   Check for `unknown font family` warnings on Inter (means the font path
   is wrong — IBM Plex Mono itself is not bundled and will always warn
   unless installed system-wide or on Google Fonts at build time; that one
   warning is expected and falls back to a system mono font).
5. Read the rendered PDF back (or render a page to PNG) to sanity-check
   layout before handing it off, especially spec-grids and tables with
   uneven cell content.

## Content model

Use native Typst markup for structure — `=`, `==`, `===`, `====` for
headings (levels 1–4), `-`/`+` for lists, `` ` ` ``/``` ``` ``` for code —
the template's show rules restyle these automatically. Reach for the
named functions for anything the design system treats as a distinct
block:

| Function | Use for |
|---|---|
| `lead(body)` | The opening sentence under a heading — larger than body |
| `dimmed(body)` | Captions, footnote-style asides |
| `meta-line(label, value)` | Mono key/value line (sample IDs, run params) |
| `callout(body)` | The one sentence a reader should remember — a finding or interpretation |
| `note(body)` | Neutral bordered aside — methodology note, provenance caveat |
| `warning(body)` | A risk or caveat that must not be missed (small-n, compositional data, confound) |
| `data-table(header:, rows:)` | Ordinary tabular data — hairline grid, uppercase muted header |
| `spec-grid(columns:, cells:)` | Schematic "compartment" layout for technical specs / per-question answers |

## Content discipline

This template carries client-facing and investor-facing material, so the
same evidence discipline applies as everywhere else in Soilytix
communication:

- Keep measurement, derived evidence, interpretation, and recommendation
  visually distinct. A `callout` states a finding; a `warning` states its
  limits (small sample, compositional microbiome data, single-season
  benchmark) — use both together rather than letting the callout imply
  more certainty than the evidence supports.
- Don't let a headline number in a `callout` or `data-table` imply
  causality a compositional microbiome reading can't carry — "+19%
  diversity vs. control" is a benchmark comparison, not proof of a
  treatment effect, unless the report's own evidence supports that
  framing.
- Prefer decision-relevant framing (what this means for placement,
  benchmarking, or a recommendation) in the closing section over an
  exhaustive tour of what was measured.
- No em-dashes in copy (see the design system README); restructure with a
  comma, colon, or two sentences instead. No eyebrow stacked above a
  heading beyond the template's own eyebrow/title block — section
  headings lead with the heading itself, the accent rule-line is its only
  flourish.

## What this skill does not do

- Does not add new content-block functions on the fly. If a report needs
  a shape the template doesn't have, compose it from `block`/`grid`
  inline first; only propose editing `assets/soilytix-document.typ`
  itself if the shape will clearly recur elsewhere, and say so explicitly
  rather than silently forking the template per-document.
- Does not manage brand-token drift. If the palette or type scale
  changes, that's a design-system-level update to
  `assets/soilytix-document.typ` and its `.dotx`/HTML counterparts — don't
  patch colors locally in one document.
- Does not put a document on Bone or Obsidian. Reports, documents, and
  email are white-surface artifacts in this design system; Bone is for
  slides/app, Obsidian is a dark accent surface only. Don't invert this
  template to dark.
- Does not run Typst if it isn't installed — check `which typst` first
  and tell the user to `brew install typst` if missing, rather than
  guessing at output.

## When in doubt

Read `assets/soilytix-document.typ` directly — it's under 200 lines,
fully commented, and is the single source of truth for what each
function accepts. `references/example.typ` shows every function used at
least once in a plausible trial-report structure.

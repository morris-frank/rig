---
name: ui-handoff-spec
description: >-
  Turn an existing UI (web app, dashboard, menubar, TUI, portal) into a
  self-contained data and capability spec that a designer or design agent can
  use to propose an alternative interface without being anchored on the
  current one. Researches the codebase for the backing data, relations and
  every existing surface, then writes an implementation-independent brief:
  viewer questions, regions by priority, data contract with sample data,
  closed vocabularies, absence states, invariants, open decisions. Use for
  "describe this UI for a designer", "spec to hand off for a redesign",
  "do for X what we did for the worker/corpus", "design spec for external
  fan-out". Not for reviewing or restyling the current UI directly.
---

# UI hand-off spec

The reference outputs are in the vault, under `team/eng/mario/`:

- `2026-10-31 Worker dashboard — design spec for external fan-out.md`
- `2026-11-01 Corpus web UI — design spec for external fan-out.md`

Match their section order and tone. Read one of them before you write.

## The point

A designer who reads the spec must learn **what the viewer needs to know and
do, and what data exists**. They must not learn how today's screen looks. The
current UI is evidence of the data and capabilities, not a template to copy.

## Step 1: Research pass

Do this before you write anything. Use a subagent or workflow when the
codebase is large.

1. **Data**: the backing models, schemas, read endpoints and their relations.
   Record field names, types, closed enums and what each read can fail with.
2. **Surfaces**: every existing surface, not only the one being redesigned.
   That includes the web UI, menubar, TUI, CLI and bots. Each one shows a
   capability or a piece of data the new design may need.
3. **Capabilities**: every read and write a viewer can perform, who is allowed
   to perform it, what it refuses with, and what it does *not* do.
4. **Rules**: the domain invariants the code enforces. For example: a value is
   never priced, a record is write-once, or unknown is not zero.
5. **Undecided**: places where surfaces disagree with each other, or where
   behaviour is not settled. These become open decisions, not constraints.

Cite file paths in your working notes. Keep them out of the spec itself.

## Step 2: Abstract

- Use the product's domain words and drop internal names: no repo, tool,
  module or class names, and no mascot names. The spec has to work for
  someone with no access to the code.
- Frame the ask as the **questions a viewer answers in a few seconds**, ranked.
- List regions **by priority and purpose**, not by position. You may give
  today's arrangement as one short "reference composition (you may depart
  from it)", and nothing beyond that.
- Do not describe today's widgets, colours or components. Encodings are
  stated as requirements, such as "glyph + word, never colour alone", not as
  the current visuals.
- Do not invent fields. If the data cannot support something, it goes in
  open decisions.

## Step 3: Write the spec

Write it as a vault note (`type: spec`, `status: draft`), and follow the
`obsidian-note` conventions. Use these sections:

0. **The ask**: what to design, the viewer's ranked questions, the
   deliverables (artboards and sizes, always including a mandatory
   *degraded state* and a *rationale*), **what to vary** (hierarchy,
   composition, density, time, detail) and **what not to vary**.
1. **Product context**: the domain nouns in plain words, and who views.
2. **Viewer and access**: roles, what each one may read, and how not-granted
   regions behave.
3. **Layout**: regions in priority order, an optional reference composition,
   and phone stacking.
4. **Regions in detail**: for each region, its content, its encodings, its
   interactions and its own states.
5. **Overlays and confirmations**: what each write confirms, including what
   will *not* happen.
6. **Visual encoding system**: closed vocabularies (exact words), provenance
   marks (measured / derived / inferred), meters, and the five absence
   states (zero, unknown, off, failed, not granted), all visibly distinct.
7. **Copy rules**: tone, labels that teach, refusal and failure sentences,
   and the degraded-state sample.
8. **Data contract and sample data**: JSON with realistic, invented
   values. Use no real people, customers or emails.
9. **Invariants**: a numbered MUST / MUST NOT list.
10. **Design tokens**: the target design system's key values. Use the
    default design system unless the user names another.
11. **Open decisions**: a table with the default the brief assumes.
12. **Out of scope**.
13. **Acceptance checklist**.

## Step 4: Hand off (only if asked)

Send the spec, plus the design system's `tokens.json`, to a design agent or
designer to get one or more proposals. With several proposals, ask each one
to take a different stance from §0 "what to vary". File the proposals next to
the spec as `… — design proposal.md`.

## Checks before you finish

- Could a designer draw a screen that is very different from today's and
  still satisfy every MUST? If not, something in the spec is a hidden layout.
- Does every field in §4 appear in §8, and the reverse?
- Is every enum in §6 closed and exact?
- Is there no internal name, path or vendor in the spec?

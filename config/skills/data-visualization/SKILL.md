---
name: data-visualization
description: Choose, build and audit conventional data charts (bar, line, scatter, distribution, gauge, stat tile) for Soilytix and editorial work, on the web, in a Typst report or slide, as a scientific figure, or as a standalone image. Use for chart form, visual encoding, colour by role, plotting libraries, honest uncertainty and provenance, "is this chart misleading", and reproducible SVG/PDF/PNG export. Not for animated explorables (use soilytix-illustration) or personal, non-Soilytix visuals (use maurice-design).
---

# Data visualization

One visual language, many targets. The same soil figure ends up on a hub page, in a
Typst report, on a slide and in a paper, and has to read as the same company each
time. The **invariants** below hold everywhere; the **target** decides the build.

## Workflow

1. **Frame.** Write the reader's question and the title as one sentence stating the
   finding. Name the rung each value sits on (measurement, derived, interpretation,
   recommendation) and the target. If the target is unclear, ask: it changes the
   build, not the look.
2. **Choose the form** from [`chart-forms.md`](references/chart-forms.md), the closed
   Soilytix set. A form outside it is a decision for a person: say so.
3. **Assign colour and type by role** from [`palette.md`](references/palette.md).
   Look at the `Graphs` board for your theme first:
   [`board/light.png`](references/board/light.png),
   [`board/dark.png`](references/board/dark.png). Read their identity, not their
   dashboard card grid.
4. **Build** following exactly one target file (table below), in the stack the
   analysis already lives in: pure Typst document → Typst; Jupyter → Altair;
   Python → matplotlib or Altair; R → ggplot2 via Quarto; web → `targets/web.md`.
5. **Render it and look at it** at delivery size, then run
   [`checklist.md`](references/checklist.md) and the target's *Definition of done*.
   When you hand over, say which palette you used and flag every gap you hit.

## Where to look

| Need | Read |
|---|---|
| Web figure, interactive or read-only (hub, app, artifact page, dashboard card) | [`targets/web.md`](references/targets/web.md) |
| Typst report, memo or slide deck (PDF) | [`targets/print.md`](references/targets/print.md) |
| gLM handbook or another published scientific diagram | [`targets/scientific-figure.md`](references/targets/scientific-figure.md) |
| An image for Slack, email or someone else's doc | [`targets/image.md`](references/targets/image.md) |
| A defensible design decision (which form, which encoding, is it misleading), or a dataviz question with no figure to build | [`canon/index.md`](references/canon/index.md), which routes to one of five cited canons |
| A concrete pick: library, colourmap, font, export flags, house style | [`tooling.md`](references/tooling.md) |

Precedence: the invariants, then the target file, then `tooling.md`'s generic
picks. The canon supplies the reasoning and the citation, never the brand.

## Invariants

A figure that breaks one is off-brand however good it looks.

1. **One claim.** The title states the finding, not the chart type ("Plot 06
   gained 0.12 SOC over the field average", not "SOC over time"); the subtitle
   states measure, units and scope. If the title cannot be one sentence, split
   or cut the figure.
2. **Colour is a role.** Lime is the subject, Gold the comparison, the neutral
   ramp context, ink the structure and the fitted line; status hues mean status
   only, and Info blue is never data. Full table and data registers in
   `palette.md`. Colour is never the only encoding.
3. **No token, no value.** Every colour, size, radius and duration is a design
   token by name. A missing treatment is flagged and added to the gaps in
   `palette.md`, never filled with a local hex.
4. **The truth ladder is visible.** Measurement → derived evidence →
   interpretation → recommendation never share a treatment: measurements solid,
   derived and modelled values banded, dashed or labelled, recommendations as
   text. Uncertainty is shown, not hidden.
5. **Provenance travels with it.** Measure and units, *n*, source or protocol,
   and the assumptions that would change the reading, visibly. A benchmark names
   its reference set, its matching criteria and its *n*.
6. **The domain constrains the claim.** Microbiome data is compositional and
   noisy: label abundances *relative*, use a log-ratio (CLR/ILR, named in the
   caption) before correlating or ordinating, draw association rather than
   cause. Depth, season and protocol are confounders, stated in the subtitle.
   Thin evidence looks thin; at small *n*, show every sample.
7. **Numbers are mono, words are Inter.** IBM Plex Mono with tabular numerals
   for every value a reader might compare or copy.
8. **Deterministic.** Seeded randomness, no timestamps, no network at render
   time; the same input gives the same bytes.
9. **The figure is the object.** Transparent and unboxed in prose; a card only
   where the container means something (a dashboard tile). No ornamental frames,
   shadows or repeated legends.
10. **Reachable without hover, motion or colour vision.** The static,
    reduced-motion, keyboard and greyscale readings all carry the claim; numbers
    are also available as a table or text.
11. **No UI slop** (`~/AGENTS.md`, "UI slop"): no eyebrow kickers above
    titles, purple or violet gradients, one-sided accent bars, emoji or
    performative copy. Categorical palettes are data, not a gradient smell.

## Illustration assets

The Soilytix assets live in the team vault at `$SOILYTIX_VAULT/team/assets/`:
`soilytix/` (ours, free to use), `biorender/` (check case by case),
`strangespecimens/` (decorative, internal) and `stock-photos/`; licences and
filing rules in `assets/index.md`. Use them in place by path; never copy them
into another repo or export folder, since the licences travel with the files
(the hub's `mise run harvest:assets` is the one exception). If the vault is
missing, say so in one line and carry on.


# Soilytix plotting contract

Library questions are in scope: Observable Plot, D3, Vega-Lite, matplotlib or Altair, and reproducible SVG, PDF or Typst export.

One visual language, many targets. This skill exists because the same soil figure
ends up on a hub page, in a Typst report, on a slide, and in a paper, and it has
to read as the same company each time — while the *mechanics* differ completely
between an SVG explorable and a Typst-embedded vector.

So: **the invariants below are not negotiable and apply to every target.** The
target framing — build system, sizing, export, interaction — comes from exactly
one reference file, chosen in step 2.

## Procedure

1. **Read the invariants** in this file (they are short; read all of them).
2. **Identify the target and read its one framing file.** Do not read the others.

   | The figure will live… | Read |
   |---|---|
   | in a web page, and the reader changes something | [`target-web.md`](target-web.md) → *Interactive* |
   | in a web page, read-only (hub, app UI, artifact page, dashboard card) | [`target-web.md`](target-web.md) → *Static* |
   | in a Typst report, memo or slide deck (PDF) | [`target-print.md`](target-print.md) |
   | in the gLM handbook / a published scientific diagram | [`target-scientific-figure.md`](target-scientific-figure.md) |
   | as a standalone image handed to someone (Slack, email, a doc) | [`target-image.md`](target-image.md) |
   | you genuinely cannot tell | ask the user; the answer changes the build, not the look |

3. **Pick the chart form** from [`chart-vocabulary.md`](chart-vocabulary.md).
   It is the closed set of forms the design system has actually settled, with the
   treatment for each. If your data needs a form that is not in it, say so — that
   is a design decision for a person, not an invention for you.
4. **Assign colour by role** from [`palette.md`](palette.md).
   Never pick a colour because it looks good. Every hue in a Soilytix figure is
   answering "what job does this mark do".
5. **Build it**, then run [`checklist.md`](checklist.md)
   before you call it done. Look at the result rendered — a figure you have not
   seen is not finished.

If the request needs a *defensible* design decision (which chart form for this
relationship, is this chart misleading, which library, which colourmap), or is a
dataviz question with no figure to build, read
[`canon/README.md`](canon/README.md) first and follow its
routing; then apply this skill's Soilytix layer on top. The canon owns the
authority and the house tooling picks; the rest of this skill owns the brand and
the domain.

## The illustration assets

The Soilytix illustration assets live in the team vault, at
`$SOILYTIX_VAULT/team/assets/`: `soilytix/` (our own, free for any use, colours on
design tokens), `biorender/` (check case by case), `strangespecimens/` (decorative
only, internal) and `stock-photos/`. `assets/index.md` there holds the licences and
the filing rules; `soilytix/colourways.json` and `.bin/restyle-assets.py` give the
grey, green and dark variants. If the vault is not there, say so in one line and
carry on without it.

Use the assets in place, by path into the vault. Never copy them into another
repository, a document folder, or an export directory: the BioRender and
strangespecimens licences travel with the files, and a copy leaves them behind.
The one exception is the hub, whose `mise run harvest:assets` projects them for
its asset page.

## Invariants

These hold in every medium. A figure that breaks one is off-brand even if it is
beautiful.

### 1. One claim

A figure makes one claim. The title states the finding, not the chart type
("Plot 06 gained 0.12 SOC over the field average", not "SOC over time"). The
subtitle states the measure, units, and scope. If you cannot write the title as a
sentence, you are drawing a dashboard, not a figure — split it or cut it.

### 2. Colour is a role, never a decoration

The full table is in [`palette.md`](palette.md); the spine of
it is:

- **Lime `#8EDE3D`** — the subject. The plot, the treatment, the active path, the
  selected state. One subject per figure.
- **Gold `#B48240`** — the comparison. Field average, benchmark, control, prior
  season. It exists only to be read *against* Lime.
- **Neutral grey ramp** — context, grid, axes, unselected series, everything the
  reader is not being asked to look at.
- **Obsidian `#29332E`** (light) / **`#ECECEA`** (dark, the `ink` role) — structure, labels, and the
  trend or model line drawn *over* the data.
- **Functional red / amber / green** — status, severity and threshold only. Never
  a series colour, never "a third category".
- **Register A** — extra peer series, in order gold, azure, rose, teal, ember,
  each with fill / ink / soft tiers. Never green, never status.
- **Register B** — sequential ramps for continuous quantities:
  `scale-green-*` for our measure, `scale-gold-*` for a comparison. Never for
  categories, never mixed with register A in one figure.
- **Info blue is not a data colour.** `Functional/Blue #44A6BD` is the Info
  status only. Register A's azure is the one blue a figure may carry.

Colour is never the only encoding. Pair it with position, length, shape, stroke
weight, opacity, or a direct label — always.

### 3. No token, no value

Every colour, size, radius and duration comes from the design system by token
name. If the treatment you want has no token, that is the answer: say so and flag
the gap. Writing a local hex to get past it is the one failure mode this whole
skill exists to prevent. The known gaps are listed in
[`palette.md`](palette.md) — add to that list rather than
inventing.

### 4. The truth ladder is visible

Soilytix sells decisions and explanations. A figure must never let a reader
mistake one rung for another:

**measurement → derived evidence → interpretation → recommendation**

A measured value, a modelled estimate, and a recommendation cannot share one
treatment. Measurements are solid marks. Derived and modelled values carry an
uncertainty band, a dashed or lighter stroke, or an explicit label. Recommendations
are text, not a data mark. If a figure shows all four, it says which is which in
the legend or the caption. Uncertainty is shown, not hidden — concealing it is the
most common way a soil chart lies.

### 5. Provenance travels with the figure

Every figure carries, visibly: the measure and its units, *n* (samples, plots,
sites), the source or protocol, and the assumptions that would change the reading.
A percentile or benchmark also names its reference set and what it was matched on.
No provenance block, no figure.

### 6. The domain constrains the claim

Microbiome data is compositional and noisy. Relative abundances move because
something else moved. Do not draw an arrow, a cause, or an "effect of" unless the
design supports it; draw association and say association. Seasonal, depth, and
protocol differences are confounders, not signal. Where the evidence is thin, the
figure should look thin — wide bands, fewer marks, an honest empty state.

### 7. Numbers are mono, prose is Inter

**Inter** for every word. **IBM Plex Mono** with tabular numerals for every
number that a reader might compare or copy: axis values, data labels, sample IDs,
confidence scores, percentiles. This one rule does more for the house look than
any colour choice.

### 8. Deterministic and durable

Seeded randomness, no timestamps in rendered output, no live network call at
render time. The same input produces the same bytes. A figure that cannot be
regenerated identically is not a figure, it is a screenshot.

### 9. The figure is the object

Transparent and unboxed inside an article or document — the surrounding prose is
the frame. A card, panel, or border is allowed only when the container itself
carries meaning (a dashboard tile, a status card). No ornamental frames, no
repeated legends, no toolbars filling space, no shadows on an editorial figure.

### 10. Reachable without hover, motion, or colour vision

Essential meaning is available in the static, reduced-motion, keyboard-only,
monochrome reading. Hover and animation reveal detail; they never carry the claim.
Where the figure carries data, the data is also available as a table or text.

## The visual reference

[`graphs-board-light.png`](graphs-board-light.png) and
[`graphs-board-dark.png`](graphs-board-dark.png) are the
Figma `Graphs` board, light and dark, exported 2026-09-02. **Look at the one that
matches your theme before building.** It is the ground truth for stroke weights,
label sizes, tooltip treatment, legend placement, and how much white space a
Soilytix chart is given.

Read their *identity* — colour roles, contrast, spacing, labels, status treatment.
Do not copy their card grid into an article figure or a report: those are dashboard
cards, and dashboard chrome is the most common way a good figure goes off-brand.

## Unresolved, and how to behave

**There is one palette.** As of 2026-09-18 the Figma central product design
system file is the golden truth, the Mint/Bone system is retired, and the Typst
templates carry the Figma values. Use the same token set everywhere: white or
`#F5F6F6` ground, Obsidian ink, Lime as the one accent, Gold as the comparison,
the neutral ramp for context.

What this leaves genuinely open, and how to behave:

- **The data registers are not in Figma yet.** They come from `DESIGN.md`.
  Lime plus five register-A peers covers six series; beyond six, facet or raise
  it, do not invent a hue. There is no diverging scale. The comparison gold
  `#B48240` and `cat-gold` `#CA8407` are different hexes, and which one yields
  when a figure needs both is undecided — flag it.
- **Lime never carries text on a light surface** (1.66:1). Use `#384C10` for
  readable green text, `#779E29` for large text and marks.
- **Say what you did** in a sentence when you hand the work over, and flag any
  colour you had to introduce because the system had none.

Also genuinely undecided, recorded rather than resolved: whether dark mode ever
becomes customer-facing (today: light only on customer surfaces, dark allowed on
internal tooling at reduced coverage). Internal dark is a token set on graphite
since 2026-10-23 (ADR-028): read roles, never a `graphite-*` primitive, and the
Graphs dark board is a reference for layout only, not for its colours.

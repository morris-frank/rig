# Target: the published scientific figure

The gLM handbook register and anything like it — a printed, published, explanatory
diagram of a biological mechanism. Not a chart, not a dashboard card, not
interactive.

## The authority is in the repo, not here

`illustration/docs/gLM-handbook-visual-system.md` (in `Soilytix/internal-hub`, a
`git subtree` of `morris-frank/glm-handbook`) is the authority on composition for
this register, and it is far more specific than this file can be. **Read it before
drawing.** It owns:

- the **repeating motifs** — soil-core spine, zoom lens, rhizosphere halo, microbe
  morphology set, DNA ribbon, BGC cassette, model latent map, design loop — and the
  rule that the same biological object looks the same across chapters;
- **page composition** — hero 1440 × 820 with title at (60, 52) and the thesis
  footer bottom-right, inline figures 600 × 360 or 400 × 620, one dominant visual
  per spread, captions of 60–140 words;
- **legends at the bottom or lower side, never the top corner**, all-caps section
  label with letter spacing;
- the **truth hierarchy** as line style and chips: measurement solid at full
  opacity with a source label, derived evidence solid plus a `derived` chip,
  interpretation dashed and muted, recommendation as a callout with a brand bar;
- the production stance (local SVG assembly, BioRender as scouting source,
  provenance recorded for every sourced asset);
- and the rule that no figure is decorative — every one carries a thesis line and
  one high-yield insight.

Read also `illustration/docs/local-svg-assembly-workflow.md` for the build, and
`illustration/docs/biorender-production-checklist.md` and
`biorender-qa-rubric.md` before declaring a figure finished.

## Two corrections this skill applies on top

**1. Colour comes from the design system by name.** That document lists a private
palette of literal hexes and says so itself in its own header. The mapping is in
`INTERACTIVE-EXPLAINERS.md` § *Static scientific figures* at the repo root:

| handbook value | token |
|---|---|
| surface `#f5f7f5` | `--color-surface-page` |
| ink/title `#212925` | `--color-ink-deep` |
| body `#333f3a` | `--color-ink` |
| muted labels `#5c6a64` | `--color-muted` |
| rule/border `#c4d4cc` | `--color-border` |
| brand accent `#779e29` | `--color-brand` |
| lime `#86eb22` | `--color-primary-green` |
| lime fill `#ddf9cd` | `--color-primary-light-green` |
| panel `#eef3f0` | `--color-surface-page-alt` |
| soft / strong danger | `--color-functional-light-red` / `--color-functional-dark-red` |

Two **deletions**, not substitutions: **info blue `#1a4f8a` and info fill
`#edf4fd` are dropped** — neither is a Soilytix token (the system's blues are
Info `#44A6BD` for status and register A azure for peer series), and an
informational band is carried by the border plus the muted label instead. The
single-use highlight `#00ff87` is dropped as well: `--color-brand` already is the
one accent, and a figure needing a second one is a figure doing two jobs.

This also means the microbe morphology set's "archaea blue" and "phages
blue/purple" need re-deciding against the palette. Flag it; do not quietly
recolour a locked motif.

**2. The gaps stay gaps.** Bronze `#b8843f` (the sequence-or-product container),
the truth chips, and teal fill `#d5f7ed` / text `#005b4a` have no token. A figure
that needs one **says so** rather than writing the hex locally. They are recorded
as a proposed addition to `packages/tokens` upstream.

The eight finished figures were deliberately **not** restyled when they came into
the repo — published artwork with its own history. The mapping governs the *next*
figure, not those.

## Build mechanics

- Author in `illustration/figures/svg/src/`; `figures/svg/*.svg` is **built** from
  it by `tools/inline-assets.py`. Edit the src file, never the built one.
- `figures/svg/manifest.csv` is the closed set: `figure_id`, title, status,
  svg_path, preview_path, source_assets, `truth_status`, notes. A new figure is a
  new row with its sourced assets and truth status recorded, or it does not exist.
- The hygiene hooks skip `figures/`, so do not "fix" whitespace or newlines in
  there — it conflicts the next subtree pull.
- `illustration/` is a subtree of `morris-frank/glm-handbook`, not a fork. A change
  that belongs upstream goes upstream.

## Definition of done

- The visual-system document's composition rules are met (size, title/subtitle
  positions, bottom legend, thesis footer).
- One dominant mechanism, one high-yield insight, one thesis line.
- Motifs reused, not reinvented; the same object drawn the same way as in earlier
  chapters.
- Measured / derived / interpretation / recommendation are visibly distinct, and a
  conceptual figure is marked **schematic** in its caption metadata rather than
  implying measured data.
- Colours are tokens by name; every gap is flagged, none is filled with a hex.
- Every sourced asset's provenance is recorded in the manifest row.
- Built through `tools/inline-assets.py` and the rendered SVG was looked at.

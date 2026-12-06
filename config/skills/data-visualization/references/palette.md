# Palette, type, and the roles they carry

Every value here was read out of the design system: the token file
`src/design-system/tokens/tokens.css` (vendored from `packages/tokens` in
`Soilytix/van-weveren-demo`, itself extracted from the Figma library
`2026-09-02 [SOIL] Design System`), and the pixels of the `Graphs` board exports
in `board/`. Nothing below is invented.

Use the **token name** in code. The hex is here so you can verify a render, not so
you can paste it.

## Colour by role

| Role | Light | Dark | Token |
|---|---|---|---|
| Subject series — the plot, treatment, active path, selection | `#8EDE3D` | `#8EDE3D` | `--color-primary-green` / `--color-brand` |
| Subject wash / area fill under the subject | `#EDFCDE`, fading to transparent | `#26331C`, fading to transparent | `--color-brand-wash` |
| Comparison series — field average, benchmark, control, prior season | `#B48240` | `#B48240` | `--color-primary-gold` |
| Comparison wash | `#F4ECE2` | Gold at low alpha | `--color-primary-light-gold` |
| Trend / model / fitted line, drawn over the data | `#29332E` | `#ECECEA` | `--color-ink` |
| Structure: axis line, tick, baseline, spine | `#CED0CF` | `#323231` | `--color-border-default` |
| Gridline | `#E5E5E0` (the table-rule hairline) | `#323231`, the border role (no dark gridline token — see gaps) | `chart-grid` / `--color-border-default` |
| Context series, unselected bars, "everything else" | `#A5A9A7` | `#72716D` | `--color-ink-faint` |
| Prior period / projection, always dashed | `#CED0CF` | `#72716D` | `--color-border-default` / `--color-ink-faint` |
| Axis and category labels | `#6D7471` | `#A09F9B` | `--color-ink-muted` |
| Value labels, titles, the big number | `#29332E` | `#ECECEA` | `--color-ink` |
| Figure surface (editorial) | transparent | transparent | — |
| Board / page ground | `#F5F6F6` | `#141414` | `--color-surface-page` |
| Card surface (dashboard only) | `#FFFFFF` | `#1E1E1D` | `--color-surface-card` |
| Tooltip / annotation pill | Obsidian fill, white text | `#ECECEA` fill, Obsidian text | `--color-ink` fill, `--color-ink-inverse` text |

Dark is the graphite token set under `data-theme="dark"` (ADR-028, 2026-10-23):
the same role names, moved. It is for internal tools only; a customer-facing
chart is light-only. Lime, Gold, the status colours and both data registers do not
move.

### Status, severity, threshold — and only those

| Meaning | Base (dot, border, needle band) | Field | Text on field | Token stem |
|---|---|---|---|---|
| Good / pass / high confidence | `#779E29` | `#E3E9D8` | `#384C10` | `--color-functional-green*` |
| Warning / watch | `#E59D2A` | `#F0EEE1` | `#785E09` | `--color-functional-yellow*` |
| Error / fail / flagged | `#D23628` | `#F5E6E4` | `#71150E` | `--color-functional-red*` |
| Info | `#44A6BD` | `#D1EDF3` | `#07262D` | `--color-functional-blue*` |

These four hues are unchanged between light and dark. Two hard rules:

- **They are never a series.** A three-category bar chart coloured red/amber/green
  is a chart that has borrowed the status vocabulary and broken it.
- **Info blue is not a data colour.** It is the Info tag and nothing else. The
  only blue in a figure is register A's azure, and only as a categorical peer.

Register A (below) is not status either. Its ember is a category, not a
warning: a red-ish series must never read as *negative*.

The one sanctioned red→amber→green ramp is the **benchmark gauge** arc
(0–40 % / 40–70 % / 70–100 %), where the hues genuinely encode a threshold
judgement. See `chart-forms.md`.

## Data registers

Two registers for figures that need more than subject / comparison / context.
They come from `DESIGN.md` (reinstated 2026-09-23), not from Figma, so check the
target's token file carries the names before relying on them. Never use a ramp
for categories, and never mix register A and register B in one figure.

### Register A — categorical peers

For peer series beyond the comparison. Lime stays the subject and sits above
the register; there is no green peer. Assign hues in this order: **gold, azure,
rose, teal, ember**. Use the tiers as a set: soft field, fill mark, ink label.

| Hue | Fill (`cat-*`, ~3:1 on white) | Ink (`cat-*-ink`, ~6:1) | Soft (`cat-*-soft`) |
|---|---|---|---|
| Gold | `#CA8407` | `#8C5A01` | `#FBF2E7` |
| Azure | `#2998ED` | `#1A67A3` | `#EAF5FF` |
| Rose | `#D76EB9` | `#934A7F` | `#FEF0F9` |
| Teal | `#00AA8E` | `#007460` | `#E6F7F3` |
| Ember | `#EA6B65` | `#A14844` | `#FFF0EE` |

- `cat-teal` falls short of its tier (2.9:1 fill); use its ink when the mark
  carries meaning.
- `cat-gold` is not the comparison gold `#B48240`. See the gaps below.

### Register B — sequential

Two six-step ramps, dark to light, with even lightness steps, for continuous
quantities only (density, magnitude, abundance).

| Step | 1 | 2 | 3 | 4 | 5 | 6 |
|---|---|---|---|---|---|---|
| `scale-green-*` — our measure | `#1F2F0B` | `#3B5616` | `#598221` | `#79B02C` | `#8EDE3D` | `#ECFBDF` |
| `scale-gold-*` — comparison quantity | `#36250F` | `#64461E` | `#95692D` | `#CB8F3D` | `#FFB859` | `#FFF3E5` |

`scale-green-5` is Lime. `scale-gold-5` and `-6` are gamut-clipped.

## Contrast, measured

- **Lime `#8EDE3D` on white is 1.66:1.** It fails AA for text by a wide margin.
  Lime is for areas and marks of 2 px stroke or more; it never carries a word, a
  1 px line, or a small glyph on a light ground. Label a Lime mark in Obsidian
  (7.88:1 on Lime) or place the label off the mark.
- `#6D7471` (muted) is 4.79:1 on white, 4.42:1 on `#F5F6F6` — so it clears AA for
  axis labels on white but **not** on the light board surface. On `#F5F6F6`, push
  axis labels to `--color-ink` or accept the figure is decorative chrome.
- On dark (graphite), ink is 14.10:1 and muted 6.30:1 on the card, and Lime reads
  on its own. Dark is the easier theme for this palette; light is where the care
  goes.
- Solid status tags fail AA in all four statuses (1.96–4.03:1). Use the subtle
  variant — base-tier dot, light-tier field, dark-tier text — in figures.

## Type

| Use | Face | Size | Notes |
|---|---|---|---|
| Figure title (the claim) | Inter 600–700 | 18–24 px (`--text-h6`/`--text-h5`) | a sentence, sentence case |
| Subtitle (measure, units, scope) | Inter 400 | 14 px (`--text-sm`) | `--color-muted` |
| Axis and category labels | Inter 400 | 11–12 px (`--text-xs`) | as on the board |
| Legend | Inter 400 | 12 px | dot + label, direct-labelled instead wherever it fits |
| Section eyebrow | Inter 600, 2.5 % tracking | 12 px (`--text-label-md`) | uppercase |
| **Every number** | IBM Plex Mono 400, `font-variant-numeric: tabular-nums` | 12/14/16 px (`--text-mono-sm/md/lg`) | axis values, data labels, IDs, confidence, percentiles |
| Big stat | IBM Plex Mono or Inter 700 with a mono unit suffix | as the board | unit in `--color-muted` at half the size |
| Caption / source / assumptions | Inter 400 | 12 px | `--color-muted` |

Families: `--font-sans` (Inter Variable) and `--font-mono` (IBM Plex Mono).
Headings are bold 700 at line-height 1.2; body is 1.5 with 1.5 % tracking; labels
1.5 with 2.5 % tracking.

## Geometry and motion

- Stroke weights from the board: series line **2 px**, trend line **1.5 px**,
  axis/baseline **1 px**, gridline **1 px** `#E5E5E0`, dashed prior period
  **1 px** with a `4 2` dash.
- Radii: bars in a sparse bar chart are **pill** (`--radius-pill`); dashboard chart
  cards are `--radius-card` (16 px; the Figma board itself uses 20 px, which is
  not in the set — use the token). Editorial figures have no radius because they
  have no box.
- Spacing on the 4 px scale (`--spacing-*`). Give a figure at least `--spacing-lg`
  of air on every side; the board is generous and the figures read that way.
- Motion: entry `--duration-chart` (600 ms) with `--ease-chart`; stagger group
  members by `--duration-stagger` (40 ms); tooltips `--duration-instant`. Entry
  animation only — nothing loops except an in-progress indicator
  (`--animate-pulse-dot`). All of it off under `prefers-reduced-motion`.

## Known gaps — flag, do not fill

No token exists for these. A figure that needs one says so and stops; the fix is
upstream in `packages/tokens`, not local.

- **Dark gridline.** Dark has no gridline step lighter than `border-default`
  (`#323231`, 1.30:1 on the card), so axis and grid collapse onto one role.
- **No diverging scale.** An effect-size or above/below-baseline field has no
  sanctioned palette. Say so; do not pair the two ramps into one.
- **Two golds.** `--color-primary-gold` `#B48240` (comparison) and `cat-gold`
  `#CA8407` (first peer) are different hexes on one hue. Which wins when a
  figure has both a comparison and peers is undecided; flag it.
- **More than six series.** Lime plus five peers is the ceiling. Beyond that,
  facet into small multiples or flag it; do not invent hues.
- **Truth-ladder chips.** The measured / derived / inferred / recommended
  distinction is the most important thing a Soilytix figure encodes and it
  currently rides on stroke style and opacity alone. It wants three tints derived
  from `--color-brand` and `--color-muted`.
- **Bronze `#B8843F`** for a physical-artefact container (used in the handbook BGC
  figures). `--color-primary-gold` is close but is spoken for as the comparison
  series.
- **Customer-facing dark mode.** Undecided whether it ever ships; today customer
  surfaces are light only. The `Graphs` dark board is a layout reference, not a
  colour source.
- **A readable Lime text colour as a token.** `#384C10` (Functional/Dark Green) is
  the value to use, but the token set does not name it as a text role, which is
  why Lime keeps being reached for and keeps failing.

## The retired palette

The Mint/Bone system (Bone `#F5F3EF`, Mint `#1AB172`, deep Mint `#0B714E`, Lime
ink `#4A7A0F`, warn `#EE7931`, flat, display weights at 200) was retired on
2026-09-18. The Typst document and slide templates now carry the values
above. If you meet one of those hexes in an older file, it is stale — see the
*Retired names* table in `DESIGN.md`.

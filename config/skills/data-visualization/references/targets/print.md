# Target: print — Typst documents, slides, PDF

The figure is going into a page that already has a visual language. Your job is to
make it look like it was designed with the page, not placed on it.

## First, the palette question

The Typst templates (`soilytix-document`, `soilytix-slides`)
carry the same palette as everything else: `#F5F6F6` ground for slides, white for
documents, Obsidian `#29332E` ink, Lime `#8EDE3D` as the one accent
with deep green `#779E29` alongside, `#384C10` for readable green text on light
surfaces, warn yellow `#E59D2A` (rule only) with `#785E09` text.

Each template picks its accent with `accent:` — `"deep"` (Brand/Primary Deep
`#779E29`, the default for documents) or `"lime"` (`#8EDE3D`, the
default for slides). Bind the figure's subject colour to that choice rather than
typing a hex; the retired key `"mint"` still resolves to `"deep"` but must not
appear in anything new.

The templates still set display and h1 light (weight 200) where the Figma system
sets headings bold (700). That divergence is deliberate and unresolved — print
headings were not restyled. **Match the template you are placing the figure
into** and do not restyle the template to match the figure.

Role mapping into the template palette, keeping the invariant roles intact:

| Role | Print value |
|---|---|
| Subject | deep green `#779E29` in documents; Lime `#8EDE3D` on slides, where Lime is the title and rule colour |
| Comparison | Gold `#B48240` |
| Trend / structure / labels | Obsidian `#29332E` |
| Context | a neutral grey from the template's own body/dimmed colour |
| Note / invariant tint | `#E3E9D8` (Status/Positive BG) with `#384C10` text, as the template's `accent-soft` |
| Risk / threshold | the template's `warn` `#E59D2A` (rule or mark, never text), field `#F0EEE1`, text `#785E09` |
| Readable accent text | `#384C10` — never Lime `#8EDE3D` at full chroma for a word |

One accent doing one job. A print figure that needs a second accent is a figure
doing two jobs — split it.

## Two ways to get a figure onto a Typst page

Neither template ships a chart function. That is a real gap: there is no
`#soilytix-chart()`. So you have exactly two honest routes, and where the data
lives picks between them (`tooling.md` → *Stack by authoring context*): a pure
Typst document takes Route A; a chart from a Jupyter notebook (Altair), Python
(matplotlib or Altair) or R (ggplot2 via Quarto) takes Route B.

**Route A — draw it natively with CeTZ (pure Typst documents).**
The type comes from the document's own fonts, the vectors stay vectors, the
figure recompiles with the document, and colours can be bound to the template's
own colour constants rather than re-typed. Import `@preview/cetz` (plus
`@preview/cetz-plot` for axes and plot marks), wrap the drawing in a `figure` with
a real caption, and size it in the document's measure rather than in pixels.

**Route B — export vector and `#image()` it.** Right for a chart built in Python
or R, a figure that already exists on the web, or one whose geometry is generated
by a script (contours, a sampled field, a layout). Prefer PDF with embedded fonts
(matplotlib `pdf.fonttype=42`, R `cairo_pdf`) or outlined SVG. Two things will bite you, so handle them up front:

- **Text in an embedded SVG is not the document's text.** Convert type to outlines
  before embedding, or leave the SVG textless and set every label in Typst next to
  it. Do not ship an SVG whose labels depend on a font being installed.
- **Verify the first embed by compiling and looking at the PDF.** Typst's SVG
  support is not total; confirm gradients, dash arrays and clip paths survived
  rather than assuming.

Never embed a raster chart. A PNG of a chart in a PDF is a defect — it cannot be
zoomed, selected, or reflowed, and it dates the document to the day it was
screenshotted.

## Sizing and layout

- Size to the **measure**, not to a pixel count: full column width, or a stated
  fraction of it. A figure that has to be scaled to fit was drawn at the wrong
  size.
- **Type does not scale.** If the figure is reduced on the page, the labels shrink
  with it. Target 8–9 pt rendered for axis labels, 10–11 pt for the title. Draw at
  final size and check by printing or zooming to 100 %.
- Stroke weights that survive print: series line 1 pt, structure 0.5 pt,
  gridlines 0.25 pt or absent. Web's 1 px hairlines disappear.
- Hairline grids, generous margins, no boxes, no shadows — the templates are flat
  and the figures are too.
- **Slides:** one claim per slide, the figure dominant, the title carrying the
  finding. 16:9. No dashboard grids of small charts on a slide; a slide holds one
  figure or a row of at most three stat tiles.
- **Documents:** a numbered `figure` with a caption that states the measure, units,
  *n*, source and assumptions. The caption is where the provenance invariant is
  satisfied in print — it is not optional, and it is not the title repeated.

## Colour-blind and greyscale

Print is where colour-only encoding fails hardest — documents get photocopied and
projected. Every series carries a second channel: a direct label, a distinct dash
pattern, a marker shape, or clear separation in lightness. Check the figure in
greyscale before you ship it; deep green and Gold are closer in luminance than they look
in colour.

## Definition of done, print

- Colours come from the template's own bindings (`accent`, `accent-deep`,
  `accent-soft`, `warn`, `ink`, `surface`) for a native chart, or from the same
  tokens through the shared matplotlib style, Altair theme or ggplot2 theme for an
  embedded one; never from re-typed hexes.
- Vector throughout; no raster chart; embedded SVG text is outlined or replaced by
  Typst text.
- Labels are legible at final rendered size, checked at 100 % zoom.
- The caption carries measure, units, *n*, source and assumptions.
- Every series is distinguishable in greyscale.
- The document **compiles and the PDF was opened and looked at** — page by page for
  the pages the figure touches.

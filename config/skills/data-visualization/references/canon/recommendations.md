# Standing Recommendations

The house picks. The canons supply the *principles and the citations*; this file supplies the *concrete defaults* — which chart, which library, which colour source, which export path, whose house style to copy. It is **canon-independent**: read it for any request that names a tool, a library, a chart type, a palette, a font, or an export target, whatever canon the routing table sends you to.

Two standing rules apply throughout:

- **Cite the canon for the principle, this file for the pick.** "Prefer a dot chart over a pie" is Cleveland & McGill (`perception`); "build it in Observable Plot" is this file.
- **Tool facts rot.** Version numbers and package capabilities below were true at the July 2026 review. Treat anything with a version number as volatile — check the installed version or maintained docs before asserting it or hard-coding against it. The *verdicts* (canvas-first libraries are wrong for print) are stable; the *versions* are not.

## Default stack

- **Python — the primary path for report figures.** matplotlib + a shared `.mplstyle`; `plotnine` or `seaborn.objects` for grammar-of-graphics work; **Great Tables** for tabular exhibits; `cmcrameri`/`palettable` for colour. Export to **PDF with `pdf.fonttype=42`** (embedded TrueType) or **SVG with `svg.fonttype='path'`** (outlines), then embed in Typst.
- **Web / TypeScript — anything web-delivered, interactive, or bespoke-editorial.** **Observable Plot** as the default; **Vega-Lite + `vl-convert`** where a declarative, CI-rendered spec is preferable; **D3 + the FT `g-` helpers** for bespoke pieces. Render static output headlessly (jsdom, `vl-convert`); reach for Playwright/Puppeteer only when you genuinely need full CSS layout.
- **Shared across both.** One design-token file → `.mplstyle` + Vega theme + CSS/OKLCH variables; the *same* font families installed for both stacks; provenance sidecars; image-diff regression tests.

The benchmark that confirms the shared-token setup works: **a bar chart produced in matplotlib and the same chart in Observable Plot should be visually indistinguishable inside the same Typst PDF.**

## Library verdicts — web

| Library | For static, print-quality editorial | Notes |
|---|---|---|
| **Observable Plot** | ✅ Primary web choice | Grammar of graphics over D3, concise; headless SVG via the `document` option + jsdom. Less control than raw D3 for heavy annotation; pointer interactions don't serialise server-side |
| **Vega-Lite (+ `vl-convert`)** | ✅ Best for reproducible pipelines | Browserless SVG/PDF/PNG (Rust + resvg, no Node/Chromium). Fine annotation and exact label placement are harder than in Plot/D3 |
| **D3** | ✅ Bespoke only | Low-level toolkit, not a chart library — overkill for a standard bar chart, right for novel layouts. SSR via jsdom/d3-node |
| **Layercake (Svelte)** | ◑ Good in Svelte newsrooms | Components compile away, clean SSR to SVG, fits a token approach. The current newsroom trend |
| **visx** | ◑ If you live in React | D3 primitives as React components; you assemble the chart |
| **Nivo** | ◑ React, SSR possible | Opinionated defaults, dashboard-leaning |
| **ECharts** | ◑ Can export SVG | Feature-rich; dashboard aesthetic to fight |
| **Plotly.js** | ◑/❌ | Fine for interactive HTML; print via Kaleido is heavyweight |
| **Chart.js** | ❌ Avoid for print | Canvas-first, raster, dashboard-oriented |
| **Highcharts** | ❌ Avoid | Dashboard/product framing, and commercially licensed |
| **amCharts** | ❌ Avoid for print | Product/dashboard |

## Library verdicts — Python

| Library | Verdict | Notes |
|---|---|---|
| **matplotlib** | ✅ The print workhorse | Encode house style once in `.mplstyle`. Verbose API and dated defaults, but nothing beats it for deterministic vector export. PGF/LaTeX backend for perfect maths |
| **plotnine** | ✅ Statistical/grammar work | ggplot2's grammar in Python; easiest way to port a ggplot or BBC-style theme. Sits on matplotlib |
| **Altair** | ✅ Declarative, cross-stack | Vega-Lite from Python; pairs with `vl-convert-python` (no browser/Node) and shares a theme with web Vega output |
| **seaborn (`seaborn.objects`)** | ✅ Exploratory/mid-fi | Explicit grammar API now; inherits matplotlib's export strengths |
| **Great Tables** | ✅ For tables | Tables as first-class display objects. For small *n* and exact values, a well-set table beats a chart — Tufte's point, and it holds hardest in reports |
| **Plotly + Kaleido** | ◑ | Kaleido v1+ needs a system Chrome. Fine for interactive HTML; heavyweight and typographically weaker than matplotlib for print |
| **Bokeh, holoviews/hvplot** | ◑ Exploration | Web/interactive first, export weaker. Skip for print artefacts |
| **PyGWalker** | ❌ For publication | Tableau-like exploratory UI — analysis, not artefacts |

**Colour tooling:** `palettable` (ColorBrewer and others), `colorcet` (Kovesi perceptually-uniform maps), **`cmcrameri`** (Crameri's scientific colour maps — the pick for soil/agri scientific figures), `colorspace` (HCL); `coloraide`/`culori`/`chroma.js`/`colorjs.io` for OKLCH generation.

## Chart-form defaults

- **Select by relationship, not by chart family** — deviation, correlation, ranking, distribution, change over time, magnitude, part-to-whole, spatial, flow (FT Visual Vocabulary). Pick the simplest form that makes that relationship legible.
- **Default to bars, dots, and lines over pies and bubbles.** Put the most important quantity on the most accurate channel — position and length before area and colour (`perception`).
- **Size by area, not radius or diameter.** Even then area is weak: a mark twice the area reads as roughly 1.6× larger.
- **Bar charts start at zero** — length *is* the encoding there. Truncation is defensible for indexed/ratio data where zero isn't meaningful, but must be signalled explicitly.
- **Log scales** for multiplicative data and wide dynamic ranges — labelled clearly for non-technical readers.
- **No dual axes.** The apparent relationship is an artefact of arbitrary scaling and invites spurious-correlation readings.
- **Direct labelling over legends.** A legend forces a colour-matching round-trip; direct labels avoid it and help CVD, screen-reader, and low-vision readers.
- **Uncertainty is first-class.** Show distributions, not bare means; prefer gradient plots, violins, or CI bands over bar-plus-error-bar (Correll & Gleicher). Distinguish inferential uncertainty (SE of the mean) from outcome uncertainty — conflating them misleads about effect size. `ggdist` operationalises much of this.
- **Annotation: three or four, maximum.** Point at the argument. The chart should make one clear claim. Editorial charts are *explanatory* (author knows the finding and guides the reader), not *exploratory* — the headline is the finding.
- **Small multiples** over an overloaded single chart when comparison across groups is the task.

## Colour picks

- **Continuous data has a right answer**: perceptually uniform maps — **viridis/cividis** (linear lightness in CAM02-UCS; cividis additionally CVD-optimised) or **Crameri's scientific colour maps**. **Never rainbow/jet**: not perceptually uniform, introduces false boundaries, hides real ones, CVD-unsafe, and collapses in greyscale.
- **Palette by data type**: sequential for ordered magnitude, diverging for deviation around a meaningful midpoint, categorical for unordered classes. **ColorBrewer** (Brewer) remains the standard source and flags CVD- and print-safety.
- **Author in OKLCH** (perceptually uniform L/C/H, CSS Color 4) so tonal scales and equal-contrast palettes are predictable — HSL's flaw is that equal lightness values look wildly different across hues. Export to hex/sRGB with fallbacks.
- **Check before shipping**: a CVD simulator (Coblis, Color Oracle, Sim Daltonism), greyscale, and WCAG contrast (4.5:1 for normal text). Use redundant encoding — direct labels, shape, dash — never colour alone.
- **Print vs screen**: sRGB colours can fall outside CMYK gamut; saturated blues and greens shift on press, and heavy coverage on tinted stock changes appearance.

## Typography in charts

- **Hierarchy**: title = the finding → subtitle = the measure and its units → annotation → axis labels → source/footnote.
- **Tabular figures** (`font-variant-numeric: tabular-nums`) for axes and tables; **variable fonts** for a compact type system; optical sizing where the family offers it.
- **Load fonts before any headless capture** (`await document.fonts.ready`) or text reflows and substitutes. Live text + embedded fonts for editable output; outline to paths only when fidelity beats selectability.
- Few, light gridlines; ticks only where they aid reading; no heavy frames or moiré.

## House styles worth copying

- **Financial Times — the single best one to copy.** Visual Vocabulary as the selection tool (ft.com/vocabulary; `Financial-Times/chart-doctor`, plus `ft-interactive/visual-vocabulary` for D3 templates). The `g-` component libraries — `g-chartframe` (FT-styled SVG frames with web/print/social/video factories), `g-chartcolour` (palettes), `g-axis`, `g-legend`, `g-annotations` — are low-level D3 helpers, not a turnkey library. Type: **Financier** (Klim/Kris Sowersby, Display and Text cuts) for headlines, **Metric** for body and graphics, packaged in Origami `o-fonts`. The paper canvas is **`#FFF1E5`** (Origami `o-colors`; a legacy `#FFF1E0` still circulates — verify against `o-colors` before hard-coding, and take live hexes from `g-chartcolour`, not screenshots). Doctrine from **Alan Smith** (*How Charts Work*, 2022; the Chart Doctor column): subtitles state measure and units, direct-label series, minimal gridlines, explicit source line, don't value design over information. The `graphics-style-guide` repo is archived (2018) and holds principles, not hexes.
- **BBC** — `bbplot` (`bbc_style()` + `finalise_plot()`) and the Visual and Data Journalism cookbook: the canonical example of a house style encoded as a one-line ggplot theme plus a reproducible finalise/export step. Copy the *pattern* even in Python.
- **The Economist** — red top-tab, Econ Sans; `ggthemes::theme_economist`; public design-system write-up.
- **Reuters Graphics**, **The Pudding** (essayistic, Svelte/D3 scrollytelling), **Bloomberg Graphics**, **The Guardian**, **NYT Upshot** — reference-grade, mostly bespoke D3.
- **Datawrapper blog** (Lisa Charlotte Muth) — the best free practitioner writing on colour, axes, labelling, annotation.
- **Urban Institute**, **Pew**, the **UK ONS** service manual (explicit chart-typography rules), and the **Royal Statistical Society** "Best Practices for Data Visualisation" — explicit, reproducible, and style-tied-to-code.
- **`ai2html`** (NYT, open source) for the newsroom reality that the tool gets you 80% and a designer finishes it — commit the finishing steps rather than treating them as one-offs.

## Typst

- `image()` takes SVG natively; **PDF embedding arrived in Typst 0.14.0** (embedded directly on PDF export, rasterised for PNG, converted for SVG/HTML). Before 0.14 this needed the `muchpdf` package. PDF-as-image is **unsupported under strict PDF/A-3 or PDF/UA-1** — use SVG there.
- **Prefer matplotlib PDF** (`pdf.fonttype=42`, fonts embedded) or **SVG with `svg.fonttype='path'`**. Avoid SVG with live text unless Typst has the identical font installed — glyph substitution is the single most common cause of "why does my embedded chart look wrong".
- **Native Typst plotting**: `lilaq` is the most feature-complete scientific option (matplotlib-like API, colormesh/contour/quiver/boxplots/error bars/twin axes; pre-1.0), `cetz-plot` is lower-level on CeTZ; `plotst`/`simple-plot`/`plotsy-3d` are narrower. **Recommendation**: author data-carrying charts in matplotlib/Altair and embed them, so the same figures are reusable outside Typst and provenance and tests live in Python; use lilaq/CeTZ for diagrams, schematics, and simple inline annotated plots where Typst-native typography and zero round-trip matter. Reassess lilaq for primary charting at 1.0.

## Export, reproducibility, provenance

- **matplotlib**: `pdf.fonttype=42` (Type-42/TrueType embedded — the default Type-3 is rejected by many venues; `ps.fonttype=42` for EPS). `svg.fonttype='none'` gives smaller files with live text but viewer-dependent appearance; `'path'` (the default) is identical everywhere but not editable.
- **Headless rendering**: Puppeteer/Playwright give full CSS including print `@page` and high DPI via `deviceScaleFactor`; `resvg`/`resvg-js` is a fast browserless SVG rasteriser (and sits inside `vl-convert`). Kerning can differ between renderers.
- **Determinism**: pin versions, avoid timestamps, set matplotlib's `svg.hashsalt`, rely on Plot's deterministic headless class names. Add **image regression tests** (`pytest-mpl`, pixelmatch) for stable high-value figures.
- **Provenance sidecar** per figure: source, query or acquisition method, date, caption, and a hash of the input data — alongside the figure code in version control. Cheap now, expensive to retrofit.
- **Accessibility**: alt text for every figure, a data-table fallback where practical, CVD and greyscale checks, contrast verified.

## Soil and agri data specifically

- **Compositional data** — proportions or relative abundances summing to a constant (microbiome relative abundance, texture fractions) induce **spurious negative correlations** between components. Apply a log-ratio treatment (CLR/ILR) before correlating or ordinating, and say in the caption which one.
- **Show measurement noise honestly** — plot the distribution across replicates and sites, not means alone; for a trial figure the spread *is* the finding as often as the difference is.
- Use `cmcrameri` for continuous scientific figures; keep the same map across a report series so readers learn it once.

## Per-chart checklist

1. **Selection** — identify the relationship (FT Visual Vocabulary); pick the simplest chart that shows it.
2. **Encoding** — most important quantity on the most accurate channel; bars/dots/lines by default; size by area.
3. **Scale honesty** — bars from zero; signal truncation; label logs; no dual axes.
4. **Colour** — palette type matches data type; perceptually uniform for continuous; CVD- and greyscale-safe; from the tokens.
5. **Type** — title = finding; subtitle = measure + units; direct labels; tabular figures; light gridlines; source line.
6. **Uncertainty** — distributions over means; gradient/violin/CI over bare error bars; inferential vs outcome distinguished; log-ratio caveat where compositional.
7. **Annotation** — three or four, pointing at the argument; one clear claim.
8. **Provenance** — source on the chart; data, code, and caption metadata in version control; alt text written.

## Reading list

- **Tufte**, *The Visual Display of Quantitative Information* — integrity and data-ink; the founding text.
- **Cleveland**, *The Elements of Graphing Data*, and **Cleveland & McGill (1984)** — the perceptual evidence base; also dot plots and **banking to 45°** (choose the aspect ratio so line segments average ~45° for best slope discrimination).
- **Bertin**, *Semiology of Graphics* (1967) — the original visual variables, parent of every marks-and-channels framework.
- **Wilkinson**, *The Grammar of Graphics*, and **Wickham**, "A Layered Grammar of Graphics" (2010) — the theory behind ggplot2, Vega-Lite, and Plot; the layered version separates stat/geom/scale/coord/aesthetic so one component can change in isolation.
- **Munzner**, *Visualization Analysis and Design* — what/why/how, marks and channels, expressiveness and effectiveness.
- **Cairo**, *The Truthful Art* and *How Charts Lie* — truthfulness and editorial reasoning (see the `truth` canon).
- **Claus Wilke**, *Fundamentals of Data Visualization* (free online) — the best single modern practical reference.
- **Kieran Healy**, *Data Visualization: A Practical Introduction* (free online) — ggplot2-based and principled.
- **Alan Smith**, *How Charts Work*, plus the FT Chart Doctor column — the FT doctrine.
- **Also worth naming**: Stephen Few (dashboards, bullet graphs), Naomi Robbins (*Creating More Effective Graphs*), Colin Ware (*Information Visualization*), Isabel Meirelles (*Design for Information*), Andy Kirk (*Data Visualisation*), Jeffrey Heer and the UW/Stanford Interactive Data Lab (Vega lineage, perception studies).
- **Repos**: `ft-interactive/g-chartframe`, `g-chartcolour`, `g-axis`; `bbc/bbplot` and `bbc/rcookbook`; `vega/vl-convert`; `posit-dev/great-tables`; `observablehq/plot`.
- **Blogs**: Datawrapper, Nightingale (Data Visualization Society), Observable, Michael Correll on uncertainty.
- **Colour**: ColorBrewer, Crameri's Scientific Colour Maps, the viridis/BIDS colormap talk.

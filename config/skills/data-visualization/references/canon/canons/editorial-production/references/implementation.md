# Editorial Production Reference

## FT-led design and selection

- Use the **Financial Times Visual Vocabulary** to select a chart by its primary relationship: deviation, correlation, ranking, distribution, change over time, magnitude, part-to-whole, spatial, or flow. It is a starting point, not a chart wizard.
- Use the FT hierarchy: title states the finding; subtitle states the measure and units; direct-label series; keep gridlines minimal; include a source line. Use a small number of annotations that point to the argument.
- Treat FT's `g-` libraries and Chart Doctor materials as reference implementations for reusable editorial components. Verify active palette values in maintained FT Origami or `g-chartcolour` sources before hard-coding them; the historic paper colour is commonly `#FFF1E5`, but tokens can move.
- Use Tufte's integrity constraints (honest scale, show the data, avoid distortion) as hard constraints. Treat data-ink maximisation and anti-chartjunk as defaults, not laws: Bateman et al. (2010) found embellishment could improve later recall without reducing interpretation accuracy in its study context.

## Encoding, colour, and uncertainty

- Select sequential palettes for ordered magnitude, diverging palettes for meaningful deviation around a midpoint, and categorical palettes for unordered classes. Prefer perceptually uniform continuous maps such as viridis/cividis or Crameri maps; avoid rainbow/jet for analytic data.
- Check colour-vision deficiency and greyscale performance; use redundant encodings (direct labels, shape, dash) rather than colour alone. Use OKLCH for generated token scales where possible, with sRGB fallbacks.
- Start bar-chart axes at zero. Signal any non-zero or logarithmic scale clearly. Avoid dual axes unless the relationship cannot be expressed more honestly another way.
- Prefer distribution- or interval-aware encodings when the decision needs uncertainty. Correll and Gleicher's *Error Bars Considered Harmful* is a useful named source for avoiding bare bar-plus-error-bar defaults; distinguish inferential uncertainty from outcome variability.

## Stack choice and export

| Context | Prefer | Why | Watch for |
|---|---|---|---|
| Bespoke interactive/editorial web graphic | D3 | Exact low-level control | More scaffolding and custom layout work |
| Standard web/static SVG | Observable Plot | Concise grammar over D3; headless SVG through a supplied document | Pointer interactions do not serialize into static output |
| Declarative, CI-friendly static output | Vega-Lite + `vl-convert` | Browserless SVG/PNG/PDF renders | Fine editorial annotation can be less direct than D3/Plot |
| Report-grade Python | matplotlib + `.mplstyle` | Mature vector PDF/SVG export and central style control | Set font and export options deliberately |
| Python declarative specs | Altair + `vl-convert-python` | Vega-Lite parity across Python and web | Validate installed converter behavior |
| Table-first display | Great Tables | Exact lookup values and publication-quality tables | Do not force a chart where a table answers better |

- For matplotlib PDF, set `pdf.fonttype: 42` when the destination requires embedded TrueType fonts. For SVG, choose `svg.fonttype: none` only when target viewers have the font; choose paths when visual fidelity outweighs editable/selectable text.
- For browser capture, wait for `document.fonts.ready`; otherwise text reflows or substitutes. Keep layered SVG semantic where hand-finishing is expected, and commit deterministic finishing steps rather than treating them as invisible manual work.
- For Typst, prefer tested SVG or embedded-font PDF and inspect the final PDF. Font mismatch is a common cause of chart drift. Treat Typst package/tool capability claims as version-sensitive.

## Shared tokens, reproducibility, and accessibility

Define one token source for palette, typography, spacing, figure dimensions, and DPI. Generate or derive:

- `.mplstyle` and any plotnine/seaborn theme;
- Vega/Vega-Lite and Observable Plot defaults;
- CSS custom properties (preferably authored in OKLCH) and hand-finishing tokens.

Keep figure code and inputs in version control. Store a sidecar with source, query or acquisition method, date, caption, and an input-data hash. Make rendering deterministic (pin versions, avoid timestamps, set a stable matplotlib SVG hash salt where appropriate) and use image-regression tests such as `pytest-mpl` or pixelmatch for important stable figures.

For every published chart, provide alt text, a data-table fallback where practical, colour-vision and greyscale checks, and sufficient contrast for text. Prefer live, embedded fonts for editable outputs; convert text to paths only when fidelity is the higher requirement.

## Further named sources

- Edward Tufte, *The Visual Display of Quantitative Information* — integrity, lie factor, data-ink, small multiples.
- William Cleveland and Robert McGill, “Graphical Perception” — accuracy hierarchy; use the `perception` canon for the detailed evidence.
- Alberto Cairo, *How Charts Lie* — honesty and critical reading; use the `truth` canon for the audit.
- Tamara Munzner, *Visualization Analysis and Design* — what/why/how, marks, channels, expressiveness, and effectiveness.
- FT Visual Vocabulary and Chart Doctor — relationship-first selection and editorial practice.
- BBC `bbplot` and Visual/Data Journalism Cookbook — house style encoded as reusable code and finalisation.
- Fabio Crameri et al., “The misuse of colour in science communication” — scientific colour-map discipline.
- Michael Correll and Michael Gleicher, “Error Bars Considered Harmful” — uncertainty encoding trade-offs.

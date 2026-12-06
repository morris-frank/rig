# Editorial Production Canon

Use this canon to move from a defensible design decision to a reproducible, publication-quality chart. It is an implementation canon: cite the named guide, project, or technical documentation that supports the decision, and distinguish a stable principle from a version-sensitive tool fact.

## Workflow

1. **Choose the relationship, not the library.** Use the Financial Times Visual Vocabulary: deviation, correlation, ranking, distribution, change over time, magnitude, part-to-whole, spatial, or flow. Pick the simplest form that makes that relationship legible; the Vocabulary is a starting point, not a wizard.
2. **Adopt an explanatory hierarchy.** Write the finding in the title; put measure and units in the subtitle; directly label series where possible; use a light grid and a source line. Treat annotation as part of the argument, not decoration. Route the data/encoding decision through `perception`, and the honesty check through `truth`.
3. **Choose the production stack by output.** Default to Observable Plot for concise web SVG, Vega-Lite plus `vl-convert` for declarative browserless renders, D3 for bespoke work, matplotlib for report-grade Python figures, and Altair when a Vega-Lite specification is useful from Python. Do not select a canvas/dashboard library for print-quality vector output merely because it makes a quick chart.
4. **Make the house style portable.** Define colours, typography, spacing, dimensions, and DPI once in JSON/YAML tokens. Generate or maintain the corresponding `.mplstyle`, Vega theme, and CSS variables from those tokens; use the same fonts across renderers.
5. **Publish robustly.** Prefer SVG or embedded-font PDF. Load fonts before browser capture; decide deliberately whether SVG text remains live or becomes paths. For Typst, verify the output in the target PDF, not just in the source renderer.
6. **Ship an auditable figure.** Keep figure code, input-data identity, caption/source metadata, and a hash or query reference together. Check colour-vision and greyscale robustness, provide alt text and a data-table fallback, and add image regression tests for stable high-value figures.

## Default recommendations

| Need | Default | Escalate when |
|---|---|---|
| Fast, principled web/static chart | Observable Plot → SVG | Use D3 for novel geometry or exact bespoke annotation |
| Deterministic CI vector render | Vega-Lite + `vl-convert` | Use a browser capture only when full CSS/browser layout is essential |
| Python report figure | matplotlib + shared `.mplstyle` | Use Altair for declarative cross-language specs; use plotnine/seaborn.objects for grammar-led analysis |
| Table with exact values | Great Tables | Use a chart only when the relationship, not lookup, is the task |
| Typst report | Embed tested SVG or PDF | Use native Typst plotting only for diagrams/simple inline plots until it meets the needed charting scope |

## Source discipline

- Attribute relationship choice to the **FT Visual Vocabulary**; attribute FT palette or component behavior to the relevant maintained FT/Origami repository, not an old screenshot or copied hex value.
- Attribute data-ink and integrity claims to **Tufte**, but present minimalism as a strong default rather than settled science; the supporting research and counterevidence live in the implementation reference.
- Treat tool versions, renderer behavior, and package capabilities as volatile. Check maintained documentation or the installed version before making a current claim or hard-coding a version.
- Read [`editorial-production/implementation.md`](editorial-production/implementation.md) for FT doctrine, stack trade-offs, export specifics, colour, uncertainty, and the full practical checklist.
- Read the skill-root [`tooling.md`](../tooling.md) for the concrete picks this canon's tables summarise: per-library verdicts, FT type and palette detail, comparable house styles, Typst plotting state, and the reading list.

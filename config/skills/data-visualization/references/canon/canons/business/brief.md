
# Canon: Business (Data at Work)

> Part of the dataviz canon in the **data-visualization** skill. Router and shared rules: [`../../README.md`](../../README.md). For the underlying perceptual-accuracy science this canon applies, see the **perception** canon; for auditing a business chart for deception, see the **truth** canon (Camões's own "Lying and Deceiving with Charts" material closely parallels Cairo's taxonomy — cross-reference both).

Source: Jorge Camões, *Data at Work: Best Practices for Creating Effective Charts and Information Graphics in Microsoft Excel* (New Riders, 2016). Not a book about Excel mechanics — a full perceptual and organizational theory of chart design, aimed specifically at the "obscure, everyday users of office tools" building reports and dashboards inside organizations, as distinct from graphic designers building for mass media audiences.

## Core Principle

**"The purpose of data visualization in organizations is not to make beautiful charts; it is to make effective charts"** — and effectiveness is task- and audience-dependent, not a fixed aesthetic. Camões's discipline throughout: business visualization has a different production/consumption process, a different (usually smaller) information asymmetry between author and audience, and different tool constraints than journalistic or artistic visualization — so importing those other worlds' conventions wholesale is itself a design error (a point that directly echoes the **craft** canon's warning against judging one discourse by another's rules).

## From Data to Chart: The Building Blocks

- **The proto-chart.** Every chart begins as a transcription of table values into pairs of coordinates on a 2-D plane — this is the one universal step. Depth (a third physical dimension) is **not used** in data visualization; anything that looks 3-D is a transformation applied afterward, and every such transformation has a real accuracy cost (see *Anatomy of a Bad Chart* below).
- **Retinal variables.** The visual attributes available to encode data once it's on the plane — position, length, angle, area, color, shape, texture — the same encoding vocabulary Cleveland & McGill rank by accuracy (see the **perception** canon) and Cairo names as chart "grammar" (see the **truth** canon). Camões's frame adds a business-specific test: **"the more design dimensions and the more transformations you apply, the less effective the chart becomes"** — with the significant exception that transformations serving genuine perceptual clarity (a treemap's hierarchical nesting) are unlike transformations serving decoration alone (an exploded, pseudo-3-D pie chart).
- **Anatomy of a bad chart.** Camões's own worked teardown of a pseudo-3D, exploded pie chart catalogs the recurring business-chart failure modes in one place: mismatched title/content, an inappropriate font (setting an unintentional tone), a wrong chart type for the comparison, backward time direction, the 3-D effect itself, exploded slices that lose their contrast-through-difference purpose when applied to every slice, insufficient color differentiation, unnecessary legends, frames that add visual clutter with no informational payoff, gratuitous clip art, too many slices to compare, inconsistent color-to-category mapping across companion charts, and an over-saturated background competing with the data for attention.

## Perception, Cognition, and the Principle of Least Effort

Camões grounds chart design in the mechanics of the eye-brain system, then draws a single operating rule from it: **"between two informationally equivalent charts, the best one is the one that requires fewer saccades"** (fewer discrete eye movements/fixations). This follows from several converging facts about vision:

- **The arc of visual acuity.** Only a tiny fraction of the visual field (~5%, joining your outstretched thumbs) is processed at full resolution — "the brain spends about half of its visual processing power" on that sliver. A chart element outside that arc (e.g. a legend on the far side of the plot) forces a saccade and a working-memory round trip to decode.
- **Direct labeling beats legends.** Camões's own worked example: a multi-line unemployment chart with an external legend forces the reader into an internal monologue of color-matching and memorization ("the red line... no, orange... let me check the legend again"); the same chart with each line labeled directly at its endpoint removes the color-matching task and the saccade entirely.
- **Pre-attentive processing and salience.** Some visual features (color, size, orientation) are processed automatically, before conscious attention — this is why a single differently-colored square "pops out" of a field of identical squares. Camões's business application: use salience deliberately to create a reading hierarchy — e.g. a manager comparing one sales rep against a team should see that rep's series highlighted and the rest muted to a uniform backdrop, not all series competing for equal attention.
- **Gestalt laws** (proximity, similarity, segregation/enclosure, connectivity, common fate, closure, figure/ground, continuity) — the same perceptual-grouping principles from vision science that determine whether a reader perceives scattered marks as belonging to one series or several, one group or many, without any explicit encoding telling them so.
- **Weber's Law and Stevens' Power Law** — the same two psychophysical results the **perception** canon documents from Cleveland & McGill; Camões independently arrives at them as the reason charts need grid lines/reference lines (Weber's Law: detecting a difference requires it to be proportionally large enough against the reference) and the reason readers systematically misjudge area/volume-encoded quantities (Stevens' Power Law).

## Task-Based Chart Selection

Camões classifies analytical questions into six categories, and organizes the book's own chart-type chapters around them — a business-context complement to the **perception** canon's encoding-accuracy hierarchy (use this to pick a *chart family*; use perception to pick the best *encoding within it*):

| Question category | What it asks | Chart families |
|---|---|---|
| **Order** | How do items rank against each other? | Dot plots, slope charts, strip plots, bullet charts |
| **Composition** | How do parts relate to a whole? | Pie/donut charts (heavily critiqued — see below), treemaps/sunburst charts, stacked bar charts, Pareto charts |
| **Distribution** | How are values spread, and where are the outliers? | Box-and-whisker plots, histograms, cumulative frequency distributions |
| **Evolution (change over time)** | How does a value move over time? | Line charts, step charts, cycle plots, sparklines |
| **Relationship** | How do two or more variables covary? | Scatter plots, bubble charts |
| **Profiling** | How do many items compare across many dimensions at once? | Panel charts, small multiples, horizon charts, reorderable matrices |

Camões's own note on sequencing: **order, composition, and distribution questions are typical of an early, exploratory stage of analysis; evolution, relationship, and profiling questions search for shapes in the data that already assume some prior knowledge** — a useful diagnostic for where in an analysis a stakeholder's question actually sits.

## Reaching the Audience: WITFM and Salience Staging

Camões's practical framework for the "will anyone actually look at this" problem, worth citing directly when advising on stakeholder communication:

- **WITFM ("What's In There For Me")** — the data is personally relevant to the audience (their product, their numbers).
- **The data have it all** — the finding is so compelling that minimal design effort is needed to earn attention.
- **Reason and emotion** — an emotional hook earns the initial look, but the visuals stay clean and rational (see the **truth** canon's caveat: the hook may earn attention, but it can't smuggle in an unsupported claim).
- **Reason is the only reason** — the audience is professionally obligated to look regardless of design quality; reward that obligation with real effectiveness.
- **Clown nose** — an explicit anti-pattern: vivid color and motion compensating for a chart with nothing real to say.

Paired with a three-tier salience method for staging a reader's attention across a chart with many series: **Primary** (the one entity requiring permanent attention), **Significant others** (competitors or reference categories), **Everyone else** (muted background context, visible but not competing for attention).

## Lying and Deceiving with Charts (the business-context version)

Camões devotes a full section of Chapter 14 to the same deception mechanisms the **truth** canon documents from Cairo, independently arrived at from a business-reporting angle — cite both canons together when auditing a corporate chart: **exaggerating differences**, **distorting time series**, **aspect ratio** manipulation, **omitting points**, **mistaking variation for evolution** (treating ordinary noise as a meaningful trend), **double axes**, **pseudo-3D**, missing **context**, and the catch-all **"when everything goes"** (a chart with so many simultaneous violations that no single fix suffices — the redesign-from-scratch case).

## Reference Files

- [`references/perception-foundations.md`](references/perception-foundations.md): the proto-chart, retinal variables, eye physiology, saccades, pre-attentive processing/salience, and Gestalt laws in full, with Camões's own worked examples
- [`references/chart-selection-and-color.md`](references/chart-selection-and-color.md): the full task-based classification with chart families, and color's functional tasks (categorize, group, emphasize, sequence, diverge, alert)

## Further Reading

- Camões, Jorge. *Data at Work: Best Practices for Creating Effective Charts and Information Graphics in Microsoft Excel*. San Francisco: New Riders, 2016.
- Few, Stephen. *Show Me the Numbers* and *Information Dashboard Design* — a named influence and reviewer of this book (thanked in its acknowledgments); do not conflate the two authors when citing either.
- Ware, Colin. *Information Visualization: Perception for Design* — the direct source Camões cites for pre-attentive processing and salience.
- Kosslyn, Stephen M. *Graph Design for the Eye and Mind* — cited for cone-cell color-sensitivity distribution and the "principle of appropriate knowledge" (also cited independently by Cairo in the **truth** canon).

## About the Author

**Jorge Camões** studied statistics and information management, consulted on data visualization for major pharma and retail clients, and runs the data-visualization blog Excelcharts.com. *Data at Work* was reviewed by both Alberto Cairo (who introduced Camões to his publisher) and Stephen Few — the book sits deliberately at the intersection of Cairo's honesty-focused and Few's business-dashboard-focused traditions, applied specifically to spreadsheet tools.

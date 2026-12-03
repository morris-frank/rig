
# Canon: Truth (How Charts Lie)

> Part of the dataviz canon in the **data-visualization** skill. Router and shared rules: [`../../README.md`](../../README.md). For *why* a given encoding is hard to read accurately (independent of intent to deceive), see the **perception** canon; for the professional ethos behind a designer's choices, see the **craft** canon.

Source: Alberto Cairo, *How Charts Lie: Getting Smarter about Visual Information* (W. W. Norton, 2019). A practicing chart designer's field guide to reading — and building — honest charts, structured as a taxonomy of the mechanisms by which charts mislead, each grounded in a real, documented case.

## Core Principle

**"Any chart, no matter how well designed, will mislead us if we don't pay attention to it" — and charts we do pay attention to can still lie in specific, nameable ways.** Cairo's central discipline is treating chart-reading as a skill with a grammar, the same way reading text is a skill with a grammar: you must learn the vocabulary (visual encodings) and syntax (scaffolding) before you can tell whether a chart's *semantics* — the claim it makes about the world — is true.

## Chart Grammar: Scaffolding + Encoding

Before auditing a chart for lies, read it correctly:

- **Scaffolding**: titles, legends, scales, bylines, sources, and the "annotation layer" (short textual notes emphasizing a point). Read this first — it tells you what is being measured and how.
- **Encoding**: the visual property that varies with the data — length/height, position, area, angle, color hue/shade, line width/slope. Most charts combine several at once (a bubble map on a Cartesian grid uses position, area, *and* color shade simultaneously).
- **Mental models**: readers decode a chart by matching it to a stored "mental model" of that chart type (psychologist Stephen Kosslyn's "principle of appropriate knowledge" — effective communication requires that designer and reader share a model of what a given chart type means). A chart that violates the reader's mental model (e.g. a connected scatter plot, which looks like a line chart but isn't) will be misread even by careful readers unless it teaches its own grammar.

## The Five Ways Charts Lie

Cairo's taxonomy (Chapters 2–6), plus a sixth informal category — charts that "pander to our expectations or prejudices," which cuts across the other five:

| # | Lie type | Mechanism | Signature examples in the book |
|---|---|---|---|
| 1 | **Poorly designed** | Broken scales/proportions: mismatched dual axes, 3-D perspective distortion, truncated axes, inconsistent scales within one chart, manipulated aspect ratio, arbitrary color-bin choices on maps | The Planned Parenthood chart shown to Congress (two different vertical scales made abortion counts look coequal with a sharp drop in cancer screenings); the Power Line "only climate chart you need" (0–100°F baseline flattening a highly significant 1.4°F rise) |
| 2 | **Displaying dubious data** | Untrustworthy or undefined sources, self-selected/non-representative samples, unclear definitions of the thing being measured, ecological mismatches between what's measured and what's claimed | The "heavy metal band density by country" map (built on an unverified self-reported directory); Pornhub-traffic-by-state maps (confounded by VPN/IP-geolocation artifacts, not real consumption differences) |
| 3 | **Displaying insufficient data** | Cherry-picking a favorable time window, showing counts when rates are the honest comparison (or vice versa), omitting the denominator, comparing nominal (unadjusted) to real (inflation/population-adjusted) values | The DACA-recipients-who-reoffended statistic quoted as a raw count with no denominator; box-office or salary comparisons across decades without inflation adjustment |
| 4 | **Concealing or confusing uncertainty** | Presenting a point estimate with no margin of error or confidence interval; visual metaphors (like a forecast cone) that readers misinterpret as a hard boundary rather than a probability envelope | Polling margins of error dropped from headline charts; the National Hurricane Center's "cone of uncertainty" — widely misread as "the storm's danger zone" rather than "the range of possible paths of the storm's center," with real damage/danger extending well outside the cone |
| 5 | **Suggesting misleading patterns** | Treating correlation as causation; the ecological fallacy (inferring individual-level facts from group-level data); amalgamation/Simpson's paradox (a trend reverses or vanishes depending on how the data is aggregated); spurious correlations mistaken for causal links; drawing conclusions from two coincident time-series turning points | Cigarette-consumption-vs-life-expectancy scatter plot (confounded by national wealth; reverses to negative at the individual level — Kaplan-Meier survival curves show real smokers die ~7 years earlier); religiosity-vs-happiness charts (confounded by inequality, and reversed by level of aggregation); "Nicolas Cage movies vs. pool drownings" (Tyler Vigen's *Spurious Correlations*) |

### Rules of chart reading (state verbatim when citing — these are the book's own recurring maxims)

- *"A chart shows only what it shows, and nothing else."*
- *"Don't read too much into a chart — particularly if you're reading what you'd like to read."*
- *"Different levels of thinking may require different levels of data aggregation."*
- *"Any chart is a simplification of reality, and it reveals as much as it hides."*
- Before calling a chart a lie, ask: *"Are the patterns or trends on this chart, on their own, sufficient to support the claims the author makes?"*
- A general rule of media literacy: *distrust any publication that doesn't clearly identify or link to its sources.*

See [`references/taxonomy.md`](references/taxonomy.md) for the mechanism-level breakdown of each category, and [`references/case-studies.md`](references/case-studies.md) for the documented cases (2016 election maps, the Nightingale rose diagram, the ACA jobs chart) worth citing by name.

## The Truthfulness Audit

Use this as a scoring checklist when asked to evaluate whether a specific chart is honest — walk through all five, not just the first one that looks suspicious:

| Check | Fails if… |
|---|---|
| **Design** | Scales are truncated, inconsistent within the same chart, distorted by 3-D/perspective effects, or the aspect ratio is chosen to exaggerate/minimize a trend without a stated reason |
| **Data quality** | The source isn't identified, the definition of the measured thing is unclear or contested, or the sample isn't representative of the claim being made |
| **Sufficiency** | The time window, denominator, or comparison set was chosen to flatter one conclusion; counts are shown where rates are the honest comparison (or vice versa); nominal values are compared across time without adjustment |
| **Uncertainty** | A point estimate or forecast is shown with no margin of error, confidence interval, or probabilistic framing, when one exists and is material |
| **Pattern-overclaiming** | The chart's title, annotation, or the way it's shared implies causation from correlation, an individual-level claim from group-level data, or a stable trend from two cherry-picked endpoints |

A chart that passes all five is not automatically *good* — see the **perception** canon for whether its encodings are also accurate, and the **business**/**craft** canons for audience fit and design intent. But a chart that fails any one of the five should not be trusted or shipped as presented.

## Reference Files

- [`references/taxonomy.md`](references/taxonomy.md): full mechanism breakdown for each of the five lie categories, with the specific tricks named in each chapter (truncated axes, log-vs-arithmetic scale choices, map projections, denominators, confidence intervals, the cone of uncertainty, Simpson's paradox, the ecological fallacy)
- [`references/case-studies.md`](references/case-studies.md): the book's own documented cases, citeable by name — the 2016 U.S. election maps, the Planned Parenthood congressional-hearing chart, Florence Nightingale's Crimean War rose diagram, the ACA/jobs chart

## Further Reading

- Cairo, Alberto. *How Charts Lie: Getting Smarter about Visual Information*. New York: W. W. Norton & Company, 2019.
- Cairo, Alberto. *The Truthful Art: Data, Charts, and Maps for Communication* (2016) — the earlier, more comprehensive companion volume on the same honesty-in-visualization theme.
- Monmonier, Mark. *How to Lie with Maps* — cited directly in the book as the cartographic analogue ("all maps lie," because every map projection distorts either shape or area).
- Huff, Darrell. *How to Lie with Statistics* (1954) — cited and partly corrected: Cairo explicitly pushes back on the "all charts must start at zero" rule this book popularized.

## About the Author

**Alberto Cairo** holds the Knight Chair in Visual Journalism at the University of Miami and has spent two decades designing charts and teaching chart design, including work with the National Hurricane Center on redesigning hurricane-forecast graphics. *How Charts Lie* is his second book on visualization honesty, following *The Truthful Art* (2016); his 2023 book *The Art of Insight* is the subject of the companion **craft** canon here.

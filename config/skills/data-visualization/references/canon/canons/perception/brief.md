
# Canon: Perception (Graphical Perception)

> Part of the dataviz canon in the **data-visualization** skill. Router and shared rules: [`../../README.md`](../../README.md). For whether a chart built on these encodings is honestly presented, see the **truth** canon; for fitting an encoding choice to a business audience, see the **business** canon.

Source: William S. Cleveland & Robert McGill, "Graphical Perception: Theory, Experimentation, and Application to the Development of Graphical Methods," *Journal of the American Statistical Association*, Vol. 79, No. 387 (Sept. 1984), pp. 531–554. The single most-cited empirical paper in the field — it gave data visualization its first testable, falsifiable theory of *why* one chart form beats another, rather than a designer's taste.

## Core Principle

**Every chart forces the viewer to perform one or more "elementary perceptual tasks" to decode a quantity — judging a position, a length, an angle, an area — and these tasks are not equally accurate.** Chart design is not a matter of taste once you accept this: a graphical form that uses a more accurate elementary task will produce better judgments than one that uses a less accurate task, given the same underlying data. This reframes graph design as an engineering problem with a testable answer, not an aesthetic one.

## The 10 Elementary Perceptual Tasks, Ranked by Accuracy

Cleveland & McGill identified 10 elementary perceptual tasks (Figure 1 of the paper) and, from a combination of psychophysical theory and two original experiments, ordered them from most to least accurate:

| Rank | Task | Example chart form |
|---|---|---|
| 1 | Position along a common scale | Dot chart, bar chart (values compared against one shared axis) |
| 2 | Position along nonaligned (identical, non-adjacent) scales | Panels of scatterplots or bar charts sharing a scale but not a baseline |
| 3 (tie) | Length, direction, angle | Bar length, line slope, pie-slice angle |
| 4 | Area | Bubble size, pie-slice area, treemap rectangle |
| 5 (tie) | Volume, curvature | 3-D bar/cube charts, curved-line comparisons |
| 6 (tie) | Shading, color saturation | Choropleth/patch maps, heat-map cells |

Three of the ranks (3, 5, 6) are ties — the 1984 experiments didn't have enough evidence to fully separate them, though the authors' order within each tie (length before area before volume; angle before shading) follows from Stevens' power law data on judgment bias.

**The design principle that follows:** construct graphs so the elementary task required is as high in this hierarchy as possible. This is not a stylistic preference — it is the paper's central, falsifiable claim, tested against real subjects and confirmed in both experiments reported below.

## The Experiments

Two experiments (51 usable subjects each) validated the ranking:

- **Position–length experiment.** Subjects judged five graph types built from bar charts (divided and grouped), covering three "position along a common scale" judgments and two "length" judgments. **Position judgments were more accurate than length judgments by a factor of 1.4–2.5** (measured as log₂ absolute error).
- **Position–angle experiment.** Subjects judged pie charts (angle) vs. bar charts (position) built from the same underlying data. **Position judgments were 1.96× as accurate as angle judgments** — a statistically significant difference (95% CI on the log-error difference: 0.79–1.15).

Both experiments also found **systematic bias**, not just noise: length and angle judgments tended to *underestimate* true values in the 25%–70% range, an error pattern independent of and additive to the raw accuracy gap.

### Weber's Law and Stevens' Power Law

Two results from theoretical psychophysics explain *why* the ranking holds:

- **Stevens' power law** (perceived magnitude *p* relates to actual magnitude *a* by *p = ka^α*): for length judgments, α tends to be close to 1 (unbiased); for area judgments, α is reliably less than 1 (areas are systematically underestimated, more so as they get bigger); for volume, the underestimation is worse still. This is why the ranking isn't just "position > length > area" by degree, but by a mechanism: each step down compounds representational distortion, not just noise.
- **Weber's Law** (the just-noticeable difference in a physical quantity is proportional to that quantity, at fixed detection probability): this is why a *framed rectangle* (a bar drawn inside a frame with an explicit scale) is more accurate than a plain bar — the unfilled portion of the frame gives an additional, high-contrast visual cue that a plain bar's filled length alone does not.

## Applying the Hierarchy: Chart Redesigns

The paper doesn't stop at theory — it uses the hierarchy to indict several of the most common chart forms of the era and propose replacements. Position judgments aren't always available (some data structures force a length, area, or shading comparison), but wherever position **can** be substituted, it should be. See [`references/applications.md`](references/applications.md) for the full chart-by-chart treatment:

| Common chart | Elementary task it forces | Cleveland & McGill's replacement |
|---|---|---|
| Pie chart | Angle (and, secondarily, area/arc length) | Dot chart (position) |
| Divided bar chart | Length (comparing segment heights not aligned to a baseline) | Grouped dot chart (position) |
| Curve-difference / divided line chart | Length (vertical distance between two curves) | Plot the difference itself directly on its own Cartesian axis (position) |
| Statistical map with shading/color saturation | Shading (bottom of the hierarchy) | Framed-rectangle chart (position along a scale, embedded per region) |

Their conclusion, stated bluntly: on the "Bar–Circle Debate" (a decades-long argument in *JASA* over whether divided bar charts or pie charts were the superior way to show parts of a whole), **neither should be used — dot charts and grouped dot charts are demonstrably better on both**, because they replace angle/length judgments with position judgments.

## Scope and Limits (state these when citing the paper)

Cleveland & McGill are explicit about the limits of their own claim — cite these alongside the ranking, don't drop them:

- The list of 10 tasks is **not exhaustive** and **not fully independent** — judging angle and direction are "clearly related," and color hue/texture were deliberately excluded because they don't have an unambiguous small-to-large ordering (they're suited to encoding *categories*, not *quantities*).
- Accuracy is **one important criterion**, not the only purpose of a chart. The paper explicitly rejects the idea that "more decimal places" is the goal — a table would win on raw precision. The point of a graph is letting a viewer organize and see patterns in data, and accuracy of elementary judgments is in service of that, not a replacement for it.
- The theory is a **testable, revisable** starting point, not a finished taxonomy — the authors revised their own ordering mid-paper (splitting "position" into a continuum by distance between compared elements) after their first experiment complicated the simple version.

## Quick Diagnostic

When asked to evaluate or defend an encoding choice, work through:

| Question | If the answer reveals a lower-ranked task | Action |
|---|---|---|
| What elementary task does this chart force the viewer to perform? | Angle, area, volume, or shading when the underlying comparison is a plain magnitude | Consider whether a position- or length-based form (dot chart, bar chart, framed rectangle) exists for this data structure |
| Could this be redrawn as a dot chart? | Often yes, for parts-of-a-whole or divided-bar data | Redraw and compare directly — the paper's own method for validating a redesign |
| Is a statistical map using shading/color saturation to encode a real (not categorical) variable? | Shading is bottom of the hierarchy | Consider a framed-rectangle chart or another position-based per-region encoding |
| Is the "3-D" or "volume" effect adding information, or just adding volume/curvature judgments? | If it's not adding a real third variable, it's a pure accuracy cost | Flatten to 2-D; if a third variable is genuinely needed, prefer size/position (e.g. a triple scatterplot) over volume |

## Reference Files

- [`references/applications.md`](references/applications.md): the full chart-by-chart redesign logic — dot charts, grouped dot charts, framed-rectangle charts, curve-difference charts — with the reasoning Cleveland & McGill give for each

## Further Reading

- Cleveland, William S., and Robert McGill. ["Graphical Perception: Theory, Experimentation, and Application to the Development of Graphical Methods."](https://doi.org/10.2307/2288400) *Journal of the American Statistical Association* 79, no. 387 (1984): 531–554.
- Cleveland, William S. *The Elements of Graphing Data* (1985) and *Visualizing Data* (1993) extend this same experimental program to a full graphical design system.

## About the Source

**William S. Cleveland** and **Robert McGill** were statisticians at AT&T Bell Laboratories. This paper (and its 1985/1987 experimental follow-ups) founded the empirical, psychophysics-grounded study of graphical perception that underlies the "position and length over area and color" convention now standard in modern charting libraries and grammar-of-graphics systems.

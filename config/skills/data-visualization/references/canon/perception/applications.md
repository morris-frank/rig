# Reference: Chart-by-Chart Applications (Cleveland & McGill)

> Part of the **perception** canon: [`../perception.md`](../perception.md).

Section 5 of the 1984 paper ("Applying the Theory to Analyze and Redesign Several Much-Used Graph Forms") walks through specific, then-ubiquitous chart types and shows what elementary task each one forces — then proposes a replacement built from a higher-ranked task. This is the paper's proof-of-concept for its own theory: redesign, then re-test.

## Pie charts → dot charts

A pie chart's primary elementary task is **judging angle** (with area and arc length as secondary, correlated cues). The paper's own example: given a pie chart of five categories, "the answer is not easy to find" when asked to order the five slices from smallest to largest. Redrawn as a dot chart (position along a common scale), the ordering becomes immediate.

This resolves what Cleveland & McGill call the **"Bar–Circle Debate"** — a controversy running through *JASA* from 1926–1927 (Eells; Croxton; Croxton & Stryker; von Huhn) over whether pie charts or divided bar charts better show parts of a whole. Their verdict: the contest "appears to have ended in a draw" because **neither is good — a dot chart is demonstrably better than both**, since it replaces the angle judgment (pie) or misaligned-length judgment (divided bar) with a position judgment.

## Divided bar charts → grouped dot charts

In a divided bar chart, only the bottom segment and the grand total of each bar can be compared by position along the shared baseline; every other segment-to-segment comparison requires judging **length** between two non-aligned edges — hard, and demonstrably inaccurate per the position–length experiment.

The replacement is a **grouped dot chart**: for each category (A, B, C…), plot the group total and each item's value as a separate row, all measured by position along one shared scale. The paper's own before/after example (five ordered items within three groups) shows the ordering within a category — invisible in the divided bar chart — becomes immediately legible once every value shares a position axis.

## Curve-difference / divided line charts → direct difference plots

A curve-difference chart (two lines drawn on the same axes, with the *gap between them* being the quantity of interest — e.g. Playfair's original 1786 exports/imports chart, or any "aggregate" stacked-line chart) forces the viewer to **judge length as a vertical distance between two curves that are also changing**. Cleveland & McGill demonstrate with nine re-derived panels of a curve-difference chart that "it is almost impossible to get even a rough idea of the behavior of the differences of the curves" — because the eye/brain tends to judge minimum distance between the curves at each point rather than true vertical difference, and gets misled by the curves' own trajectories.

**The fix generalizes directly:** if the difference between two series is the thing you want a reader to see, compute and plot the difference itself on its own Cartesian axis — position along a common scale — rather than asking the reader to infer it visually from two overlaid curves. The same logic applies to the "aggregate line chart" (plotting A, A+B, A+B+C, A+B+C+D as four stacked curves over time): only the bottom curve (A) and the top curve (the grand total) are position-comparable; B, C, and D individually require length judgments between shifting curves. Plot each series directly instead.

## Statistical maps with shading → framed-rectangle charts

A choropleth ("patch") map encodes a variable via shading density or color saturation per region — **the lowest-ranked elementary task**, shading/color saturation. Cleveland & McGill identify two compounding problems beyond low ranking:

1. **Area confounds the encoding.** The total visual "ink" for a region is actually `(value) × (area)`, so a large, sparsely-populated region can visually dominate a small, densely-populated one with a genuinely higher value — Texas looks imposing and Rhode Island is hard to see, independent of the murder-rate data both are meant to encode.
2. **Perceptual clustering artifacts.** Shading differences aren't perceived uniformly across the scale — the eye is more sensitive to differences at the high end than the low end of a shading gradient, so regions cluster into apparent "groups" that are an artifact of the shading scheme, not the underlying data. States can look like they cluster together for reasons unrelated to their actual similarity.

Their replacement: the **framed-rectangle chart** — draw a small framed bar (a scale with one filled position, essentially a miniature bar-in-a-box) inside each region. This moves the elementary task from shading (rank 6) to position-along-nonaligned-scales (rank 2), and — via **Weber's Law** — the frame itself (showing the unfilled remainder, not just the filled bar) gives an extra high-contrast visual cue that increases judgment accuracy further still.

## General data-analysis extensions

Section 5.4 briefly extends the same logic beyond presentation charts to data-analysis tools already in use by statisticians at the time (worth citing if a user is building diagnostic/EDA graphics, not just presentation graphics):

- **Triple scatterplots** (two Cartesian axes plus a third variable encoded by circle area) — Cleveland & McGill note this forces an area judgment for the third variable and suggest **line length** (as in a framed-rectangle-style third encoding) would be more accurate, though they had not yet tested it directly.
- **Hanging rootograms and slope-based normal probability plots** (Tukey) — cited approvingly as prior, independent applications of the same principle: Tukey's modification of the normal probability plot converts a **direction/slope judgment** (is this line straight?) into a **position judgment** (do these points sit on a common baseline?) by plotting slopes against the median rather than raw values against a fitted line.
- **Symbols for multidimensional data** (Chernoff faces, glyphs, profiles) — flagged as a *cautionary* case: decoding a face-glyph requires five separate elementary tasks at once (position along nonaligned scales, length, direction, area, curvature), so while such symbols can show that multivariate points differ, they are poor tools for actually reading off the values of the underlying variables.

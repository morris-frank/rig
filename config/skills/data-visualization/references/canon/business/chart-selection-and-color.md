# Reference: Chart Selection and Color as a Functional Tool (Camões, Data at Work)

> Part of the **business** canon: [`../business.md`](../business.md).

## Task-Based Chart Classification, in Full

Camões's Chapter 6 ("Data Discovery, Analysis, and Communication") classifies analytical questions into six categories; Chapters 8–13 each correspond to exactly one category, giving the book's own structure as direct evidence for the mapping. His own summary: **"Order, composition, and distribution questions are typical of an early stage in the analysis. Evolution and, especially, relationship and profiling suggest a search for shapes in the data that already have implicit prior knowledge."**

| Category | Chapter | Diagnostic question | Chart families covered |
|---|---|---|---|
| **Order** | 8, "A Sense of Order" | How do these items rank? | Bar charts (with explicit guidance on ordering, breaking scales, and the population-pyramid special case), dot plots, slope charts, strip plots, speedometers, bullet charts, alert indicators |
| **Composition** | 9, "Parts of a Whole" | How do the parts relate to the whole? | Pie charts (critiqued at length — see below), donut charts, sunburst charts and treemaps (true hierarchical alternatives), stacked bar charts, Pareto charts |
| **Distribution** | 10, "Scattered Data" | How are the values spread, and where do outliers sit? | Box-and-whisker plots (with z-scores), histograms (bin number/width tradeoffs), cumulative frequency distributions |
| **Evolution (change over time)** | 11, "Change Over Time" | How does this value move over time? | Line charts (scale and aspect-ratio choices), connected scatter plots, step charts (for sudden/discrete changes), cycle plots (for seasonality), sparklines, animation |
| **Relationship** | 12, "Relationships" | How do two or more variables covary? | Scatter plots (design, clustering, multiple series/subsets, profiles), bubble charts, curve fitting |
| **Profiling** | 13, "Profiling" | How do many items compare across many dimensions at once? | Panel charts, bar charts with multiple series, horizon charts, reorderable matrices, small multiples |

**Camões's critique of pie and donut charts** (Chapter 9) is worth stating directly when a stakeholder defaults to one: they force an **angle** judgment (bottom of Cleveland & McGill's accuracy hierarchy — see the **perception** canon), degrade further as slice count rises, and become nearly unusable for comparing across *multiple* pies side by side. His "damage control" section acknowledges organizational reality — sometimes a pie chart is what a stakeholder has already committed to — and gives harm-reduction guidance (fewer slices, ordered by size, direct labeling) rather than a hard refusal, which is itself a business-context lesson distinct from a purist "never use pie charts" stance.

## Chapter 7 — Selecting a Chart: Audience and Sharing Constraints

Beyond the task classification, Camões adds two business-specific filters absent from purely perceptual frameworks:

- **Audience profile.** The same task-appropriate chart may need different levels of explanatory scaffolding, annotation, and simplification depending on whether the audience is analytically sophisticated or not — a distinct concern from *which chart family fits the task*.
- **Sharing medium.** A chart designed for a large screen/projector, a smartphone or vertical display, a static PDF, a live Excel file, or an online-shared dashboard each impose different constraints (interactivity availability, minimum readable text size, whether a reader can hover/filter) that should shape the design before it's finalized, not be discovered after distribution.

## Color as a Functional Tool (Chapter 15)

Camões's central discipline on color, worth stating whenever a request is really "what color should this be": **color in a business chart should be chosen by the functional task it needs to perform, not by aesthetic preference or brand palette alone.** He names six functional tasks color can be assigned:

| Function | What it does | Typical use |
|---|---|---|
| **Categorize** | Distinguishes unordered groups from one another | Different product lines, different regions, no implied ranking |
| **Group** | Signals that several categories belong to one higher-level cluster | Sub-categories nested under a shared parent |
| **Emphasize** | Pulls one series or data point out from the rest | The "Primary" tier of the salience-staging method (see below) |
| **Sequence** | Encodes an ordered, usually continuous, quantity | A single-hue gradient from light to dark for a magnitude |
| **Diverge** | Encodes a quantity with a meaningful midpoint (zero, target, average) | Two-hue gradients meeting at a neutral midpoint — above/below target, positive/negative |
| **Alert** | Flags a value that has crossed a meaningful threshold | Red/amber/green-style status indicators |

Treating these as six distinct jobs — rather than "pick colors that look nice together" — is Camões's throughline: a color scheme that does one job well (say, a strong sequential gradient) is very often wrong for a different job (categorizing unordered groups), because the *reader* will unconsciously try to interpret gray-to-black shading as an ordered magnitude even where none is intended.

## Salience Staging: Primary / Significant Others / Everyone Else

Introduced in Chapter 6 as a method for deciding what to make salient in a chart with many series, and directly grounded in the pre-attentive-processing material in [`perception-foundations.md`](perception-foundations.md):

- **Primary** — the one entity that requires the reader's permanent attention (e.g. "our company," "this year," "the rep being reviewed").
- **Significant others** — major competitors, complementary categories, or explicit reference points the primary entity should be judged against.
- **Everyone else** — the remaining series, kept visible for context but deliberately muted so they don't compete for attention or force the chart to grow to accommodate individually-legible treatment for every series.

## Reason, Emotion, and the WITFM Framework (Chapter 6)

Camões's five audience-attention "hooks," useful as a diagnostic when a chart isn't landing with its intended audience:

1. **WITFM ("What's In There For Me")** — relevance is personal and self-evident to the reader.
2. **The data have it all** — the finding is so striking that minimal design effort is required.
3. **Reason and emotion** — an emotional entry point earns attention; the underlying visuals stay clean and honest.
4. **Reason is the only reason** — a captive, professionally-obligated audience; reward the obligation with real clarity rather than assuming attention is free.
5. **Clown nose** *(anti-pattern)* — vivid color and motion substituting for an actual message.

Cross-reference the **truth** canon when hook #3 is in play: an emotional hook may legitimately earn a first look, but it cannot be used to imply a causal or comparative claim the underlying data doesn't support.

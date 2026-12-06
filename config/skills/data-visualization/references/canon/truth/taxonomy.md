# Reference: The Taxonomy of Chart Lies (Cairo)

> Part of the **truth** canon: [`../truth.md`](../truth.md).

## Chapter 1 — How Charts Work (the grammar you need before auditing)

Cairo traces chart grammar back to William Playfair's 1786 *Commercial and Political Atlas*, the first systematic use of line and bar charts, built explicitly on cartographic principles (a quantity substituted for longitude/latitude). The core encodings, in the order Cairo introduces them: **length/height**, **position**, **area**, **angle**, **color hue/shade**, **width/thickness**, **slope**. A single chart routinely stacks several — a bubble map uses position (lat/long), area (bubble size), and color shade (a third variable) at once.

Two reader-side tools Cairo teaches for decoding dense charts: superimpose imaginary quadrants over a scatter plot to read the dominant relationship, and trace an imaginary trend line through a bubble cloud. He also states a rule that generalizes past any one chart: **"correlation doesn't equal causation"** is a first clue toward — not proof of — a causal link, and a chart's job is to raise good questions, not settle them alone.

## Chapter 2 — Charts That Lie by Being Poorly Designed

- **Mismatched/dual axes.** The Planned Parenthood chart shown to Congress by Rep. Jason Chaffetz plotted cancer-screening counts and abortion counts on *different* vertical scales, visually implying they crossed when the real percentage change in abortions (290,000 → 328,000) was minor compared to the scale of the screening decline (2M → 1M).
- **3-D perspective effects.** Tilting a bar, pie, or line chart into a fake third dimension **always exaggerates or minimizes** the compared quantities depending on viewing angle — "the scourges of the chart world." If a designer has to annotate every value in text to compensate, the 3-D effect has already defeated the chart's purpose.
- **Truncated axes.** The Obama White House's 2015 graduation-rate tweet truncated *both* axes (Y not starting at 0% for a height-encoded bar; X starting in 2007–08, hiding a longer upward trend that predated the administration).
- **Inconsistent scales within one chart.** A 2014 chart from the Spanish city of Alcorcón spliced yearly data (one mayor's term) against monthly data (the next mayor's term) on the same axis, making a modest recovery look like a mirror-image miracle.
- **Aspect ratio manipulation.** Cairo's own worked example: a life-expectancy bar chart (53→72 years, a real 35% rise) looks flat if forced to start at zero in a short, wide frame. His resolution: **the choice of baseline and aspect ratio is not a fixed rule ("always start at zero") but a judgment tied to the nature of the data** — a bar chart (height encoding) should usually start at zero; a line chart (position/slope encoding) can reasonably start elsewhere if the data has no meaningful zero (temperature) or the change itself is the point.
- **Logarithmic vs. arithmetic scales.** Not inherently dishonest — a log scale is the right choice when the *rate* of change (exponential growth, Richter-scale-style comparisons) is the actual claim being made; an arithmetic scale is the right choice when raw magnitude comparisons are the claim. Cairo's rule: **judge the scale by the chart's stated purpose**, not by a blanket "logs are tricky" heuristic.
- **Map projections.** Citing cartographer Mark Monmonier's *How to Lie with Maps*: "all maps lie" because every projection (Mercator, Lambert, Robinson) trades off shape accuracy against area accuracy against aesthetic balance. This is an unavoidable "white lie" of representation, not a deception — but a **color-bin choice** on a choropleth map (e.g. putting half of all U.S. counties into one "high poverty" bin to manufacture alarm) is a genuine, avoidable distortion.

## Chapter 3 — Charts That Lie by Displaying Dubious Data

"Garbage in, garbage out." Before trusting a chart's design, question its source:

- **Undefined or contested terms.** A map of "heavy metal band density by country" is only as good as the definition of "metal" used by its source (the Encyclopaedia Metallum).
- **Sampling and geolocation artifacts.** Pornhub-traffic-by-U.S.-state maps confound real regional consumption with IP-geolocation quirks (VPN use, imprecise location resolution) — the data measures something adjacent to, not identical with, the claim.
- **Representativeness.** A random sample's average will approximate the population average (this is what "margin of error" formalizes) — but only if the sampling was actually random and rigorous. A red flag: **any chart or publication that doesn't identify its data source.**

## Chapter 4 — Charts That Lie by Displaying Insufficient Data

- **Cherry-picked time windows.** Choosing only two endpoints (2006 and 2013) from a longer series can manufacture a trend that a full year-by-year view (which showed two intervening peaks) contradicts.
- **Counts vs. rates.** A count "2,139 DACA recipients had their status revoked for misconduct" sounds alarming until divided by the true denominator (roughly 800,000), yielding a rate of 0.3%, or 3 per 1,000 — the honest comparison for the claim actually being made.
- **Nominal vs. real (adjusted) values.** Comparing box-office revenue, salaries, or prices across years without adjusting for inflation manufactures a trend that adjustment erases or reverses.
- **Omitted denominators generally.** Citing Judea Pearl's *The Book of Why*: a raw count ("more children died after the vaccine") is meaningless without the base rates on both sides of the comparison; the honest chart needs the denominators, not just the numerators.

## Chapter 5 — Charts That Lie by Concealing or Confusing Uncertainty

- **Margin of error and confidence interval/level.** A poll reporting "45% ± 3 at 95% confidence" means: if the same rigorous method were run repeatedly, 95% of the resulting intervals would contain the true value — not "we are 95% sure it's exactly 45%." Charts that drop the margin-of-error band when one exists and is material are concealing real uncertainty.
- **The cone of uncertainty (NHC hurricane forecasts).** The cone shows the probable path of the **storm's center**, not the storm's size or danger zone — hazardous conditions routinely extend well outside the cone's boundary, and Cairo documents journalists and residents alike misreading "outside the cone" as "safe." His fix, informed by his own research collaboration with the National Hurricane Center: pair the cone with "key messages" graphics that show wind/surge risk directly, rather than relying on the cone alone.

## Chapter 6 — Charts That Lie by Suggesting Misleading Patterns

- **Correlation vs. causation.** A country-level scatter plot showing cigarette consumption positively associated with life expectancy does not mean smoking extends life — national wealth is a confounder (wealthier countries both smoke more and live longer, on average, at the country level examined).
- **The ecological fallacy.** Inferring an individual-level fact from a group-level statistic — "countries that smoke more live longer" does not license "I, an individual smoker, will live longer."
- **Amalgamation paradoxes (Simpson's paradox).** Disaggregating the same smoking/life-expectancy data by income group, then by region, then down toward the individual level, causes the positive association to weaken and eventually **reverse to negative** — confirmed at the individual level by Kaplan-Meier survival curves showing smokers dying roughly seven years earlier on average. The same reversal-by-aggregation-level appears in Cairo's religiosity-vs-happiness example (weakly negative at the country level, explained by inequality as a confounder per Frederick Solt's research, and reversed at the individual level in unstable/unequal societies).
- **Spurious correlation.** Tyler Vigen's *Spurious Correlations* (Nicolas Cage film appearances vs. pool drownings): the covariation is real; the implied causal story is not. Cairo's reframe: call these "spurious *causations*," since the data itself isn't fake — only the interpretive leap is.
- **Coincident timing ≠ causation.** Two time series that both bend at roughly the same date (e.g. the ACA's signing and a jobs-market recovery) invite a causal story that the chart alone cannot support — ask what else happened around that date (Cairo's example: the 2009 stimulus package) before crediting either event.

# The chart vocabulary

The forms the Soilytix system has actually settled, read off the Figma `Graphs`
board (both exports are in this folder — look at them). It is a **narrow,
deliberate set**. Narrowness is the point: a reader who has seen five Soilytix
figures should recognise the sixth.

Pick by the question the figure answers. If none of these fits, say so and name
what you would need — an unsanctioned form is a decision for a person.

## The set

| Form | Answers | Treatment |
|---|---|---|
| **Dense bar histogram** | how does one quantity accumulate over many intervals | thin neutral `#A5A9A7` bars, 1–2 px gap, **one** bar in Lime for the highlighted interval with a pill annotation above it; big mono total top-left; right-hand axis only |
| **Smoothed line + prior period** | is this measure moving, versus when | Lime 2 px monotone line, dashed neutral line for the prior period, one Obsidian tooltip pill on the point being claimed; axis labels below, value axis right |
| **Area with gradient** | the same, when magnitude matters more than the exact value | Lime line over a Lime wash fading to transparent at the baseline; never two overlapping filled areas — the second series becomes a line |
| **Multi-series area (subject vs comparison)** | how does the plot compare with the field | Lime subject and Gold comparison, both washes fading out, an Obsidian line for the third/trend series, legend as dots below |
| **Pill bar + trend overlay** | per-period values with the trend across them | full-height Lime pill bars (`--radius-pill`), Obsidian 1.5 px trend line crossing them, one annotation pill on the claimed period, mono count below |
| **Lollipop / vertical range** | discrete events or per-period spread | Obsidian stem with a dot cap, a Lime stem beside it for the subject, dashed neutral guide line for the trend, one annotation pill |
| **Scatter with confidence** | do individual samples support the reading | filled Lime dots for high-confidence samples, hollow neutral dots for standard, Obsidian line for the fitted trend, legend naming all three; hover tooltip gives plot, sample ID, time, confidence |
| **Progress ring** | one bounded score, with its distribution | Lime arc on a neutral track, mono value centred; the ticked variant renders the track as discrete ticks; pair it with a small histogram beneath showing where this value sits |
| **Half gauge with marker** | one value against an expected range | Lime wash under the arc, Obsidian arc, a Lime dot marker at the value, mono value and `avg.` label below, *n* bottom-right |
| **Benchmark gauge** | where does this rank against a reference set | the one sanctioned red→amber→green arc (`#D23628` / `#E59D2A` / `#779E29`), Obsidian needle, banded legend below, mono percentile; **must** name the reference set and what it was matched on |
| **Radar** | a multi-axis profile, subject vs comparison | Lime subject polygon over its wash, Gold comparison polygon over its wash, neutral spokes and rings, axis names outside, legend as dots below; **six axes maximum** |
| **Polar / rose** | the same profile when per-axis magnitude is the claim | Lime wedges with mono values inside, the extreme wedge in Obsidian, dotted neutral rings |
| **Micro area cells + event table** | recent status per item, then the detail | small gradient area cells with the value labelled above and a dark cap line, over a hairline table; status carried by a subtle functional tag per row |
| **Stat tile** | one number that is the whole point | big Inter/mono value, mono unit at half size in `--color-muted`, `--text-label-md` eyebrow above, optional sparkline below; no axis, no box in editorial use |

## Choosing

- **Comparison of a few values** → pill bars or lollipop, not a pie. There is no
  pie in the system and adding one is a decision for a person.
- **Change over time** → smoothed line; add the dashed prior period rather than a
  second solid series.
- **Part-to-whole** → progress ring for one share; for several, small multiples of
  rings or a stacked *bar* in register A, never a donut split into categories
  (there is no pie or donut in the system).
- **Distribution** → dense bar histogram, or a scatter if individual samples are
  the evidence. Show the samples wherever *n* is small enough to show them; a
  soil figure with *n* = 12 should look like twelve things.
- **Profile across measures** → radar for shape, polar for magnitude. Both cap at
  six axes; beyond that use a dot chart of the measures, ranked.
- **Rank against a reference** → benchmark gauge, and the reference set is named or
  the figure does not ship.
- **Three or more distinguishable series** → first try to reduce to subject,
  comparison, and context (usually by faceting into small multiples, which is the
  right answer more often than it looks). If the peers are genuinely categorical,
  give them register A in its order (see `palette.md`). Beyond six series, facet
  or flag it.

## Annotation and interaction, as the board does it

- **One annotation per figure.** An Obsidian pill (white on dark) with an arrow or
  `%` glyph and a mono value, placed on the one point the title is about.
- **Direct labels beat legends.** Use a legend only when marks overlap; then it is
  a row of dots with 12 px Inter labels, below the plot, left-aligned.
- **Tooltips** carry detail, never the claim: plot, sample ID, timestamp,
  confidence. Obsidian fill, white text, mono for the values, appearing in
  `--duration-instant`.
- **Tabs for range** (`All / Last Week / Last Month`, `1D / 7D / 1M`,
  `2026 / 2025 / 2024`) sit above the plot as a text row with an Obsidian
  underline on the active one. They are the sanctioned range control — not a
  dropdown, not a date picker.
- **The count belongs bottom-left**: mono value, Inter `samples` / `plots` /
  `verifying samples` beside it. That line is the *n* the invariants require.

## The soil domain, specifically

- Microbiome abundances are compositional. Label them *relative*, and do not put
  two relative abundances on one unconstrained axis as if they moved
  independently.
- Depth, season, and protocol are confounders. A figure comparing across any of
  them says so in the subtitle, or does not compare.
- Confidence is a first-class channel here, not a footnote: the scatter, the ring,
  and the `Confidence · Verified` label all exist because a Soilytix reader asks
  "how sure" before "how much". Carry it.
- A benchmark is a claim about a reference population. Name it, name the matching
  criteria, and give its *n*.

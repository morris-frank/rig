#import "../assets/soilytix-document.typ": *

#show: soilytix-document.with(
  eyebrow: "Soilytix · Trial Report",
  title: [Inoculant response, spring wheat trial],
  subtitle: "A benchmark of microbiome shift and yield response across four treatment blocks.",
  meta: (
    ("Project", "Vlaanderen spring wheat 2026"),
    ("Prepared by", "Dr. Lena Moreau · Soilytix"),
    ("Date", "12 July 2026"),
    ("Version", "1.0.0"),
  ),
  footer-context: "Trial report v1.0.0",
)

= Project overview

#lead[Four treatment blocks were sampled before and after inoculant
application to benchmark microbiome shift against the untreated control.]

Body text uses Inter at 11 pt with comfortable line height. Bold is
reserved for *labels and small metrics*. Inline code such as
`sample_id: SX-2026-0521-A4-P3` and code blocks use IBM Plex Mono;
everything else stays in Inter.

== Sampling design

Use sentence case for helper text. Lead with the action when describing
methodology, and keep sentences short.

- Primary samples taken on a 30 m grid across each block.
- Pools composed of five primary samples each.
- Analyses: Metabarcoding · Soil Biology · Physics · Chemistry.

=== Methodology note

Heading 3 functions as a small all-caps eyebrow inside a section, for
short asides that interrupt the body.

```
sample_id: SX-2026-0521-A4-P3
run: 16S-ITS-2026-05
```
#dimmed[Mono captions sit under code blocks to explain what the reader is looking at.]

= Findings

#callout[Block B shows a 19% increase in mint-scale microbiome diversity
relative to the untreated control, consistent across all four pools.]

Supporting paragraphs sit underneath the callout. If a finding has more
than three component points, use a numbered list rather than running
them together.

+ First component of the finding, stated as one sentence.
+ Second component, with units and a comparison value where relevant.
+ Third component: the implication for the sampling project.

#warning[This is a benchmark comparison against a single control block,
not a controlled multi-season trial. Treat the diversity shift as
evidence toward an effect, not proof of causality.]

#note[Retro-analysis of the archived DNA extracts is possible for up to
ten years from the original sampling date, using a fresh enzyme batch.]

== Technical specifications

#spec-grid(columns: 3, cells: (
  (label: "Sample storage", value: [Soil −20 °C · DNA −20 °C · RNA −80 °C]),
  (label: "Retro-analysis", value: [Possible after 10 years from archived soil or DNA, with a fresh enzyme batch.]),
  (label: "Quote validity", value: [Indicative prices on this page are valid until 31 December 2026.]),
  (label: "For question 01", value: [Read the difference between fields: profile the microbiome and correlate against yield.], span: 2),
  (label: "For question 02", value: [Validate inoculants on your own soil: sample before and after, measure establishment and microbiome shift.]),
))

== Benchmark summary

#data-table(
  header: ("Block", "Treatment", "Diversity Δ", "Yield Δ"),
  rows: (
    ([A], [Control], [—], [—]),
    ([B], [Inoculant], [+19%], [+6%]),
    ([C], [Inoculant + N], [+22%], [+9%]),
    ([D], [N only], [+3%], [+4%]),
  ),
)

= Recommendations

Recommendations are written as second-person actions.

- Re-sample the eastern boundary of Block C at the next interval.
- Investigate the elevated establishment variance in Pool D-P7 before the
  next intervention.
- Reuse the current sampling strategy for the spring 2027 cycle.

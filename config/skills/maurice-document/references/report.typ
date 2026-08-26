#import "@local/maurice-document:0.1.0": *

#show: maurice-document.with(
  eyebrow: "Design note",
  title: [A personal document system],
  subtitle: [Warm editorial restraint, encoded once and reused.],
  meta: (("Author", "Maurice Frank"), ("Date", "26 August 2026")),
  footer-context: [Example · v0.1],
)

#summary[
  The system turns the existing alpine palette and long-form typographic preferences into a practical Typst template.
]

= The throughline

#lead[Documents should feel composed, not decorated.]

Linen replaces clinical white. Charcoal replaces black. A single terracotta rule carries emphasis while generous space does most of the structural work.

#callout[Use accent as punctuation. If every element calls for attention, the hierarchy has failed.]

== Operating rules

- Use Serif for sustained reading and Sans for hierarchy.
- Keep headings regular-weight; scale and space carry importance.
- Prefer a compact title block. Reserve a cover for genuinely long work.

#warning[Do not introduce cool gray, pure black, heavy shadow, gradients, or several competing accents.]

== Decision register

#data-table(
  header: ([Decision], [Status], [Reason]),
  rows: (
    ([Linen page], [Ratified], [Warm, paper-like default]),
    ([Terracotta accent], [Ratified], [One clear visual signal]),
    ([Dedicated cover], [Conditional], [Long-form only]),
  ),
  columns: (1.2fr, 0.8fr, 2fr),
)

#conclusion[The Typst package is the canonical print implementation. `DESIGN.md` remains the cross-medium contract.]

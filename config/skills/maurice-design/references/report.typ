#import "@local/maurice-document:0.1.0": *

#show: maurice-document.with(
  eyebrow: "Design note",
  title: [A personal document system],
  subtitle: [The site's Swiss-minimal language, encoded once for print.],
  meta: (("Author", "Maurice Frank"), ("Date", "19 November 2026")),
  footer-context: [Example · v0.1],
)

#summary[
  The template follows maurice-frank.com: white page, near-black ink, hairline rules and Atkinson Hyperlegible Next throughout.
]

= The throughline

#lead[Structure comes from alignment and rules, not colour.]

Each section opens with a bold title and a rule running to the margin, as on the site. Greys carry hierarchy; slate is the only chroma and stays near-black. One word may be set by #hand[hand].

#callout[If an element needs colour to be noticed, the hierarchy has failed.]

== Operating rules

- Atkinson Hyperlegible Next for body, headings and labels; no serif.
- Bold, tightly tracked headings; uppercase labels in muted grey.
- Compact title block by default; a cover only for genuinely long work.

#warning[Do not reintroduce terracotta, linen, Libertinus, coloured links or decorative fills.]

== Decision register

#data-table(
  header: ([Decision], [Status], [Reason]),
  rows: (
    ([White page], [Ratified], [Matches the site's light appearance]),
    ([Slate as only chroma], [Ratified], [The site's single non-neutral token]),
    ([Dedicated cover], [Conditional], [Long-form only]),
  ),
  columns: (1.2fr, 0.8fr, 2fr),
)

```sh
typst compile --package-path packages report.typ report.pdf
```

#conclusion[maurice-frank.com is the master; `DESIGN.md` and this package follow it.]

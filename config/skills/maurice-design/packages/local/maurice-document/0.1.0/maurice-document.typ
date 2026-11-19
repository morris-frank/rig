// Maurice Frank — personal Typst document system.
// Print implementation of DESIGN.md, which follows maurice-frank.com:
// Swiss minimal, white page, near-black ink, hairlines, Atkinson Hyperlegible Next.

#let white = rgb("#FFFFFF")
#let subtle = rgb("#F8F9FA")
#let hover = rgb("#F1F3F5")
#let hairline = rgb("#E5E7EB")
#let medium = rgb("#D1D5DB")
#let muted = rgb("#767676")
#let secondary = rgb("#4A4A4A")
#let ink = rgb("#111111")
#let slate = rgb("#1F2A25")

#let body-font = ("Atkinson Hyperlegible Next", "Helvetica Neue", "Arial")
#let heading-font = body-font
#let mono-font = ("AtkynsonMono NF", "IBM Plex Mono", "Menlo")
#let hand-font = ("Rock Salt",)

#let label-text(body, fill: muted) = text(font: heading-font, size: 7pt, weight: 600, tracking: 0.08em, fill: fill, upper(body))
#let dimmed(body) = text(fill: muted, size: 8.5pt, body)
#let hand(body) = text(font: hand-font, size: 0.9em, body)
#let lead(body) = block[#set par(leading: 5pt); #set text(size: 11.5pt, tracking: -0.01em, fill: ink); #body]

#let meta-line(label, value) = block(spacing: 4pt)[
  #label-text(label)
  #h(0.5em)
  #text(size: 9pt, fill: secondary, value)
]

#let aside(body, fill: subtle, stroke: hairline, edge: none, ink: ink, title: none) = block(
  width: 100%,
  inset: (x: 12pt, y: 10pt),
  fill: fill,
  stroke: if edge == none { 0.5pt + stroke } else { (left: 1.5pt + edge, rest: 0.5pt + stroke) },
  radius: 3pt,
  breakable: true,
)[
  #if title != none {
    label-text(title, fill: ink)
    v(4pt)
  }
  #set text(fill: ink)
  #body
]

#let summary(title: "Summary", body) = aside(title: title, edge: ink, body)
#let conclusion(title: "Conclusion", body) = summary(title: title, body)
#let callout(body) = aside(edge: ink)[#set text(weight: 500); #body]
#let note(body) = aside(ink: secondary, body)
#let warning(body) = aside(edge: slate, title: "Attention", body)
#let accent-note(body) = block(
  width: 100%, inset: (x: 14pt, y: 12pt), stroke: (top: 1pt + ink, bottom: 1pt + ink),
)[#set text(size: 11.5pt, weight: 700, tracking: -0.01em, fill: ink); #body]

#let data-table(header: (), rows: (), columns: auto) = table(
  columns: columns,
  inset: (x: 6pt, y: 6pt),
  stroke: (x, y) => if y == 0 { (bottom: 0.75pt + ink) } else { (bottom: 0.5pt + hairline) },
  align: (x, y) => if y == 0 { left + horizon } else { left + top },
  table.header(..header.map(cell => label-text(cell))),
  ..rows.flatten(),
)

#let spec-grid(columns: 2, cells: ()) = grid(
  columns: (1fr,) * columns,
  gutter: 8pt,
  ..cells.map(cell => block(width: 100%, inset: 12pt, fill: white, stroke: 0.5pt + hairline, radius: 3pt, cell)),
)

#let maurice-document(
  title: [Untitled],
  subtitle: none,
  eyebrow: "Document",
  meta: (),
  cover: false,
  header: true,
  footer-context: none,
  body,
) = {
  set page(
    paper: "a4",
    margin: (inside: 28mm, outside: 24mm, top: 26mm, bottom: 24mm),
    fill: white,
    header: if header { context if counter(page).get().first() > 1 {
      align(right, text(font: heading-font, size: 7.5pt, fill: muted, title))
      v(3pt)
      line(length: 100%, stroke: 0.5pt + hairline)
    } },
    footer: context {
      line(length: 100%, stroke: 0.5pt + hairline)
      v(4pt)
      grid(
        columns: (1fr, auto, 1fr),
        label-text[Maurice Frank],
        text(font: heading-font, size: 7pt, fill: muted, str(counter(page).get().first())),
        align(right, text(font: heading-font, size: 7pt, fill: muted, if footer-context == none { [] } else { footer-context })),
      )
    },
  )
  set text(font: body-font, size: 10pt, fill: ink, lang: "en")
  set par(justify: false, leading: 6pt, spacing: 9pt)
  set list(marker: [#text(fill: muted)[–]], indent: 0.4em, body-indent: 0.6em, spacing: 4pt)
  set enum(indent: 0.4em, body-indent: 0.6em, spacing: 4pt)
  show link: it => underline(stroke: 0.4pt, offset: 2.5pt, it)
  show raw: set text(font: mono-font, size: 8.5pt)
  show raw.where(block: true): it => block(width: 100%, inset: 10pt, fill: subtle, stroke: 0.5pt + hairline, radius: 3pt, it)
  show heading: it => {
    set block(above: if it.level == 1 { 26pt } else { 16pt }, below: 9pt, breakable: false)
    set text(font: heading-font, fill: ink, weight: 700)
    if it.level == 1 {
      // The site's section header: bold title, then a 1px ink rule to the edge.
      grid(
        columns: (auto, 1fr),
        column-gutter: 10pt,
        align: (left + bottom, left + bottom),
        text(size: 14pt, tracking: -0.02em, it.body),
        box(height: 0.35em, line(length: 100%, stroke: 0.75pt + ink)),
      )
    } else if it.level == 2 {
      text(size: 11.5pt, tracking: -0.015em, it.body)
    } else {
      text(size: 10pt, weight: 600, it.body)
    }
  }

  let title-block(compact: true) = {
    label-text(eyebrow)
    v(if compact { 6pt } else { 18pt })
    block[
      #set par(leading: if compact { 5pt } else { 9pt })
      #text(font: heading-font, size: if compact { 24pt } else { 40pt }, weight: 700, tracking: -0.03em, fill: ink, title)
    ]
    if subtitle != none {
      v(if compact { 5pt } else { 12pt })
      text(size: if compact { 11pt } else { 14pt }, weight: 500, fill: secondary, subtitle)
    }
    if meta.len() > 0 {
      v(if compact { 10pt } else { 24pt })
      if compact {
        grid(columns: (auto,) * meta.len(), gutter: 18pt, ..meta.map(pair => meta-line(pair.at(0), pair.at(1))))
      } else {
        stack(dir: ttb, spacing: 6pt, ..meta.map(pair => meta-line(pair.at(0), pair.at(1))))
      }
    }
    v(if compact { 12pt } else { 1fr })
    line(length: 100%, stroke: 0.75pt + ink)
  }

  if cover {
    set align(left + horizon)
    title-block(compact: false)
    pagebreak()
    set align(left + top)
  } else {
    title-block(compact: true)
    v(14pt)
  }
  body
}

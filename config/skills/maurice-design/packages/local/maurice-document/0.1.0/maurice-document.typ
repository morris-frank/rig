// Maurice Frank — personal Typst document system.
// Warm linen, charcoal ink, terracotta punctuation, editorial typography.

#let alabaster = rgb("#FAF8F5")
#let linen = rgb("#F3EFEA")
#let sand = rgb("#EAE4DA")
#let stone = rgb("#DCD4C7")
#let clay = rgb("#B8AC9D")
#let warm-gray = rgb("#8C7E72")
#let earth = rgb("#51463E")
#let charcoal = rgb("#2D2825")
#let terracotta = rgb("#D78A7A")
#let terracotta-soft = rgb("#F5D6D0")
#let glacier = rgb("#7E9688")
#let glacier-soft = rgb("#C4D3CB")
#let ochre = rgb("#A78D73")

#let body-font = ("Libertinus Serif", "New Computer Modern")
#let heading-font = ("Libertinus Sans", "Helvetica Neue", "Arial")
#let mono-font = ("IBM Plex Mono", "Menlo")

#let dimmed(body) = text(fill: warm-gray, size: 8.5pt, body)
#let lead(body) = block[#set par(leading: 5.5pt); #set text(size: 13pt, fill: earth); #body]

#let meta-line(label, value) = block(spacing: 4pt)[
  #text(font: heading-font, size: 7.5pt, weight: "bold", tracking: 0.08em, fill: warm-gray, upper(label))
  #h(0.55em)
  #text(size: 9pt, fill: earth, value)
]

#let aside(body, fill: alabaster, stroke: stone, ink: earth, title: none) = block(
  width: 100%,
  inset: (x: 13pt, y: 11pt),
  fill: fill,
  stroke: (left: 2pt + stroke),
  radius: 2pt,
  breakable: true,
)[
  #if title != none {
    text(font: heading-font, size: 8pt, weight: "bold", tracking: 0.1em, fill: ink, upper(title))
    v(5pt)
  }
  #set text(fill: ink)
  #body
]

#let summary(title: "Summary", body) = aside(
  title: title, fill: terracotta-soft.lighten(55%), stroke: terracotta, ink: charcoal, body,
)
#let conclusion(title: "Conclusion", body) = summary(title: title, body)
#let callout(body) = aside(fill: linen, stroke: terracotta, ink: charcoal, body)
#let note(body) = aside(fill: alabaster, stroke: stone, ink: earth, body)
#let warning(body) = aside(fill: sand, stroke: ochre, ink: charcoal, title: "Attention", body)
#let accent-note(body) = block(
  width: 100%, inset: 14pt, fill: terracotta, radius: 2pt,
)[#set text(font: heading-font, fill: charcoal, weight: "medium"); #body]

#let data-table(header: (), rows: (), columns: auto) = table(
  columns: columns,
  inset: (x: 8pt, y: 7pt),
  stroke: stone,
  fill: (x, y) => if y == 0 { linen } else { none },
  align: (x, y) => if y == 0 { left + horizon } else { left + top },
  table.header(..header.map(cell => text(font: heading-font, size: 7.5pt, weight: "bold", tracking: 0.06em, fill: warm-gray, upper(cell)))),
  ..rows.flatten(),
)

#let spec-grid(columns: 2, cells: ()) = grid(
  columns: (1fr,) * columns,
  gutter: 8pt,
  ..cells.map(cell => block(width: 100%, inset: 10pt, fill: alabaster, stroke: stone, radius: 2pt, cell)),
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
    margin: (inside: 30mm, outside: 25mm, top: 27mm, bottom: 25mm),
    fill: linen,
    header: if header { context if counter(page).get().first() > 1 {
      align(right, text(font: heading-font, size: 7.5pt, fill: warm-gray, title))
      v(3pt)
      line(length: 100%, stroke: 0.5pt + stone)
    } },
    footer: context {
      line(length: 100%, stroke: 0.5pt + stone)
      v(4pt)
      grid(
        columns: (1fr, auto, 1fr),
        text(font: heading-font, size: 7pt, weight: "bold", tracking: 0.08em, fill: warm-gray, [MAURICE FRANK]),
        text(font: heading-font, size: 7pt, fill: clay, str(counter(page).get().first())),
        align(right, text(font: heading-font, size: 7pt, fill: warm-gray, if footer-context == none { [] } else { footer-context })),
      )
    },
  )
  set text(font: body-font, size: 10.5pt, fill: charcoal, lang: "en")
  set par(justify: true, leading: 5.2pt, spacing: 8pt)
  set list(marker: [#text(fill: terracotta)[•]], indent: 1.2em, body-indent: 0.55em, spacing: 3pt)
  set enum(indent: 1.2em, body-indent: 0.55em, spacing: 3pt)
  show link: it => underline(text(fill: earth, it))
  show raw: set text(font: mono-font, size: 8.5pt)
  show raw.where(block: true): it => block(width: 100%, inset: 10pt, fill: sand, stroke: stone, radius: 2pt, it)
  show heading: it => {
    set block(above: if it.level == 1 { 22pt } else { 15pt }, below: 8pt, breakable: false)
    set text(font: heading-font, fill: charcoal, weight: "regular")
    if it.level == 1 {
      line(length: 30pt, stroke: 2pt + terracotta)
      v(6pt)
      block[#set par(leading: 7pt); #text(size: 20pt, it.body)]
    } else if it.level == 2 {
      text(size: 14pt, fill: earth, it.body)
    } else {
      text(size: 11pt, weight: "bold", it.body)
    }
  }

  let title-block(compact: true) = {
    text(font: heading-font, size: 7.5pt, weight: "bold", tracking: 0.15em, fill: terracotta, upper(eyebrow))
    v(if compact { 5pt } else { 18pt })
    block[
      #set par(leading: if compact { 9pt } else { 13pt })
      #text(font: heading-font, size: if compact { 28pt } else { 44pt }, fill: charcoal, title)
    ]
    if subtitle != none {
      v(if compact { 5pt } else { 12pt })
      text(font: body-font, style: "italic", size: if compact { 12pt } else { 15pt }, fill: warm-gray, subtitle)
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
    line(length: 100%, stroke: 1pt + terracotta)
  }

  if cover {
    set align(left + horizon)
    title-block(compact: false)
    pagebreak()
    set align(left + top)
  } else {
    title-block(compact: true)
    v(16pt)
  }
  body
}

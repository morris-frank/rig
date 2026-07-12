// =====================================================================
// Soilytix — Typst document/report template
// -------------------------------------------------------------------
// White surface, deep obsidian-green ink, Mint accent. Inter, IBM Plex
// Mono for code. A4 portrait, 1in margins. Pure Typst — no packages.
// Mirrors the canonical "Soilytix Report.dotx" Word template and the
// design system's blueprint-grid table language.
//
// Usage (see references/example.typ):
//   #import "soilytix-document.typ": *
//   #show: soilytix-document.with(
//     title: [...], subtitle: "...", meta: (...),
//   )
//   = Section heading
//   #callout[...]
//
// Reports/documents/email sit on pure WHITE, never Bone or Obsidian —
// see the design system README ("Three surfaces, by artifact"). Inter
// must be available to the compiler; it ships under ../fonts/:
//   typst compile --font-path fonts doc.typ doc.pdf
// =====================================================================

// ---- Palette --------------------------------------------------------
// Same brand tokens as soilytix-slides.typ, restricted to the light
// surface a document is allowed to use (no Bone, no Obsidian page fill).
#let white       = rgb("#FFFFFF")
#let ink         = rgb("#29332E") // Obsidian — display headings
#let fg          = rgb("#233A2E") // body text
#let fg-muted    = rgb("#6C7E72") // dimmed labels, captions
#let fg-subtle   = rgb("#93A89B")
#let border      = rgb("#E4E7DC") // hairline
#let border-strong = rgb("#C9D2C2")
#let mint        = rgb("#1AB172") // bright accent — big numbers only
#let mint-deep   = rgb("#118B61") // AA-safe accent — rule-lines, links, text
#let accent-soft = rgb("#E3EFE0") // callout fill
#let accent-soft-fg = rgb("#0B5E49")
#let warn        = rgb("#EE7931")
#let warn-soft   = rgb("#FFF1E7")
#let warn-soft-fg = rgb("#8A4A16")
#let code-bg     = rgb("#F7F9F6")

// ---- Document setup — apply with `#show: soilytix-document.with(...)` --
#let soilytix-document(
  title: [],
  subtitle: none,
  eyebrow: "Soilytix · Report",
  meta: (),
  footer-brand: "Soilytix",
  footer-context: "",
  logo: false,
  body,
) = {
  set page(
    paper: "a4",
    margin: 1in,
    fill: white,
    footer: context {
      set text(size: 9pt, fill: fg-muted, font: "Inter")
      block(width: 100%, {
        line(length: 100%, stroke: 0.75pt + border)
        v(6pt)
        grid(columns: (1fr, auto), align: (left, right),
          [Made by #text(fill: mint-deep, weight: 500)[#footer-brand]#if footer-context != "" [ · #footer-context]],
          [#counter(page).display()])
      })
    },
  )
  set text(font: ("Inter", "Helvetica Neue", "Arial"), fill: fg, size: 11pt, weight: 400, lang: "en")
  set par(leading: 0.62em, spacing: 1.1em, justify: false)

  // ---- Heading rules --------------------------------------------------
  set heading(numbering: none)
  show heading.where(level: 1): it => {
    v(28pt, weak: true)
    block(width: 100%, above: 0pt, below: 10pt, breakable: false,
      stroke: (top: (thickness: 1pt, paint: mint-deep)), inset: (top: 10pt),
      text(size: 20pt, weight: 400, fill: ink)[#it.body])
  }
  show heading.where(level: 2): it => {
    v(18pt, weak: true)
    text(size: 15pt, weight: 400, fill: ink)[#it.body]
    v(6pt, weak: true)
  }
  show heading.where(level: 3): it => {
    v(15pt, weak: true)
    text(size: 11pt, weight: 700, tracking: 0.12em, fill: fg-muted)[#upper(it.body)]
    v(5pt, weak: true)
  }
  show heading.where(level: 4): it => {
    v(12pt, weak: true)
    text(size: 11pt, weight: 700, fill: ink)[#it.body]
    v(4pt, weak: true)
  }

  // ---- Lists ------------------------------------------------------------
  set list(marker: text(fill: mint-deep)[–], indent: 0pt, body-indent: 8pt)
  set enum(numbering: n => text(fill: mint-deep, weight: 500)[#n.], indent: 0pt, body-indent: 8pt)

  // ---- Code -------------------------------------------------------------
  show raw: set text(font: ("IBM Plex Mono", "Menlo", "Consolas"), size: 10pt)
  show raw.where(block: true): it => block(
    width: 100%, fill: code-bg, stroke: 0.5pt + border-strong,
    inset: (x: 9pt, y: 7.5pt), radius: 1pt, it,
  )
  show raw.where(block: false): it => box(
    fill: code-bg, stroke: 0.5pt + border-strong, outset: (y: 2pt),
    inset: (x: 3pt), radius: 1pt, it,
  )

  // ---- Links --------------------------------------------------------
  show link: it => text(fill: mint-deep)[#it]

  // ---- Table default (used by data-table / spec-grid below too) -----
  set table(stroke: 0.5pt + border, inset: 8pt)

  // ---- Title block ----------------------------------------------------
  if logo {
    image("logo-dark.png", height: 20pt)
    v(20pt)
  }
  text(size: 11pt, weight: 700, tracking: 0.12em, fill: fg-muted)[#upper(eyebrow)]
  v(9pt)
  text(size: 42pt, weight: 200, fill: ink, tracking: -0.02em)[#title]
  if subtitle != none {
    v(9pt)
    text(size: 14pt, weight: 300, fill: fg-muted)[#subtitle]
  }
  if meta.len() > 0 {
    v(30pt)
    for m in meta {
      text(size: 11pt, fill: fg)[#text(fill: fg-muted)[#m.at(0) ] #m.at(1)]
      v(3pt)
    }
  }
  v(24pt)

  body
}

// =====================================================================
// CONTENT HELPERS
// =====================================================================

// Lead paragraph — larger opening text under a heading.
#let lead(body) = {
  text(size: 13pt, weight: 400, fill: fg)[#body]
  v(6pt, weak: true)
}

// Dimmed caption / footnote-style aside.
#let dimmed(body) = text(size: 10pt, fill: fg-muted)[#body]

// Meta key/value line (mono, small) — e.g. sample IDs, run parameters.
#let meta-line(label, value) = text(size: 9pt, font: "IBM Plex Mono", fill: fg-muted)[
  #label: #text(fill: fg)[#value]
]

// Callout — the single sentence a reader should remember from a section.
// Accent-filled, left rule. Use for a headline finding or interpretation.
#let callout(body) = block(
  width: 100%, fill: accent-soft, stroke: (left: (thickness: 4pt, paint: mint)),
  inset: (left: 16pt, right: 16pt, top: 12pt, bottom: 12pt), radius: 1pt,
)[#text(fill: accent-soft-fg)[#body]]

// Note — a neutral bordered aside (methodology notes, provenance caveats).
#let note(body) = block(
  width: 100%, fill: white, stroke: 0.75pt + border-strong,
  inset: (x: 16pt, y: 12pt), radius: 1pt,
)[#text(size: 10.5pt, fill: fg)[#body]]

// Warning — a risk or caveat that should not be missed (e.g. compositional
// microbiome data, small-n benchmark, uncontrolled confound).
#let warning(body) = block(
  width: 100%, fill: warn-soft, stroke: (left: (thickness: 4pt, paint: warn)),
  inset: (left: 16pt, right: 16pt, top: 12pt, bottom: 12pt), radius: 1pt,
)[#text(fill: warn-soft-fg)[#body]]

// Standard bordered table — hairline grid, uppercase muted header row,
// no zebra striping, square corners. `header`: array of strings.
// `rows`: array of arrays of content, one inner array per row.
#let data-table(columns: none, header: (), rows: ()) = table(
  columns: if columns != none { columns } else { header.len() },
  stroke: 0.5pt + border, inset: 8pt, fill: none,
  table.header(..header.map(h => text(
    size: 9pt, weight: 700, tracking: 0.1em, fill: fg-muted,
  )[#upper(h)])),
  ..rows.flatten().map(c => text(size: 11pt, fill: fg)[#c]),
)

// Blueprint spec grid — the "schematic legend" compartment layout used
// for technical specifications (storage conditions, validity windows,
// per-question answers). `cells`: array of dicts (label, value, span: 1).
#let spec-grid(columns: 3, cells: ()) = grid(
  columns: (1fr,) * columns, stroke: 0.5pt + border-strong,
  inset: (x: 14pt, y: 12pt), align: top,
  ..cells.map(c => grid.cell(
    colspan: c.at("span", default: 1),
  )[
    #text(size: 10.5pt, weight: 500, tracking: 0.1em, fill: fg-muted)[#upper(c.label)]
    #v(6pt)
    #text(size: 11pt, fill: fg)[#c.value]
  ])
)

---
name: maurice-document
description: >
  Build Maurice Frank's personal reports, memos, essays, proposals, and other
  print documents as Typst source plus a verified PDF. Uses the bundled
  maurice-document package: warm linen paper, charcoal ink, terracotta accent,
  Libertinus Serif body copy, and Libertinus Sans hierarchy. Trigger for
  "Typst document", "personal report", "make this look like me", "my document
  style", or an unbranded personal printable document. Not for Soilytix work,
  slides, generic web UI, or Word documents.
---

# Maurice document

Create a `.typ` source and compiled PDF using the local
`@local/maurice-document:0.1.0` package bundled with this skill. The package is
the print implementation of the repository-root `DESIGN.md` contract.

## Visual model

- Linen `#F3EFEA`, never pure white, is the page surface.
- Charcoal `#2D2825`, never black, is primary text.
- Terracotta `#D78A7A` is the sole default accent. Glacier and ochre are
  supporting semantic colors, not simultaneous decoration.
- Libertinus Serif is body text, reflecting Maurice's Palatino-like long-form
  preference. Libertinus Sans is used for headings, labels, and metadata.
- Hierarchy comes from scale, alignment, rules, and whitespace. Headings remain
  regular weight; bold is reserved for emphasis and functional labels.
- Corners are crisp (2pt). No gradients, gloss, large radii, or heavy shadows.

## Workflow

1. Create the document in the requested working directory. If none is stated,
   use a task-specific scratch directory.
2. Read `references/report.typ` and import the package exactly as shown:

   ```typst
   #import "@local/maurice-document:0.1.0": *
   ```

3. Use the compact title block by default. Set `cover: true` only for work that
   is genuinely long-form (roughly 15 pages or more).
4. Compile from the skill directory path:

   ```bash
   typst compile --package-path "<skill-dir>/packages" document.typ document.pdf
   ```

5. Render the PDF pages to images or inspect the PDF visually. Iterate until
   there are no clipped elements, awkward page breaks, orphan headings, or
   unreadable tables. Deliver both `.typ` and `.pdf` unless asked otherwise.

## Content model

Use native Typst headings, lists, links, and code. Use the package functions for
distinct editorial roles:

| Function | Purpose |
|---|---|
| `lead` | Opening sentence beneath a heading |
| `summary` | Opening short answer or TL;DR |
| `conclusion` | Closing takeaway |
| `callout` | The one finding to remember |
| `note` | Neutral method or provenance aside |
| `warning` | Material risk, caveat, or limit |
| `accent-note` | Rare high-emphasis statement |
| `meta-line` | Compact label/value metadata |
| `data-table` | Bordered decision or evidence table |
| `spec-grid` | Repeated structured compartments |

## Writing discipline

Write for a competent, busy reader. Lead with the conclusion, distinguish what
the document is and is not, and turn ambiguity into a decision, test, owner, or
open question. Mark RATIFIED, PROPOSED, OPEN, VERIFIED, and ASSUMED where status
matters. Prefer functional headings and close with a decision or named next
steps. Do not manufacture certainty or decorate weak content into importance.

## Boundaries

- Do not use this for Soilytix-branded material; use `soilytix-document`.
- Do not fork colors or typography inside one document. Change the package and
  `DESIGN.md` together when the system changes.
- Do not claim completion without compiling and visually checking the PDF.
- If Typst is unavailable, report that explicitly rather than fabricating PDF
  output.

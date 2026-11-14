---
name: maurice-design
description: >
  Maurice Frank's personal visual language (warm editorial alpine: linen,
  charcoal, one terracotta accent, Libertinus) applied to any personal,
  non-Soilytix output, routed by medium: print documents (reports, memos,
  essays, proposals) as Typst source plus a verified PDF via the bundled
  package; HTML artifacts, SVG, widgets, charts, slides and other visual work
  via the DESIGN.md tokens. Trigger for "make this look like me", "my style",
  "my design tokens", "personal report", "Typst document", or any unbranded
  personal visual or printable output. Not for Soilytix work or Word documents.
---

# Maurice design

One design system, two implementations. `references/DESIGN.md` is the
cross-medium contract (tokens in its frontmatter, rules in its body); the
bundled `@local/maurice-document:0.1.0` Typst package is its print
implementation.

## Route by medium

| Request | Route |
|---|---|
| Report, memo, essay, proposal, printable/PDF document | **Print** — the Typst workflow below |
| HTML/React artifact, SVG, widget, landing page, chart, slide, image | **Screen** — read `references/DESIGN.md`, build from its tokens |
| Target that can't take CSS variables (pptx theme, chart config) | **Screen**, translating hex values by hand, same roles |

Unclear medium: default to print for prose deliverables, screen for anything
interactive. Soilytix-branded work goes to `soilytix-document` /
`soilytix-illustration` instead.

## Visual model (both routes)

- Linen `#F3EFEA`, never pure white, is the page surface.
- Charcoal `#2D2825`, never black, is primary text.
- Terracotta `#D78A7A` is the sole default accent. Glacier and ochre are
  supporting semantic colors, not simultaneous decoration.
- Libertinus Serif is long-form body text; Libertinus Sans carries headings,
  labels, metadata and UI.
- Hierarchy comes from scale, alignment, rules, and whitespace. Headings remain
  regular weight; bold is reserved for emphasis and functional labels.
- Corners are crisp (2pt). No gradients, gloss, large radii, or heavy shadows.

## Screen route

Read `references/DESIGN.md` in full and emit its frontmatter tokens as CSS
custom properties on `:root` (or `<defs><style>` for SVG); never retype values
from memory. Honour its Components, Layout and Do/don't sections. In a host that
supplies its own variables, map them onto these roles rather than dropping the
aesthetic.

## Print route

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

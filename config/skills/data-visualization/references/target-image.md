# Target: a standalone image

Someone asked for "a chart of this" and will paste it into Slack, an email, a
Notion page, or a document you are not building. The figure has to survive leaving
your hands, with no page around it to explain it.

## Default: hand over the rows, not a picture

If the destination renders live charts — a first-party document connector, a Notion
database, a spreadsheet — **give it the data**, inline or as an uploaded file the
chart cites. A rendered PNG loses hover, value inspection, per-value comments, and
re-sorting. Only render an image when the destination genuinely cannot.

## Format

- **SVG** when the destination accepts it: Slack file upload, a web page, a Typst
  or LaTeX document, a Figma paste. Vector, selectable, rezoomable, small.
- **PNG at 2× the intended display size** when SVG is refused (Slack message
  previews, most email clients, pasting into Word or PowerPoint). Set an explicit
  pixel size; do not let a renderer pick.
- **Never JPEG.** It smears thin strokes and small type, which is the entire
  content of a chart.
- Embed no fonts you cannot rely on: either the PNG route, or outline the text in
  the SVG.

## Standalone means self-explaining

A figure with no surrounding prose has to carry what the prose would have carried.
Inside the image, not in the message beside it:

- the **title as the claim**, and the subtitle with measure, units and scope;
- the **provenance line**: *n*, source or protocol, date of the data, and the
  assumptions that would change the reading;
- a **direct label** on the mark the claim is about;
- the **truth ladder** made explicit, since nobody will read a methods section —
  modelled and measured values cannot look alike here;
- an opaque background. A transparent PNG dropped into a dark Slack theme with
  Obsidian labels is an unreadable rectangle. Use the light board ground
  `#F5F6F6`, or white, and say which theme you targeted.

## Size and legibility

- Target a comfortable reading width: roughly 1200–1600 px wide rendered for a
  message or a doc, 2× that in the PNG.
- Axis labels at 11–12 px **in final rendered pixels** — check after any scaling,
  not before.
- A chart that will be viewed on a phone in Slack gets fewer marks, fewer ticks,
  and direct labels instead of a legend. If it needs a legend to be readable, it
  is the wrong figure for this channel.

## Before sending

Pasting into Slack, email, or an external service **publishes** it — it may be
cached or indexed even if deleted later. So:

- confirm with the user before sending anything outward that they did not
  explicitly ask you to send;
- check the figure does not carry customer-identifying data, raw sample IDs, or an
  unpublished result that was not cleared;
- render it and **look at it** at the size the recipient will see.

## Definition of done

- The right format for the destination, and rows rather than a picture where the
  destination can render them.
- Title, subtitle, provenance and *n* are inside the image.
- Measured and modelled values are visibly distinct.
- Opaque background, legible at final size, no JPEG.
- Colour roles per `palette.md`, readable in greyscale.
- You looked at the rendered file, and the user approved any outward send.

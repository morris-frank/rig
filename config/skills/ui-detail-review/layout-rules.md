# Layout and composition rules

Distilled from the rule clauses that recur across TypeUI's 449 component/section build
prompts (typeui.sh/prompts, captured 2026-11-16; counts = prompts stating the rule).
Check the relationship; take the value from the project's tokens, or from the source
prompts in `library/ui-components/` (tagged `upstream`) where the project defines none.

## Controls

- **One button sizing per surface** (169). Every labelled action button in a region shares
  padding, label size and weight; icon-only buttons, text links and avatar triggers are exempt.
  Mixed paddings on sibling buttons is the finding.
- **Input padding is consistent and textarea a step larger** (36). Icon-prefixed inputs reserve
  start padding for the icon; leading icons centre on the input, not the label.
- **Select chevron gap** (16). The chevron keeps a fixed end gap from the border, and the value
  never runs under it.
- **Input surface is a tonal step of its container** (31). Field fill = same hue as the surface,
  one step lighter/darker, applied uniformly to every field type in the form (inputs, selects,
  textarea, dropzone); not a different colour.
- **Control borders come from tokens in every state** (14): rest, hover, focus, checked.
- **Checked state always draws a glyph** (16). A checked checkbox shows a visible tick in a
  contrasting colour on the fill; never fill-only or an unstyled `appearance:none` box.
- **Segmented groups share height and padding** (9): pagination, connected strips. Inline
  sibling buttons (Edit/Delete) are not a group: normal gap.
- **Icon-only triggers are square and centred** (6): overflow dots sit centred in a square
  hit area at the control height.

## Grouping and spacing

- **Icon-only buttons cluster tight, labelled items spaced wider** (13). Small gap inside an
  icon group, larger gap between labelled items and between a group and the next label.
- **Icon-to-label gap is constant**; icons share one size per bar (13).
- **Equal header↔body and body↔footer spacing** in a panel/widget (9); a divider before the
  footer sits inside that gap, not added to it.
- **Dividers only where structure changes** (33): below a header, above a footer, between
  list/table rows. Everything else is separated by space alone.
- **Section headings share one size/weight and one gap beneath** (10).
- **Card padding steps down once on small screens** (41), not continuously.

## Menus and overlays

- **Concentric radius** (14+): an inner row/option radius = container radius − container
  padding, so curves stay parallel. Check every menu, popover, card-in-card and option list.
- **Affordance per trigger type** (13): text-labelled dropdown triggers carry a chevron;
  avatar and ellipsis triggers stand alone with no extra chevron; an avatar is always an
  interactive account menu, never static.
- **Row action menus** (7) anchor to their trigger; items have a leading icon on the label's
  baseline; destructive items use the danger token for text and icon.
- **Dialogs are width-bounded** (18): never edge-to-edge on desktop, scroll internally when
  tall, close button with an accessible label; header and footer fenced by dividers.

## Text in rows

- **Single-line rows** (24+9): names, option labels and table body cells don't wrap; they
  truncate with an ellipsis so row height and trailing controls stay aligned. Stacked
  identity cells (name over email) are the stated exception.
- **Status badges** (4): one pill shape per table, semantic tint + matching on-tint text, and
  a leading glyph so state isn't colour-only.

## Responsive

- **Mobile layout states an order** (178). Grids collapse to one column in reading order;
  footer actions stack primary → secondary → dismiss (or stay inline in that order);
  toolbars regroup into equal-width two-column rows rather than scattering; tables scroll
  horizontally instead of squeezing columns. Full-width buttons are a mobile-only treatment.

## Data widgets

- **Charts are real** (18): bound to typed data, tooltips with formatted values (currency,
  counts, %), series colours from semantic tokens, responsive inside their shell.

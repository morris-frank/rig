---
version: alpha
name: Maurice Frank
description: Swiss minimal, structured editorial. Pure monochrome, hairlines, and soft rounded hover fields.
source: ~/code/morris-frank/maurice-frank.com (tokens.css, style.css, index.html)
colors:
  white: "#FFFFFF"
  neutral-50: "#F8F9FA"
  neutral-100: "#F1F3F5"
  neutral-200: "#E5E7EB"
  neutral-300: "#D1D5DB"
  neutral-500: "#767676"
  neutral-700: "#4A4A4A"
  neutral-900: "#111111"
  dark-bg: "#181818"
  dark-surface: "#212121"
  dark-subtle: "#232323"
  dark-hover: "#2C2C2C"
  dark-hairline: "#383838"
  dark-medium: "#4C4C4C"
  dark-faint: "#6A6A6A"
  dark-muted: "#8C8C8C"
  dark-secondary: "#B8B8B8"
  dark-text: "#F2F2F2"
  icon-tile: "#181818"
typography:
  title:
    fontFamily: Atkinson Hyperlegible Next
    fontSize: 1.65rem
    fontWeight: 700
    lineHeight: 1.15
    letterSpacing: "-0.03em"
  section:
    fontFamily: Atkinson Hyperlegible Next
    fontSize: 1.15rem
    fontWeight: 700
    lineHeight: 1.3
    letterSpacing: "-0.02em"
  subtitle:
    fontFamily: Atkinson Hyperlegible Next
    fontSize: 0.9rem
    fontWeight: 500
    lineHeight: 1.4
  item-title:
    fontFamily: Atkinson Hyperlegible Next
    fontSize: 0.95rem
    fontWeight: 600
    lineHeight: 1.4
  body:
    fontFamily: Atkinson Hyperlegible Next
    fontSize: 1rem
    fontWeight: 400
    lineHeight: 1.6
  lead:
    fontFamily: Atkinson Hyperlegible Next
    fontSize: 1rem
    fontWeight: 400
    lineHeight: 1.5
    letterSpacing: "-0.01em"
  small:
    fontFamily: Atkinson Hyperlegible Next
    fontSize: 0.875rem
    fontWeight: 400
    lineHeight: 1.55
  meta:
    fontFamily: Atkinson Hyperlegible Next
    fontSize: 0.72rem
    fontWeight: 400
    lineHeight: 1.4
  label:
    fontFamily: Atkinson Hyperlegible Next
    fontSize: 0.68rem
    fontWeight: 600
    lineHeight: 1.4
    letterSpacing: "0.08em"
  body-print:
    fontFamily: Atkinson Hyperlegible Next
    fontSize: 10pt
    fontWeight: 400
    lineHeight: 1.5
  code:
    fontFamily: AtkynsonMono NF
    fontSize: 0.85rem
    fontWeight: 400
    lineHeight: 1.5
  hand:
    fontFamily: Rock Salt
    fontSize: 0.9rem
    fontWeight: 400
    lineHeight: 1.4
rounded:
  sm: 2px
  pill: 3px
  md: 4px
  icon: 9px
  row: 10px
  photo: 13px
spacing:
  2xs: 2px
  xs: 4px
  sm: 8px
  md: 16px
  lg: 24px
  xl: 36px
  2xl: 56px
  3xl: 80px
components:
  page:
    backgroundColor: "{colors.white}"
    textColor: "{colors.neutral-900}"
    typography: "{typography.body}"
  page-dark:
    backgroundColor: "{colors.dark-bg}"
    textColor: "{colors.dark-text}"
    typography: "{typography.body}"
  page-print:
    backgroundColor: "{colors.white}"
    textColor: "{colors.neutral-900}"
    typography: "{typography.body-print}"
  section-separator:
    backgroundColor: "{colors.neutral-900}"
    height: 1px
  divider:
    backgroundColor: "{colors.neutral-200}"
    height: 1px
  row:
    backgroundColor: transparent
    rounded: "{rounded.row}"
    padding: 10px 8px
  row-hover:
    backgroundColor: "{colors.neutral-50}"
  card:
    backgroundColor: "{colors.white}"
    borderColor: "{colors.neutral-200}"
    rounded: "{rounded.md}"
    padding: 16px
  link:
    textColor: inherit
    textDecoration: "underline 0.5px, offset 3px"
  nav-link:
    textColor: "{colors.neutral-500}"
    rounded: "{rounded.sm}"
  nav-link-hover:
    textColor: "{colors.neutral-900}"
    backgroundColor: "{colors.neutral-50}"
  nav-link-active:
    textColor: "{colors.neutral-900}"
    borderLeft: "2px {colors.neutral-900}"
    fontWeight: 600
  pill:
    backgroundColor: "{colors.neutral-50}"
    borderColor: "{colors.neutral-200}"
    textColor: "{colors.neutral-700}"
    typography: "{typography.label}"
    rounded: "{rounded.pill}"
    padding: 1px 5px
  pill-hover:
    borderColor: "{colors.neutral-900}"
    textColor: "{colors.neutral-900}"
  icon-tile:
    backgroundColor: "{colors.icon-tile}"
    rounded: "{rounded.icon}"
    size: 40px
  photo:
    rounded: "{rounded.photo}"
  callout:
    backgroundColor: "{colors.neutral-50}"
    borderColor: "{colors.neutral-200}"
    textColor: "{colors.neutral-900}"
    rounded: "{rounded.md}"
    padding: 16px
  code-block:
    backgroundColor: "{colors.neutral-50}"
    borderColor: "{colors.neutral-200}"
    textColor: "{colors.neutral-900}"
    typography: "{typography.code}"
    rounded: "{rounded.md}"
    padding: 12px
---

## Overview

This is the cross-medium visual contract for Maurice Frank's personal work. It
is **derived** from one master source, the personal site at
`~/code/morris-frank/maurice-frank.com` (`tokens.css`, `style.css`,
`index.html`). When the site changes, this file follows it; never the other way
round. The Typst package in this skill and the terminal theme translate the
same roles.

The aesthetic is the site's own header: **Swiss minimalist UI with structured
editorial UX**. Pure monochrome, crisp hairline geometry, high-density clarity.
It should feel like a well-set CV or a technical index: exact, quiet, legible,
with structure carried by alignment and rules rather than colour.

## Colors

The site's tokens are authored in OKLCH; the hex values above are their sRGB
conversions. Light is the default; dark is a first-class appearance.

| Role | Light | Dark | OKLCH source (light / dark) |
|---|---|---|---|
| Page (`bg-app`) / surface | `white` | `dark-bg` / `dark-surface` | `1 0 0` / `0.21 0 0`, `0.247 0 0` |
| Subtle field, every hover (`bg-subtle`) | `neutral-50` | `dark-subtle` | `0.982 0.0017 248` / `0.256 0 0` |
| Hover field (`bg-hover`, defined, unused) | `neutral-100` | `dark-hover` | `0.963 0.0034 248` / `0.295 0 0` |
| Hairline border | `neutral-200` | `dark-hairline` | `0.928 0.0058 265` / `0.341 0 0` |
| Medium border | `neutral-300` | `dark-medium` | `0.872 0.0093 258` / `0.416 0 0` |
| Primary text, separators, active marks | `neutral-900` | `dark-text` | `0.178 0 0` / `0.961 0 0` |
| Secondary text, labels | `neutral-700` | `dark-secondary` | `0.409 0 0` / `0.783 0 0` |
| Muted text, dates, metadata | `neutral-500` | `dark-muted` | `0.566 0 0` / `0.640 0 0` |
| Faint text (dark only) | — | `dark-faint` | — / `0.524 0 0` |
| Repo icon tile | `icon-tile` | `icon-tile` | `0.21 0 0` both |

**White is the page; near-black is the ink.** `#111111`, not `#000000`, is
primary text. Greys are neutral (the light borders carry the faintest cool
cast, chroma under 0.01); no warm linen, no beige.

**No accent colour.** The page is pure monochrome. The one place colour appears
is inside repo/software icons (see the skill's Icons section), each on a
`#181818` tile, the site's dark page colour, in both appearances. The site still
carries the old slate `#1F2A25` in two vestigial spots (the light
`--border-strong` token, used by no component, and the hard-coded backdrop
behind `.software-icon`); do not use it in new screen or print work. Print sets
strong borders to primary ink.

**Terminal slate.** Terminal chrome keeps slate as its personal identity: the
`[ MF ]` badge and repo-root fill are white on slate `#1F2A25`, and accents use
`slate-ink` `#678578` (OKLCH `0.59 0.04 165.7`), slate lifted to clear ~3.5:1
on both the light (`#FAF9F5`) and dark (`#262624`) terminal grounds, since
terminal chrome has one colour for both. Both are terminal-only; never on a page
or in a document.

## Typography

**Atkinson Hyperlegible Next, everywhere.** It is body, headings, labels and
UI; the site maps even its `--font-mono` to it for dates and metadata. Bold
(700) is the heading weight with tight negative tracking; 600 carries item
titles, active nav and uppercase labels; 500 subtitles and table titles; 400
body. There is no serif.

**Rock Salt is the personal hand.** It sets the one signature word of the
subtitle ("adventurer"), and titles creative work: the Video / Audio /
Photography group labels, media card titles and photo captions. It never sets
body text, technical content, navigation or data.

**Code** uses Atkinson's mono sibling (`AtkynsonMono NF`, the Nerd Font build
of Atkinson Hyperlegible Mono), falling back to IBM Plex Mono, and only for code
and machine identifiers. Dates and labels stay in the sans, as on the site.

Scale is compact: title 1.65rem, item titles 0.95rem, body 1rem at 1.6 line
height, small text 0.85-0.875rem, metadata 0.72-0.78rem, uppercase labels
0.68-0.72rem at 0.06-0.08em tracking. Print uses the same ratios at 10pt body.
Text is left-aligned; do not justify.

## Layout

Spacing is the site's scale: 2, 4, 8, 16, 24, 36, 56, 80px. Desktop (≥900px)
is a sticky sidebar (240-280px, fluid) with a hairline right border beside a
content column capped at 800px, within 1244px; below 900px the sidebar collapses
into the page grid. The sidebar names the sections, so section titles are
visually hidden on screen; sections are separated by the 80px step and a
full-width 1px line in primary ink (none before the first). High density is
welcome when the alignment holds it: tables and lists carry no zebra striping
and at most one structural rule (dashed hairlines inside short lists).

In print or any medium without a sidebar, keep visible bold section titles with
a 1px ink rule running to the edge; that is the static translation.

## Elevation and shape

Flat. No shadows on cards or rows; shadows appear only functionally (a floating
video, a lightbox, text over photos). Gradients only as functional scrims over
photos and video and as the fade at a scrolling strip's edge. Corners take the
`squircle` corner-shape where supported. Radii: 2px nav links, 3px pills, 4px
bordered cards and controls, 9px icon tiles, 10px hover rows and media cards,
13px photos, circles for round buttons and avatars.

## Components

- **Rows** (software, ventures, publications, media cards) are borderless until
  hovered; hover fills them with the subtle field at a 10px radius, bleeding 8px
  past the column. This is the site's main interaction surface.
- **Links** inherit their colour and are underlined at 0.5px with a 3px offset;
  hover tightens the offset to 2px and thickens the line to 0.7px. List titles
  are unadorned until hover. Colour never signals a link.
- **Navigation** is muted text that turns primary on a subtle-field hover; the
  active item is primary, 600 weight; no edge bar.
- **Pills** (badges, counts) are 0.68rem secondary text on the subtle field
  with a hairline border, 3px radius; hover takes the border to primary ink.
- **Icon tiles** are 40px squares, 9px radius, beside an item title (600,
  0.95rem), a secondary summary and a muted tech line.
- **Cards** with a visible frame are a surface, hairline border and 4px radius.
- **Tables** are rule-free rows at 0.875rem with muted date columns.
- **Callouts and code blocks** sit on the subtle field with a hairline border.
  Emphasis comes from weight and position, not a coloured field.
- **Motion** is 0.15s ease on colour, background, border and shadow. The one
  expressive motion is the section separator: it trembles like a taut rope as
  it crosses the viewport and scatters as it leaves; under
  `prefers-reduced-motion` it stays a straight line. Add no other decorative
  motion.

## Voice and information design

The visual system serves a direct architect-manager voice. Lead with the model
or conclusion. Distinguish actual from proposed, canonical from shadow, and
decision from open question. Use statuses such as RATIFIED, PROPOSED, OPEN,
VERIFIED and ASSUMED where they improve the reader's model. Every document
closes with a decision, named next steps, or open questions with owners.

## Do and don't

**Do**

- Let white, near-black, hairlines and alignment do the work.
- Use soft subtle-field hovers on borderless rows rather than boxes.
- Keep dark mode equal in quality to light.
- Preserve uncertainty and provenance visibly.
- Compile and visually inspect printable artifacts before delivery.

**Don't**

- Introduce an accent colour, slate on a page, warm paper tones, or the retired
  terracotta, linen and Libertinus system.
- Colour links, headings or callouts for emphasis.
- Use heavy or decorative shadows, decorative gradients, or radii above 13px.
- Use Rock Salt for body, UI or technical content.
- Fork tokens in one artifact; change the site, then this contract and its
  implementations.
- Mark state or emphasis with a one-sided border (left/top bar, a single
  coloured or >1px edge): state is the subtle fill, a full hairline ring or
  weight. A single side is only ever a 1px neutral hairline divider.
- Put an eyebrow (small mono uppercase tracked kicker) above a heading, nest
  cards in cards, grid identical bordered cards, or poke a tab out of a card's
  edge. Uppercase labels label fields and columns, never headings.
- Add pulsing dots, fake live telemetry, emoji in controls or headings, or
  mixed icon sets.
- Write performative copy ("seamless", "unlock", "effortless", "elevate") or
  talk about the build, model or prompt in visible copy. Say the plain claim.

## Implementations

- Master: `~/code/morris-frank/maurice-frank.com/tokens.css`, `style.css`,
  `index.html`
- Typst documents and screen routing: `config/skills/maurice-design`
- Repo icons: `scripts/icons.py` in that skill
- Terminal (slate / slate-ink): `config/starship/morris-frank.toml`, the
  gum variables in `config/mise/config.toml` and
  `home/code/morris-frank/mise.toml`, `INK_SLATE` in
  `bin/iterm-profiles`, and the `morris-frank` branch of
  `home/.claude/statusline-command.sh`

## Changelog

- **2026-12-02.** Resynced with maurice-frank.com. Colour values unchanged;
  slate dropped from page and print use (terminal keeps slate and slate-ink).
  Repo icon tiles now `#181818` with the papyrus-style pictogram as the only
  colour. Added the row/hover pattern, pills, active nav, radii 3/10/13px and
  squircle corners, hidden section titles with the moving ink separator, Rock
  Salt for creative-work titles, and item-title/meta type roles. Removed the
  card-hover border and shadow, which the site no longer uses.
- **2026-11-19.** Realigned on maurice-frank.com as the single master source:
  monochrome white/near-black, Atkinson Hyperlegible Next throughout, Rock Salt
  signature, the site's spacing, radii and component rules. Retired the warm
  linen/charcoal/terracotta palette and the Libertinus pairing.
- **2026-08-26.** Established `DESIGN.md` as the canonical personal design
  contract with a Typst implementation (Libertinus, terracotta). Superseded.

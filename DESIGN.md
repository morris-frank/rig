---
version: alpha
name: Maurice Frank
description: Warm editorial restraint. Linen, charcoal, and one alpine accent doing one job.
colors:
  neutral-50: "#FAF8F5"
  neutral-100: "#F3EFEA"
  neutral-200: "#EAE4DA"
  neutral-300: "#DCD4C7"
  neutral-400: "#B8AC9D"
  neutral-600: "#8C7E72"
  neutral-800: "#51463E"
  neutral-900: "#2D2825"
  terracotta: "#D78A7A"
  terracotta-soft: "#F5D6D0"
  glacier: "#7E9688"
  glacier-soft: "#C4D3CB"
  ochre: "#A78D73"
  slate: "#4A3E36"
typography:
  display:
    fontFamily: Libertinus Sans
    fontSize: 3.052rem
    fontWeight: 400
    lineHeight: 1.2
    letterSpacing: "-0.02em"
  h1:
    fontFamily: Libertinus Sans
    fontSize: 2.441rem
    fontWeight: 400
    lineHeight: 1.2
    letterSpacing: "-0.02em"
  h2:
    fontFamily: Libertinus Sans
    fontSize: 1.953rem
    fontWeight: 400
    lineHeight: 1.2
  h3:
    fontFamily: Libertinus Sans
    fontSize: 1.563rem
    fontWeight: 400
    lineHeight: 1.2
  body:
    fontFamily: Libertinus Sans
    fontSize: 1rem
    fontWeight: 400
    lineHeight: 1.5
  body-print:
    fontFamily: Libertinus Serif
    fontSize: 10.5pt
    fontWeight: 400
    lineHeight: 1.5
  label:
    fontFamily: Libertinus Sans
    fontSize: 0.8rem
    fontWeight: 700
    lineHeight: 1.4
    letterSpacing: "0.15em"
  code:
    fontFamily: IBM Plex Mono
    fontSize: 0.875rem
    fontWeight: 400
    lineHeight: 1.5
rounded:
  sm: 2px
  md: 4px
  lg: 8px
spacing:
  xs: 4px
  sm: 8px
  md: 16px
  lg: 24px
  xl: 32px
  xxl: 48px
  3xl: 64px
components:
  page:
    backgroundColor: "{colors.neutral-100}"
    textColor: "{colors.neutral-900}"
    typography: "{typography.body}"
  page-print:
    backgroundColor: "{colors.neutral-100}"
    textColor: "{colors.neutral-900}"
    typography: "{typography.body-print}"
  card:
    backgroundColor: "{colors.neutral-50}"
    textColor: "{colors.neutral-900}"
    rounded: "{rounded.sm}"
    padding: 32px
  divider:
    backgroundColor: "{colors.neutral-300}"
    height: 1px
  rule-line:
    backgroundColor: "{colors.terracotta}"
    height: 2px
  link:
    textColor: "{colors.neutral-800}"
    typography: "{typography.body}"
  callout:
    backgroundColor: "{colors.neutral-50}"
    textColor: "{colors.neutral-900}"
    rounded: "{rounded.sm}"
    padding: 16px
  callout-accent:
    backgroundColor: "{colors.terracotta-soft}"
    textColor: "{colors.neutral-900}"
    rounded: "{rounded.sm}"
    padding: 16px
  callout-warning:
    backgroundColor: "{colors.neutral-200}"
    textColor: "{colors.neutral-900}"
    rounded: "{rounded.sm}"
    padding: 16px
  code-block:
    backgroundColor: "{colors.neutral-200}"
    textColor: "{colors.neutral-900}"
    typography: "{typography.code}"
    rounded: "{rounded.sm}"
    padding: 12px
---

## Overview

This is the canonical cross-medium visual contract for Maurice Frank's personal
work. It replaces the retired `maurice-styling` skill. The Typst implementation
lives in `home/.config/skills/maurice-design`; web, slide, terminal, and image
work should translate these same roles without inventing a parallel palette.

The aesthetic is warm, editorial, and alpine. It should feel like a carefully
set field journal or independent magazine: calm, tactile, precise, and human.
The system is deliberately small. Linen and charcoal establish the field;
terracotta supplies punctuation; space supplies structure.

## Sources and decisions

The color and spacing tokens come from the former `maurice-styling` system and
the Atlas Sketch palette referenced by the scripts in `vault/private/me`. The print
typography also incorporates the long-form preference recorded in
`vault/private/me/preamble.tex.md`: a Palatino-like serif reading face paired with sans
hierarchy. Libertinus Serif and Libertinus Sans provide that relationship in a
single, open type family.

This creates one intentional medium-specific rule:

- Interfaces, slides, diagrams, and short visual artifacts use Libertinus Sans
  throughout.
- Print and sustained-reading documents use Libertinus Serif for body copy and
  Libertinus Sans for headings, labels, metadata, tables, and navigation.

That is a refinement of the former “Sans everywhere” rule, not an accidental
fork. The color, scale, hierarchy, and restraint remain shared.

## Colors

**Linen, not white.** `neutral-100` is the default page and canvas. Use
`neutral-200` for a secondary field and `neutral-50` for the lightest card or
inset. Pure white is not a branded surface.

**Charcoal, not black.** `neutral-900` is primary text; `neutral-800` supports
secondary headings; `neutral-600` supports captions and metadata. Do not use
`neutral-400` for body copy.

**One accent at a time.** Terracotta is the default accent for links, rules,
markers, and the one element that deserves emphasis. Glacier and ochre are
secondary semantic options. They may replace terracotta for a coherent reason,
but should not compete with it in the same element or composition.

Accents are punctuation, never wallpaper. Large fields remain neutral.

## Typography

Headings are regular weight. Scale, tracking, alignment, and whitespace carry
the hierarchy. Bold is reserved for genuine emphasis and compact functional
labels. Large headings use tight tracking; small uppercase labels use wide
tracking.

Long-form body copy is justified only when the renderer provides good line
breaking and the measure is controlled, as in the Typst template. Interfaces
and narrow columns remain left-aligned. IBM Plex Mono is for code and machine
identifiers only.

## Layout

Whitespace is the primary structural device. Use a 4px base spacing scale, with
16px as ordinary inset and 24px as ordinary separation. Prefer a few clearly
separated zones over dense chrome. Reading measures should remain comfortable;
print documents use asymmetric A4 margins with a slightly wider inner margin.

The recurring mark is a short terracotta rule above a primary heading or a thin
terracotta border on an editorial callout. It gives the composition a throughline
without turning every section into a component.

## Elevation and shape

Surfaces are paper-like and mostly flat. Web cards may use a very soft warm
shadow or translucency when the background makes it useful, but neither is
required and neither belongs in print. Corners are crisp: 2px is the default,
4px is comfortable, and 8px is the practical maximum for ordinary components.
Pills are reserved for actual tags or binary statuses.

## Components

Callouts use a neutral or terracotta-tinted field with a narrow accent edge.
Warnings use sand and ochre, not alarm-red, unless the content describes real
danger. Tables use hairline borders, quiet uppercase labels, and no zebra
striping. Code blocks sit on sand with a stone border.

The compact title treatment is the default for printable documents: eyebrow,
title, optional subtitle, one metadata line, and a terracotta rule. Dedicated
cover pages are reserved for genuinely long-form work, roughly 15 pages or
more.

## Voice and information design

The visual system serves a direct architect-manager voice. Lead with the model
or conclusion. Distinguish actual from proposed, canonical from shadow, and
decision from open question. Use statuses such as RATIFIED, PROPOSED, OPEN,
VERIFIED, and ASSUMED when they materially improve the reader's model.

Tables clarify owners, statuses, trade-offs, and decision criteria. Bullets
expose systems. Prose explains causal logic. Every document should close with a
decision, named next steps, or open questions with owners.

## Do and don't

**Do**

- Let linen, charcoal, and whitespace do most of the work.
- Use one accent as a stable semantic signal.
- Keep hierarchy quiet and editorial.
- Preserve uncertainty and provenance visibly.
- Compile and visually inspect printable artifacts before delivery.

**Don't**

- Use pure white, pure black, cool gray, neon, or several competing accents.
- Add heavy shadows, gradients, gloss, oversized radii, or decorative motion.
- Bold every heading or compress the layout to fit more chrome.
- Use visual emphasis to compensate for an unclear decision or weak evidence.
- Fork tokens in one artifact; update this contract and its implementation.

## Implementations

- Typst documents and screen routing: `home/.config/skills/maurice-design`
- Terminal color studies and wordmarks: `vault/private/me/maurice_colorize.sh` and
  `vault/private/me/maurice_wordmarks.sh`
- Historical sources: `vault/private/me/preamble.tex.md` and the retired
  `maurice-styling` skill (available in Git history)

## Changelog

- **2026-08-26.** Established `DESIGN.md` as the canonical personal design
  contract. Added the Typst document implementation. Refined print typography
  to Libertinus Serif body with Libertinus Sans hierarchy. Retired the separate
  `maurice-styling` skill and its CSS token copy.

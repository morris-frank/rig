---
name: maurice-styling
description: "Maurice Frank's personal visual language — a warm, editorial, alpine aesthetic (linen neutrals, terracotta/glacier/ochre accents, Libertinus Sans). Apply this as the DEFAULT styling for any visual output Claude produces for Maurice's personal (non-Soilytix) work — HTML artifacts, dashboards, widgets, SVG graphics, landing pages, slides, and document styling. Trigger whenever the request is to build or style something visual and no other house style is specified, and always when Maurice asks for 'my style', 'my design tokens', 'the Atlas/alpine look', or 'make it look like me'. Do NOT use for Soilytix-branded deliverables (use the Soilytix visual language / word-doc skill instead)."
---

# Maurice Styling

Maurice's personal design system. The aesthetic is **warm, editorial, alpine** — sampled from an "Atlas Sketch" mountain palette: linen and stone neutrals, sunset terracotta and glacier-green accents, mountain ochre, all set in **Libertinus Sans**. Calm, paper-like, generous whitespace. Think a well-set print magazine, not a SaaS dashboard.

This is the default look for Maurice's personal visual work. It is **not** the Soilytix house style — if the task is a Soilytix deliverable, use the Soilytix visual language instead.

## How to apply

Always pull from the canonical token file rather than retyping hex values. The full source of truth lives in `assets/design-tokens.css` — it carries the CSS custom properties, the `@font-face` declarations, and a small set of utility classes (`.card`, `.container`, `.text-*`, `.tracking-*`).

For an HTML or SVG artifact, the cleanest path is to inline the contents of `assets/design-tokens.css` into a `<style>` block (or `<defs><style>` for SVG) and then build with the variables and utility classes. This keeps every value consistent and lets Maurice tweak one place. `references/tokens.md` is a quick lookup table when you only need a value or two and don't want to read the whole CSS file.

When a target can't consume CSS variables directly (a .pptx theme, a .docx, a chart library config), translate the tokens by hand: use the hex values from the reference table and keep the same roles (linen background, charcoal text, terracotta as the single warm accent).

## The feel — non-negotiables

These are what make it read as *Maurice's* style rather than generic warm-minimal. Hold them even when improvising:

- **Libertinus Sans everywhere**, including headings. Fall back to the system sans stack in `--font-sans`. Headings are set at `--font-weight-normal` (400), not bold — the scale and spacing carry the hierarchy, not weight. Reserve bold (700) for genuine emphasis.
- **Linen, not white.** Backgrounds are `--bg-primary` (#F3EFEA) and `--bg-secondary` (#EAE4DA). Pure white is wrong here; the softest surface is `--color-neutral-50` (#FAF8F5). Text is charcoal `--color-neutral-900` (#2D2825), never `#000`.
- **One accent at a time.** Terracotta (`--color-accent-terracotta`) is the primary accent for emphasis, links, and highlights. Glacier green and ochre are secondary — use them sparingly for variety, not alongside terracotta in the same element. Keep accents as punctuation, not fields of color.
- **Glass cards.** The signature surface is `.card`: translucent alabaster (`--bg-card`), `backdrop-filter: blur(12px)`, a hairline light border, and the soft warm shadow `--shadow-card`. Corners are small (`--radius-sm`, 2px) — crisp, not pill-shaped.
- **Generous, modular spacing.** Use the `--spacing-*` scale and let things breathe. Editorial layouts favor whitespace over density.
- **Restrained motion.** Transitions use `--transition-fast` / `--transition-normal` (ease, 0.15–0.3s). No bouncing or flashy animation.

## Type scale

The scale is a 1.25 modular ratio (`--font-size-xs` 0.8rem → `--font-size-3xl` 3.052rem). Use `--letter-spacing-tight` (-0.02em) on large display headings, `--letter-spacing-widest` (0.15em) for small uppercase eyebrow/label text. Line height: `--line-height-tight` for headings, `--line-height-normal` for body, `--line-height-relaxed` for long-form reading.

## When you have only the visualize/widget path

If you're rendering through a constrained widget environment that supplies its own CSS variables, still honor the feel: warm linen surface, charcoal text, single terracotta accent, Libertinus Sans (or nearest serif-free fallback), small corner radius, generous spacing. Map the host variables onto these roles rather than dropping the aesthetic.

## What to avoid

Cool grays, pure black/white, neon, heavy drop shadows, large border radii, bold headings everywhere, dense dashboard chrome, and multiple competing accent colors. Any of these breaks the alpine-editorial feel.

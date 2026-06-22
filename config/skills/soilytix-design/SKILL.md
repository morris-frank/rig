---
name: soilytix-design
description: >
  Apply the Soilytix visual language to any visual artifact — automatically.
  Trigger whenever a request will produce something visual: a diagram, flowchart,
  mermaid graph, sequence/ER/state diagram, SVG illustration or icon, chart, plot,
  graph, infographic, mockup, wireframe, prototype, landing page, HTML page, email,
  banner, social card, or any styled component. Also trigger on "make a diagram",
  "draw this", "visualize", "chart this", "an illustration of", "a mockup of", or
  "make it look like Soilytix / our brand / on-brand". This is the house-style layer
  for everything visual EXCEPT Word docs (use word-doc) and Notion tables (use
  notion-table). When in doubt about colors, type, spacing, or feel for anything
  rendered, read this skill first and use these tokens — do not invent palette.
---

# Soilytix visual language

Apply this to **everything visual you produce** unless the user explicitly asks for
a different look. It governs diagrams, mermaid, SVG, charts, illustrations, mockups,
HTML, and emails. Pull exact values from this file; never guess a hex.

## The brand in one line

Quiet, slightly agricultural, calmly scientific. **Warm-cream surfaces, deep
forest-green ink, squared corners, thin display type, one bright green for anything
that matters, and a dotted-halftone soil texture doing the decorative work.**

Non-negotiables:

- **Light only.** No dark theme. For a single dark-shaded panel, use the forest ink as fill — don't invert the whole piece.
- **Inter for everything.** IBM Plex Mono *only* for code / inline code. Display weights are **light (200–300)** — large text is thin, not bold.
- **Squared corners.** 2px default; round only true pills/badges.
- **Flat.** Borders do the elevation. No drop shadows, no gradients.
- **One accent.** Bright emerald `#1AB172` for the one thing that matters per view. Don't spray it.
- **Tabler Icons**, stroke 1.5. **No emoji, ever.**
- **Voice:** plain, direct, technically confident. No hype, no exclamation marks.

## Core tokens (memorize these)

Use these literal hex values in SVG, mermaid, charts, and anywhere CSS variables
can't reach. Full set lives in `references/tokens.css`.

| Role | Token | Hex |
|---|---|---|
| Page surface (warm cream) | `--paper` / `--bg` | `#f4f5ee` |
| Card / plot surface (white) | `--bg-elev-1` | `#ffffff` |
| Soft green section fill | `--bg-elev-2` | `#eef2e3` |
| Display headings (forest ink) | `--ink` / `--forest` | `#173d2a` |
| Body text | `--fg` | `#233a2e` |
| Muted label | `--fg-muted` | `#6c7e72` |
| Hairline border | `--border` | `#e4e7dc` |
| Strong border | `--border-strong` | `#c9d2c2` |
| **Primary green (Soilytix Green)** | `--green-6` / `--accent-bright` | `#1AB172` |
| Accent text/link (AA on white) | `--accent` / `--green-7` | `#118b61` |
| Bright illustration green | `--green-5` | `#2bcc7e` |
| Soft accent fill (badges) | `--accent-soft` | `#e3efe0` |
| Decorative chartreuse (charts/illustration only) | `--lime` | `#c6e870` |
| Warn / Danger | `--warn` / `--danger` | `#ee7931` / `#ea335e` |

**Green scale 0→9** (light→dark): `#e6fff4 #bff9de #9af3c9 #78ebb3 #57e29e #2bcc7e #1ab172 #118b61 #0b5e49 #07332c`

**Categorical chart palette** (use in this order, max ~6 before grouping): plum `#ad5491`, olive `#9cc35a`, sage `#d2e6a6`, forest `#20401a`, teal `#5f9e92`, red `#c0584f`, navy `#41418a`, gray `#d2d2cb`.

**Sequential green ramp** (dark→light, for choropleth/heat/donut): `#1f3a17 #3a5d20 #5e8a2a #86b446 #a8c96a #cfe3a3`.

**Chart furniture:** gridlines `#e8ebe0` (thin, faint), axis text `#6c7e72`.

### Type & spacing

- Font: `Inter` (bundled `assets/InterVariable.ttf`). Mono: `IBM Plex Mono` (code only).
- Display/H1 thin: weight **200**, letter-spacing `-0.01em`. Body weight **400**.
- Eyebrows/labels: uppercase, `letter-spacing: 0.04em`, weight 600, color muted. **Inter, not mono.**
- Sizes: body 16, sm 13, xs 11; h4 24, h3 28, h2 36, h1 50, display 64, mega wordmark 120.
- Spacing scale (px): 4 · 8 · 12 · 16 · 24 · 32 · 48 · 64.
- Radius: 0 default for diagrams, 2px UI default, 14px cards, 9999 pills only.

## Per-medium rules

**Mermaid** — start every diagram with the bundled init block from
`references/mermaid-theme.md`. It maps node fill to white, lines/borders to forest,
the one emphasized node to emerald, text to forest ink. Squared corners, no shadows.

**SVG illustrations & icons** — flat, line-led, Inter labels. Forest ink for line
work, emerald for the single active/highlight element, cream or white fills, hairline
strokes (1–1.5px). Soil halftone (`assets/bg-soil.png`) for texture/backing, never a
gradient. Tabler icon geometry (stroke 1.5, round caps). See `references/snippets.md`.

**Charts & plots** — flat SVG, thin faint gridlines, no 3D, no gradients, no shadows.
Single series → emerald. Categorical → palette above in order. Magnitude/geo →
sequential green ramp. Axis text muted, labels Inter. `scripts/system-charts.js` has
copy-paste helpers (diverging bar, donut) that already match the brand.

**HTML / mockups / emails** — link or inline `references/tokens.css` and drive
everything off the variables. Cream page, white cards, hairline borders, squared
corners, thin display headings, one emerald accent. Logos in `assets/`
(`logo-on-light.png` for cream/white, `logo-on-dark.png` / `logo-light.png` for forest
panels). For throwaway prototypes, copy assets next to the HTML and ship a static file.

**Slides / decks** — the full deck system isn't bundled here; for a real deck keep the
cream surface, thin display titles, emerald accent and the per-slide chrome. For a
PowerPoint deliverable, hand off to the deck template in the design-system repo.

## How to behave when this skill fires

1. Don't announce the skill. Just produce on-brand output.
2. Pick **one** highlight per artifact and make it emerald; everything else stays neutral forest/cream.
3. If the user gave content but no style, apply this silently. If they asked for a specific other style, follow them.
4. Prefer real bundled assets (logos, halftone, Inter) over reconstructions.
5. Reach for `references/tokens.css` (full token set), `references/mermaid-theme.md`, `references/snippets.md`, and `scripts/system-charts.js` rather than re-deriving.

## Files

- `references/tokens.css` — complete token set as CSS variables + element defaults
- `references/mermaid-theme.md` — paste-in mermaid init + worked examples
- `references/snippets.md` — on-brand SVG, chart, and HTML page starters
- `scripts/system-charts.js` — flat brand chart helpers (diverging bar, donut, …)
- `assets/` — logos (on-light / on-dark), `bg-soil*.png` halftone, `InterVariable.ttf`

# Token quick reference

Quick lookup for the values in `assets/design-tokens.css`. Use the CSS file as the source of truth; this table is for when you only need a few values or are translating into a non-CSS target (slides, docx, chart configs).

## Neutrals (warm linen & stone)

| Token | Hex | Role |
|---|---|---|
| `--color-neutral-50` | `#FAF8F5` | Alabaster / softest warm white |
| `--color-neutral-100` | `#F3EFEA` | Linen / **primary background** |
| `--color-neutral-200` | `#EAE4DA` | Sand / secondary background |
| `--color-neutral-300` | `#DCD4C7` | Stone / muted borders |
| `--color-neutral-400` | `#B8AC9D` | Clay / muted text |
| `--color-neutral-600` | `#8C7E72` | Warm gray / secondary text |
| `--color-neutral-800` | `#51463E` | Dark earth / muted headings |
| `--color-neutral-900` | `#2D2825` | Charcoal / **primary text** |

## Accents (alpine & sunset)

| Token | Hex | Role |
|---|---|---|
| `--color-accent-terracotta` | `#D78A7A` | **Primary accent** (links, emphasis, highlight) |
| `--color-accent-terracotta-light` | `#F5D6D0` | Soft terracotta tint |
| `--color-accent-glacier` | `#7E9688` | Secondary accent (sage/teal) |
| `--color-accent-glacier-light` | `#C4D3CB` | Soft glacier tint |
| `--color-accent-ochre` | `#A78D73` | Secondary accent (warm gold/brown) |
| `--color-accent-slate` | `#4A3E36` | Deep alpine slate (dark shadow) |

## Semantic roles

- Background: `--bg-primary` (linen), `--bg-secondary` (sand)
- Card: `--bg-card` = `rgba(250,248,245,0.75)` translucent alabaster
- Text: `--text-primary` (charcoal), `--text-secondary` (warm gray), `--text-muted` (clay), `--text-accent` (terracotta)
- Borders: `--border-light` `rgba(255,255,255,0.4)`, `--border-medium` (stone), `--border-dark` (dark earth)

## Type

- Family: `--font-sans` = `"Libertinus Sans", system-ui, -apple-system, …, sans-serif`
- Sizes (1.25 ratio): `xs` 0.8rem · `sm` 0.875rem · `base` 1rem · `md` 1.25rem · `lg` 1.563rem · `xl` 1.953rem · `2xl` 2.441rem · `3xl` 3.052rem
- Weights: light 300 · normal 400 (default, incl. headings) · medium 500 · bold 700 (emphasis only)
- Line height: tight 1.2 · normal 1.5 · relaxed 1.75
- Letter spacing: tight -0.02em · normal 0 · wide 0.05em · widest 0.15em (uppercase labels)

## Spacing (modular)

`xs` 0.25rem · `sm` 0.5rem · `md` 1rem · `lg` 1.5rem · `xl` 2rem · `2xl` 3rem · `3xl` 4rem

## Borders & effects

- Radius: `sm` 2px (default) · `md` 4px · `lg` 8px · `full` 9999px
- Card blur: `blur(12px)`
- Card shadow: `0 10px 30px -10px rgba(81,70,62,0.15), 0 1px 3px rgba(81,70,62,0.05)`
- Transitions: fast 0.15s ease · normal 0.3s ease

## Utility classes shipped in the CSS

`.card`, `.container`, `.font-sans`, `.text-{xs…3xl}`, `.text-{primary,secondary,muted,accent}`, `.tracking-{tight,normal,wide,widest}`. The CSS also includes a reset and base `body`/heading styling, so dropping it in styles a page immediately.

## Fonts

The `@font-face` rules expect `LibertinusSans-Regular.otf`, `-Italic.otf`, and `-Bold.otf` at the site root (`/`). For artifacts where those files aren't hosted, the `--font-sans` fallback stack handles rendering; Libertinus Sans is also freely available if Maurice wants to self-host it.

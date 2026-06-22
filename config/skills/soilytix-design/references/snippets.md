# On-brand starters (SVG · charts · HTML)

Copy, adapt, keep the palette. All flat, squared, hairline, Inter, one emerald accent.

## 1. SVG illustration / figure scaffold

```svg
<svg viewBox="0 0 640 360" xmlns="http://www.w3.org/2000/svg"
     font-family="Inter, sans-serif">
  <rect width="640" height="360" fill="#f4f5ee"/>
  <!-- card -->
  <rect x="40" y="40" width="560" height="280" fill="#ffffff"
        stroke="#e4e7dc" stroke-width="1"/>
  <!-- eyebrow: Inter, uppercase, tracked, muted -->
  <text x="64" y="84" font-size="11" letter-spacing="1.1" font-weight="600"
        fill="#6c7e72">SOIL FUNCTION</text>
  <!-- thin display title -->
  <text x="64" y="128" font-size="34" font-weight="200" fill="#173d2a"
        letter-spacing="-0.3">Microbiome × environment</text>
  <!-- the one emerald mark -->
  <circle cx="540" cy="110" r="8" fill="#1ab172"/>
  <!-- line work in forest ink, stroke 1.5 -->
  <path d="M64 200 H576" stroke="#173d2a" stroke-width="1.5" fill="none"/>
</svg>
```

Icons: Tabler geometry, `stroke="#173d2a"` (or emerald for active), `stroke-width="1.5"`,
`stroke-linecap="round"`, no fill.

## 2. Chart conventions

- Single series → emerald `#1ab172`. Bars get squared corners (rx 0–3 max).
- Categories → plum `#ad5491`, olive `#9cc35a`, sage `#d2e6a6`, forest `#20401a`, teal `#5f9e92`, red `#c0584f` (in order).
- Magnitude / geo → sequential ramp `#1f3a17 #3a5d20 #5e8a2a #86b446 #a8c96a #cfe3a3`.
- Gridlines `#e8ebe0` thin; zero/baseline line forest `#173d2a` 1.5px.
- Axis & tick text `#6c7e72`, 12–13px Inter. Series labels in forest ink, weight 600.
- No legend box border, no gradients, no shadows, no 3D.
- Use `scripts/system-charts.js` for ready brand charts (diverging stacked bar, donut).

Chart.js theming (when a JS chart lib is used):

```js
Chart.defaults.font.family = "Inter, sans-serif";
Chart.defaults.color = "#6c7e72";
Chart.defaults.borderColor = "#e8ebe0";
const SOIL = { emerald:"#1ab172", forest:"#173d2a",
  cat:["#ad5491","#9cc35a","#d2e6a6","#20401a","#5f9e92","#c0584f"],
  seq:["#1f3a17","#3a5d20","#5e8a2a","#86b446","#a8c96a","#cfe3a3"] };
```

## 3. HTML page / mockup / email scaffold

Link the bundled tokens and drive everything off the variables.

```html
<link rel="stylesheet" href="../references/tokens.css">
<style>
  body { background: var(--bg); color: var(--fg); font-family: var(--font-sans); }
  .card { background: var(--bg-elev-1); border: 1px solid var(--border);
          border-radius: var(--radius-card); padding: var(--sp-lg); }
  .eyebrow { text-transform: uppercase; letter-spacing: .04em; font-size: var(--fz-xs);
             font-weight: 600; color: var(--fg-muted); }
  h1 { font-weight: var(--fw-thin); color: var(--ink); letter-spacing: -.01em; }
  .accent { color: var(--accent-bright); }            /* one highlight only */
  .btn { background: var(--button-bg); color: var(--button-fg);
         border: 0; border-radius: var(--radius-button); padding: 10px 16px; }
  .soil { background: url("../assets/bg-soil.png"); background-size: 180px; }
</style>
```

Logos: `assets/logo-on-light.png` on cream/white, `assets/logo-on-dark.png` or
`assets/logo-light.png` on a forest panel. Halftone `assets/bg-soil.png` for hero
texture — tile it, don't stretch, never replace with a gradient.

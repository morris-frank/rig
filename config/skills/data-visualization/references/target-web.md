# Target: the web

Two registers on one stack. Read the *Shared* section, then your register.

## Shared

**Stack, smallest thing that works.** HTML/CSS for the shell, TypeScript for the
model, **SVG for every authored mark** — paths, contours, dots, labels, arrows,
handles, bands. D3 for scales, interpolation, contours, density, path generators
and force/sampler mechanics; not for rendering, which you write yourself. No
charting framework unless several figures need shared reactive components. No
raster image for anything explanatory.

**Tokens, not values.** In the hub and the app, colours come from
`src/design-system/tokens/tokens.css` as CSS custom properties. In SVG that means
`fill="var(--color-brand)"`, not a hex, and it means the figure inherits a theme
change for free. `src/design-system/` is vendored and read-only: build out of what
it exports, and where it genuinely has nothing, add the component under the app's
own directory with a docblock naming the component it would become upstream.

**Breakpoints are `mobile`, `tablet`, `desktop` only.** Tailwind's `sm:`/`md:`/`lg:`
are not defined in this system and are silently dropped — a figure styled with them
is unstyled. Give the figure a `viewBox` and let it scale; re-lay out labels at
`mobile` rather than shrinking them below 11 px.

**Escalation to Canvas** is a profiling result, not an aesthetic. SVG handles
hundreds and often low thousands of simple moving marks. Move to Canvas when DOM
updates measurably dominate, or for many thousands of particles or a dense field —
and keep labels, controls, annotations and the static fallback in HTML/SVG. WebGL
is for genuinely spatial or GPU-scale work only; it is not the way to make a figure
look advanced.

**Accessibility is structural, not an afterthought.** `role="img"` with a `<title>`
and `<desc>` on a static figure; a real `<figcaption>`; controls that are native
`button`, `input[type=range]`, `select`; a visible focus ring; and a data table or
text equivalent wherever the figure carries numbers. Honour
`prefers-reduced-motion` with a stable representative state, not a frozen
mid-animation frame.

**Dark.** Customer-facing surfaces are light only, and a dark defect there is not a
bug. Internal tooling may ship dark: the design system's graphite token set under
`data-theme="dark"` (ADR-028), with the dark column in `palette.md`. Either way,
read roles from the token layer so the figure does not carry two colour tables.

## Register 1 — Interactive (explorable)

The target is R2D3, Google Explorables, Distill, Ciechanowski: the visual is part
of the argument, not an illustration beside it.

**Composition.**

```text
editorial prose
      ↓
transparent figure          ← no card, no panel, no shadow, no frame
      ↓
one compact control row     ← only if the idea needs a control
      ↓
caption / source / assumptions
```

**One canonical state model behind every view.**

```text
input / scroll / button
        ↓
pure model state
        ↓
derived geometry
        ↓
SVG renderers  +  accessible description
```

Never let two figures independently approximate the same phenomenon — that is the
whole lesson of linked views. One model, many renderers.

**One interaction mechanism per idea.** Buttons for two or three discrete
explanatory states; a slider for one parameter with an interpretable range; drag
handles for direct manipulation of a mathematical object; scroll
(`IntersectionObserver`) for narrative progression between *named* states; hover or
focus for local inspection only. `requestAnimationFrame` for continuous simulation.

Every state must change something the reader can explain — a path, a density, an
uncertainty band, a subset, a trajectory, a model output. Animation whose only job
is liveliness is deleted.

**Fields and particles.** Compute the scalar field on a deterministic grid, derive
isolines with marching squares / `d3.contours`, render a basin or level set as a
quiet Lime wash, render samples as dots with a visible trajectory or local density,
and seed the sampler so the result reproduces. Animate by recomputing path
geometry. An irregular blob is not a manifold — say "region", "basin" or "level
set" unless the object has actually been defined as a manifold.

**Degrade honestly.** With JavaScript off, the figure still shows its
representative state and its caption. If the figure needs a host API that is not
there (`mise run dev` and `mise run serve` have no `/api`), it says so rather than
showing a value nobody computed.

## Register 2 — Static web figure

A read-only figure on a hub page, an artifact page, or in app UI.

- **Editorial placement** (inside an article or an artifact page): transparent and
  unboxed, exactly as above. The prose is the frame.
- **Dashboard placement** (a tile in a grid of tiles): the card is meaningful, so
  use it — `CardWhite` / `CardDarkPanel` / `CardStatTile` from the design system,
  `--radius-card`, the icon + title header row, and the mono count bottom-left.
  Do not hand-roll a card that looks like theirs.
- Entry animation once, `--duration-chart` with `--ease-chart`, staggered by
  `--duration-stagger`. Nothing loops.
- Content comes from a data module, never hard-coded into the component — in the
  hub that means the registry or a `src/data/*` reader is the single source and the
  component renders it.

## Definition of done, web

- The figure makes one claim and the title states it.
- Colours are token references; no hex appears in the component.
- One canonical state model; no figure re-approximates another.
- SVG-first, no authored raster, no `sm:`/`md:`/`lg:`.
- Reduced-motion, no-JS, keyboard and monochrome readings are all honest.
- The provenance block is present and correct.
- Rendered and **actually looked at** at desktop and mobile width, in the themes
  the surface supports — in the hub, through `mise run serve`, which serves the
  bytes that publish.
- The project's own gate is green (`mise run check` in the hub).

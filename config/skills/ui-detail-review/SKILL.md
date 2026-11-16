---
name: ui-detail-review
description: >-
  Review an existing UI codebase against the TypeUI best-practice prompt
  libraries (UX laws, 118 UI-foundation principles, 449 component/section
  build prompts, 113 micro-interactions, 281 animations), with or without a
  design system: the project's tokens win where they exist, upstream TypeUI
  values fill every gap. Inventory the components, match each to the
  principles, layout rules and interaction patterns that govern it, classify findings with file:line evidence, and propose a short,
  ranked set of micro-interactions. Review-only by default; applies accepted
  fixes one at a time on request. Use for "UI/UX review of this repo",
  "polish the details", "check this against TypeUI", "what micro-interactions
  would help here", "run the foundations over these components". Not for
  redesigns or hand-off specs (use ui-handoff-spec) or for building new UI.
---

# UI detail review

Works on any UI, whether it has a full design system, a sparse one, or none. The full
TypeUI library is the upstream baseline; whatever the project defines overrides it, and
whatever it doesn't define is filled from upstream and labelled as such.

## Sources

Next to this file — verbatim TypeUI captures (2026-11-13/16, © Bergside LLC / TypeUI, private
reference: never edit, publish or paste them into the target repo or the report).

- `ux-principles.md` — framing first: the 30 UX laws (Fitts, Hick, proximity, common region,
  Von Restorff, Doherty, …) and how to resolve conflicts between them, then the 9-state
  control contract with hover/press techniques.
- `accessibility.md` — WCAG thresholds: contrast math, non-text 3:1, colour-as-information,
  focus, keyboard, motion, reflow, targets.
- `library/ui-foundations/` — 118 principles in 24 categories, each with diagnose / correct /
  verify sections. Includes the token-level ones (type scale, fonts, palette, shade scale,
  depth levels): they are the fallback when the project has no such token.
- `library/ui-components/` — 449 build prompts for components and page sections (modals,
  tables, sidebars, navbars, dropdowns, widgets, shells, auth and e-commerce pages).
  `layout-rules.md` is the distilled index of the rules they repeat; open the prompts for a
  surface when you need its full composition or concrete fallback values.
- `library/micro-interactions/` — 113 feedback and state patterns.
- `library/ui-animations/` — 281 motion recipes keyed by component, with durations, curves
  and animated properties; includes decorative ones (carousels, image cards, border effects,
  attention pulse).

Each library folder is a `README.md` index plus `prompts.json` (`category`, `title`, `path`,
`prompt`); the text lives only in the JSON. Read one with
`jq -r '.[] | select(.path=="16-interruptible-motion/03-popover.md").prompt' <lib>/prompts.json`.
The long Markdown files: `grep -n '^#'` and read only the section you need. To refresh,
replace a folder's two files wholesale from a new capture. The `typeui` MCP is a fallback only.

## Precedence

1. **Accessibility thresholds** beat everything, including the project's own tokens; report
   the conflict, don't silently pick.
2. **The project's design system** (`DESIGN.md`, token files, Tailwind/theme config, a
   component library) wins for every value it defines. Then the rule's *relationship* is
   what's checked, not TypeUI's example number.
3. **Upstream TypeUI** fills every value the project leaves undefined: type scale, spacing,
   radii, elevation, durations, curves, paddings. Use the matching foundation or component
   prompt's value and tag it `upstream` in findings and fixes, so it's visible as a default,
   not a project decision. With no design system at all, the whole baseline is upstream.
4. Don't mix the two for one role: if the project defines a radius scale, a missing size
   comes from extending that scale, not from importing TypeUI's.

## Workflow

### 1. Scope and system
- Confirm the scope (repo, app, route or component set). Whole-repo is fine for inventory;
  findings should stay within what you can actually read.
- Identify stack, styling approach, motion system, and the design-system source of truth.
  Note `prefers-reduced-motion` handling and the focus-ring convention once, globally.
- Grade the system: **full**, **sparse** (list which roles exist: colour, type, space,
  radius, elevation, motion) or **none**. That decides which values come from upstream.
- Ask the intended register if unclear: **restrained** (default: product/tool UI, motion only
  where it carries information) or **expressive** (marketing, onboarding, showcase, or the
  user asks for decorative motion).

### 2. Inventory
Find the UI primitives and their call sites (component dir, design-system package,
raw `<button>/<input>/<dialog>` etc.). Map each to a micro-interaction category:

| Component in code | `micro-interactions/` folder |
| --- | --- |
| buttons, icon buttons, copy/upload/submit | `01-buttons` |
| text inputs, textareas, password, search, number | `02-inputs` |
| checkbox, radio, switch, segmented, select | `03-selection-controls` |
| dialog, alert dialog, confirm | `04-modals` |
| drawer, sheet, side panel | `05-drawers` |
| tooltip, popover hint | `06-tooltips` |
| toast, snackbar, inline notice | `07-toasts` |
| tabs, nav bar, breadcrumbs, menus, pagination | `08-navigation` |
| lists, tables, rows, reorderable items | `09-lists` |
| slider, range, stepper | `10-sliders` |
| cards, tiles, result panels | `11-cards` |

Also note the matching `ui-animations/` category (same component names, e.g. `tabs`,
`dropdown-menus`, `bar-charts`) and, for composed surfaces, the `ui-components/` category
(`Modals`, `Tables`, `Sidebars`, `Application Shells`, …):
`jq -r '[.[].category]|unique[]' library/<lib>/prompts.json`.

Keep a table: component → file(s) → call-site count → category (micro-interaction /
animation / component).

### 3. Foundations review
For each inventoried component pick the foundation categories that plausibly govern it
(text/typography: 01–04, 07; layout/hierarchy: 05–06, 19–20, 23; colour/contrast: 08–09, 14;
controls: 10–13, 15; motion: 16–18; images: 21; process: 22, 24). Token-level rules (type
scale, fonts, palette, shade scale, depth) only matter for roles the system grade left
undefined or that fail a threshold. Frame each surface first with the UX laws that govern it
(`ux-principles.md` §3). List candidate rules with:

```sh
jq -r '.[] | select(.category=="press-feedback") | "\(.path)\t\(.title)"' library/ui-foundations/prompts.json
```

Read only the matched rules (by `path`, as above). Each has a **Diagnose applicability** section: follow it and
classify every instance as **confirmed issue / already working / not applicable / unverified**,
with `file:line` evidence. Resemblance to the TypeUI demo is not evidence. Source inspection
alone cannot confirm contrast, rendered spacing or motion feel → mark *unverified* unless you
rendered it (use the `run` skill or Chrome if the user wants rendered checks).

### 3b. Composition rules
For composed surfaces (dialogs, menus, tables, toolbars, panels, shells) check
`layout-rules.md` first. For the full rule set and upstream values of one surface type:

```sh
jq -r '.[] | select(.category=="Modals") | .prompt' library/ui-components/prompts.json \
  | grep -oE '\*\*[^*]+ rule\.\*\*[^*]+' | sort | uniq -c | sort -rn
```

Rules repeated across prompts (button/input padding, select chevron gap, concentric nested
radius, input surface tint, mobile layout/stacking order, bounded dialog width) are the
relationships to check; their pixel values are the upstream fallback. Same classification and
precedence as step 3.

### 4. Micro-interaction proposals
Only where a user action currently lacks feedback, recoverability or state clarity.
For the component's category, skim the prompts (titles are truncated, so read the first line):

```sh
jq -r '.[] | select(.category=="buttons") | "\(.path)\t\(.prompt|split("\n")[0])"' library/micro-interactions/prompts.json
```

For motion on that component (hover, enter/exit, value change, chart draw-in), also skim
`ui-animations/`. Its animated properties and enter/exit pairing apply as is; its durations and
curves apply only where the project has no motion tokens (tag `upstream`):

```sh
jq -r '.[] | select(.category=="tabs") | "\(.path)\t\(.prompt|split("\n")[0])"' library/ui-animations/prompts.json
```

Pick at most one pattern per component, at most ~8 across the review (both libraries together). For each proposal state:
the real user moment it serves (e.g. "export takes 4–10 s, button gives no sign"), the matched
prompt path, how it maps onto the existing motion tokens, and the reduced-motion behaviour.
In the restrained register reject decoration: no animation on actions that are already
instant and unambiguous, no shake/celebration on serious or data-integrity flows unless the
product already does it. In the expressive register, decorative recipes (carousels, image
cards, border effects, attention pulse) are fair game, still with reduced-motion handling and
at most one attention effect per view.

### 5. Report
Write one Markdown file (default `UI-REVIEW.md` at the target root, or where the user says):

1. Scope, stack, design-system source, what was rendered vs only read.
2. Inventory table.
3. Findings, ranked (confirmed issues first): rule id · component · `file:line` · problem ·
   smallest fix in the project's own vocabulary.
4. Micro-interaction proposals, ranked by user value; each with effort (S/M/L).
5. Contrast table: element · foreground · background · ratio (computed from the actual values,
   not rounded up) · requirement · pass/fail.
6. System grade and every `upstream` value used (role · value · source prompt), plus conflicts
   between TypeUI and the system.
7. Unverified checks, including viewports that couldn't be rendered.

Reply in chat with the top three findings, top three proposals, and the report path.

### 6. Apply (only on request)
One finding or proposal at a time. Re-read its prompt and follow its
**Correct confirmed issues only** and **Verification** sections. Smallest change,
existing components and tokens first, `upstream` values only for undefined roles, no new
libraries. Report what was verified and what wasn't.

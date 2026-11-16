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

### 2. Inventory and matching
Works the same on a codebase, a single-file artifact or rendered HTML. Match by **what an
element does**, never by its name: `Sheet`, `Popover`, `CommandK`, a bare `<div>` with a
click handler are all classified by behaviour. Evidence, in order: ARIA role and state
attributes (`role="dialog"`, `aria-expanded`, `aria-selected`), event handlers and state
(open/close, selected index, drag), DOM shape, then name as a hint only.

1. **List the interactive and data-bearing elements**: component definitions and their call
   sites in a codebase; distinct repeated structures in an artifact.
2. **Assign one or more roles** from the table. A composite gets every role it contains: a
   combobox is *text input + overlay menu + list*; a data table with row menus and pagination
   is *table + overlay menu + segmented group + checkbox*; a stepper wizard is *progress +
   tabs/navigation + form*. Variants keep the base role (a split button is *button + overlay
   menu*).
3. **Pull every library column for each role.** Category values are exact `jq` keys.

| Role (what it does) | `micro-interactions` | `ui-animations` | `ui-components` | foundations |
| --- | --- | --- | --- | --- |
| triggers an action (button, icon button, FAB, copy/submit) | `buttons` | `buttons`, `solid-buttons`, `icon-buttons`, `icon-only-buttons`, `other` | — | 11, 12, 13, 15 |
| text entry (input, textarea, search, number, password, tag) | `inputs` | `inputs`, `text-inputs`, `fields`, `form-fields` | `Modals` (field rules) | 09, 10, 11 |
| chooses a state (checkbox, radio, switch, segmented, select) | `selection-controls` | `checkboxes`, `radio-buttons`, `toggles` | `Dropdowns` | 09, 10, 12, 14 |
| opens a blocking layer (dialog, confirm, wizard step) | `modals` | `modals`, `dialogs`, `onboarding-modals` | `Modals` | 16, 19, 20 |
| opens an edge panel (drawer, sheet, side panel, mobile nav) | `drawers` | `drawers`, `side-drawers`, `nav-drawers`, `app`, `mobile-hamburger-menu` | `Drawers`, `Sidebars` | 16, 20 |
| opens an anchored menu (dropdown, popover, context menu, combobox list) | `navigation` | `dropdown-menus` | `Dropdowns` | 16, 19, 20 |
| explains on hover/focus (tooltip, hint) | `tooltips` | `tooltips` | — | 16, 18 |
| transient feedback (toast, snackbar) | `toasts` | `toasts`, `toast-notifications` | `Widgets` | 14, 16 |
| persistent notice (callout, inline alert, banner) | — | — | `Promotional Banners`, `Widgets` | 06, 08, 14 |
| labels a status (badge, pill, tag, legend/key) | — | — | `Tables` (status badge rule) | 08, 14 |
| expands/collapses content (disclosure, accordion, "show more") | `lists` | `accordion-gallery` | — | 16, 18 |
| uploads a file (dropzone, file picker) | `buttons` | — | `Modals` (dropzone rules) | 10, 12 |
| spatial canvas (map, plot area) with clickable markers | — | — | — (search *marker*, *map*) | 12, 13, 14 |
| moves between views (tabs, nav bar, breadcrumbs, pagination, sidebar nav) | `navigation` | `tabs`, `hide-on-scroll-bar` | `Application Navbars`, `Sidebars`, `Application Shells` | 06, 12, 13 |
| shows rows of records (list, table, feed, reorderable) | `lists` | `lists`, `list-items`, `drag-to-reorder-list` | `Tables` | 02, 04, 05 |
| sets a continuous value (slider, range, stepper) | `sliders` | — | — | 12, 15 |
| groups content into a unit (card, tile, result panel, KPI) | `cards` | `cards`, `grid-of-cards`, `card-images` | `Widgets`, `Product Cards` | 05, 06, 19, 24 |
| shows a changing figure (counter, KPI value, price) | — | `numbers` | `Widgets` | 04 |
| shows progress or quantity (progress bar, gauge, chart) | `buttons` (loading) | `progress-bars`, `radial-gauges`, `bar-charts`, `line-charts`, `pie-charts`, `donut-charts` | `Widgets` | 08, 14 |
| shows media (image, gallery, carousel, avatar) | — | `carousels`, `card-images`, `accordion-gallery` | — | 21 |
| page frame or section (shell, hero, auth, empty/error page) | — | — | `Application Shells`, `Login Pages`, `404 Pages`, … | 05, 06, 22–24 |

Foundation numbers are folder prefixes (`jq -r '.[] | select(.path|startswith("16-")) | .path'`); text,
alignment and colour (01–03, 07, 08) apply to everything with text.

4. **No row fits, or the fit is loose:** search the prompt text across all libraries by the
   behaviour's keywords and take the closest hits, recording them as *loose*:

```sh
for l in library/*; do jq -r --arg q 'combobox|autocomplete' \
  '.[] | select(.prompt|test($q;"i")) | "\(input_filename|split("/")[-2])\t\(.path)\t\(.title)"' $l/prompts.json; done
```

Keep the inventory table: element · `file:line` · call sites · roles · matched categories ·
match strength (*direct* / *composite* / *loose*). Loose matches go into the report's
unverified section, not into confirmed findings.

### 3. Foundations review
For each inventoried component pick the foundation categories that plausibly govern it
(text/typography: 01–04, 07; layout/hierarchy: 05–06, 19–20, 23; colour/contrast: 08–09, 14;
controls: 10–13, 15; motion: 16–18; images: 21; process: 22, 24). Token-level rules (type
scale, fonts, palette, shade scale, depth) only matter for roles the system grade left
undefined or that fail a threshold. Frame each surface first with the UX laws that govern it
(`ux-principles.md`, first part "UX Laws", §3 "The 30 Laws"). List candidate rules by the
folder numbers from the step 2 table:

```sh
jq -r '.[] | select(.path|test("^(12|13|15)-")) | "\(.path)\t\(.title)"' library/ui-foundations/prompts.json
```

Read only the matched rules, and only the parts that matter (the rest is boilerplate):

```sh
jq -r '.[] | select(.path=="13-focus-visible/01-focus-visible.md").prompt' library/ui-foundations/prompts.json \
  | awk '/^## (Where this principle applies|Diagnose|Correct|Verification)/{p=1} /^## (My task|What the example|Report)/{p=0} p'
```

 Each has a **Diagnose applicability** section: follow it and
classify every instance as **confirmed issue / already working / not applicable / unverified**,
with `file:line` evidence. Resemblance to the TypeUI demo is not evidence. Source inspection
alone cannot confirm contrast, rendered spacing, motion feel, visible focus or keyboard
reachability → mark *unverified* unless you
rendered it (use the `run` skill or Chrome if the user wants rendered checks).

### 3b. Composition rules
For composed surfaces (dialogs, menus, tables, toolbars, panels, shells) check
`layout-rules.md` first. For the full rule set and upstream values of one surface type:

```sh
jq -r '.[] | select(.category=="Modals") | .prompt' library/ui-components/prompts.json \
  | grep -oE '\*\*[^*]+ rule\.\*\*' | sort | uniq -c | sort -rn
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

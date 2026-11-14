---
name: ui-detail-review
description: >-
  Review an existing UI codebase against the TypeUI best-practice prompt
  libraries (24 UI-foundation principles, 113 micro-interactions): inventory
  the components, match each to the principles and interaction patterns that
  govern it, classify findings with file:line evidence, and propose a short,
  ranked set of micro-interactions. Review-only by default; applies accepted
  fixes one at a time on request. Use for "UI/UX review of this repo",
  "polish the details", "check this against TypeUI", "what micro-interactions
  would help here", "run the foundations over these components". Not for
  redesigns or hand-off specs (use ui-handoff-spec) or for building new UI.
---

# UI detail review

Source library: `library/` next to this file — verbatim TypeUI captures (2026-11-13,
© Bergside LLC / TypeUI, private reference: never edit, publish or paste them into the target
repo or the report). `library/ui-foundations/` and `library/micro-interactions/` each hold a
`README.md` index and a `prompts.json` (`category`, `title`, `path`, `prompt`); the prompt
text lives only in the JSON. Read one rule with
`jq -r '.[] | select(.path=="16-interruptible-motion/03-popover.md").prompt' <lib>/prompts.json`.
To refresh, replace a folder's two files wholesale from a new capture.
The `typeui` MCP (`typeui_get_section_prompt`) is a fallback only.

Bundled thresholds (from TypeUI fundamentals, MIT, typeui.sh): `accessibility.md` (WCAG
contrast math, non-text 3:1, colour-as-information, focus, keyboard, motion, targets) and
`ux-principles.md` (the 9-state control contract, hover/press techniques). Use them to decide
pass/fail where a foundation prompt describes the fix but not the threshold. Both are long
(`ux-principles.md` ~84 KB): `grep -n '^#'` and read only the section you need.

## Precedence

1. The target's own design system wins over every TypeUI value: `DESIGN.md`,
   token files, Tailwind/theme config, a `typeui-design-system` skill, component library.
   TypeUI numbers are teaching examples; the *relationship* a rule defines is what applies.
2. Accessibility thresholds win over design conventions; report the conflict, don't silently pick.
3. Never invent tokens, colours or a new motion language. Missing value → reuse an existing role and
   list it under "values the system doesn't define" (pattern: `typeui-sandbox/AUDIT.md`).

## Workflow

### 1. Scope and system
- Confirm the scope (repo, app, route or component set). Whole-repo is fine for inventory;
  findings should stay within what you can actually read.
- Identify stack, styling approach, motion system, and the design-system source of truth.
  Note `prefers-reduced-motion` handling and the focus-ring convention once, globally.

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

Keep a table: component → file(s) → call-site count → category.

### 3. Foundations review
For each inventoried component pick the foundation categories that plausibly govern it
(text/typography: 01–04, 07; layout/hierarchy: 05–06, 19–20, 23; colour/contrast: 08–09, 14;
controls: 10–13, 15; motion: 16–18; images: 21; process: 22, 24). List candidate rules with:

```sh
jq -r '.[] | select(.category=="press-feedback") | "\(.path)\t\(.title)"' library/ui-foundations/prompts.json
```

Read only the matched rules (by `path`, as above). Each has a **Diagnose applicability** section: follow it and
classify every instance as **confirmed issue / already working / not applicable / unverified**,
with `file:line` evidence. Resemblance to the TypeUI demo is not evidence. Source inspection
alone cannot confirm contrast, rendered spacing or motion feel → mark *unverified* unless you
rendered it (use the `run` skill or Chrome if the user wants rendered checks).

### 4. Micro-interaction proposals
Only where a user action currently lacks feedback, recoverability or state clarity.
For the component's category, skim the prompts (titles are truncated, so read the first line):

```sh
jq -r '.[] | select(.category=="buttons") | "\(.path)\t\(.prompt|split("\n")[0])"' library/micro-interactions/prompts.json
```

Pick at most one pattern per component, at most ~8 across the review. For each proposal state:
the real user moment it serves (e.g. "export takes 4–10 s, button gives no sign"), the matched
prompt path, how it maps onto the existing motion tokens, and the reduced-motion behaviour.
Reject decoration: no animation on actions that are already instant and unambiguous,
no shake/celebration on serious or data-integrity flows unless the product already does it.

### 5. Report
Write one Markdown file (default `UI-REVIEW.md` at the target root, or where the user says):

1. Scope, stack, design-system source, what was rendered vs only read.
2. Inventory table.
3. Findings, ranked (confirmed issues first): rule id · component · `file:line` · problem ·
   smallest fix in the project's own vocabulary.
4. Micro-interaction proposals, ranked by user value; each with effort (S/M/L).
5. Contrast table: element · foreground · background · ratio (computed from the actual values,
   not rounded up) · requirement · pass/fail.
6. Values the design system doesn't define; conflicts between TypeUI and the system.
7. Unverified checks, including viewports that couldn't be rendered.

Reply in chat with the top three findings, top three proposals, and the report path.

### 6. Apply (only on request)
One finding or proposal at a time. Re-read its prompt and follow its
**Correct confirmed issues only** and **Verification** sections. Smallest change,
existing components and tokens, no new libraries. Report what was verified and what wasn't.

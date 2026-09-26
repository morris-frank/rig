---
name: mario-tool-branding
description: >-
  Name an internal CLI after a recognizable Mario-universe character, place,
  object, or concept and create its matching Soilytix pixel-vector icon and
  terminal banner mascot. Also use when the user supplies a Mario name and asks
  for its icon. Do not use for customer-facing naming or generic brand work.
---

# Mario tool branding

Produce one practical internal CLI name and its finished pixel-vector assets.
The user's instructions override this skill. Work autonomously when the CLI's
purpose is discoverable from the request or repository; ask one short question
only when there is no usable product context.

## 1. Understand and name the CLI

Capture its main job, primary object, and the quality the name should evoke.
Inspect the target repository when available; do not invent capabilities.

Read `references/mario-names.md`. Select by semantic fit, recognizability, then
distinctness from existing internal tools. Check sibling repositories and
`brand/icon/` filenames before deciding.

- Keep a user-supplied name.
- Prefer one strong, recognizable name; use a lowercase kebab-case slug.
- Avoid obscure lore, antagonists for trusted workflows, and conflicting
  metaphors.
- State: `<Name> fits because <functional metaphor>`.

This is an internal codename system, not public trademark clearance.

## 2. Establish the visual metaphor

Use the named entity's most recognizable original silhouette, pose, facial
features, colors, or object. Preserve those identifying traits while adapting
the subject to the CLI's function. At 32 px it must still answer “what is
that?” Keep one dominant, text-free subject.

Canonical references live in:

```text
~/code/morris-frank/vault/brand/icon/
```

Inspect sibling assets and `~/code/morris-frank/vault/DESIGN.md` first. Use the
current Obsidian base (`#29332E`) and current project tokens rather than
hard-coding a stale palette.

## 3. Render one pixel-vector source

Use SVG directly; do not use image generation. The icon, banner sprite, and
terminal mascot are the same pixel-vector character, merely exported at
different sizes. Do not invent a separate Unicode mascot or a second mascot
concept.

Author the source with:

- a 32×32 `viewBox`;
- a rounded Obsidian tile: `<rect width="32" height="32" rx="5" fill="#29332e"/>`;
- integer-aligned paths and rectangles;
- `shape-rendering="crispEdges"` on the character;
- coarse, visibly pixelated geometry and limited tonal steps;
- a silhouette and feature placement deliberately close to the recognizable
  original character, not a generic themed substitute;
- no text, watermark, gradients, blur, or anti-aliased character edges.

Also create a transparent character-only SVG and a 512 px transparent PNG
preview when the source includes the tile separately. Rasterize exports with
nearest-neighbour scaling so pixels remain crisp.

## 4. Derive the CLI banner mascot

Derive both the banner and terminal mascot from the exact same character grid.
The banner sprite is the canonical terminal mascot; all terminal-facing
documentation must say so. Use exactly 12 columns by 7 rows, preserving the
character's dominant silhouette. The only bytes are `h`, `m`, `s`, and `.` for
highlight, mid, shadow, and empty. Mixed vertical pixels use the upper tone as
foreground and lower tone as background on `▀`.

Read the target CLI's live theme when available. Otherwise use the current
tokens from `DESIGN.md` and label the palette proposed. Generate the preview
with the bundled `scripts/render-banner-preview.sh`, passing the target Go
theme file or a palette file as appropriate. Preview with the real half-block
renderer when possible.

Save seven quoted, comma-terminated rows that can be pasted into a Go string
array. Do not create separate `terminal-mascot-unicode`, Nerd Font, or ANSI
artifacts: the sprite itself is the mascot, and the CLI renderer owns its
fallback and color treatment.

## 5. Save deliverables

Canonical location:

```text
~/code/morris-frank/vault/brand/icon/
```

Use these names:

```text
<slug>-on-obsidian-1024.svg
<slug>-on-obsidian-1024.png
<slug>-on-obsidian-512.png
<slug>-on-obsidian-128.png
<slug>-character.svg
<slug>-character-512.png
<slug>-banner.txt
<slug>-banner-preview.png
<slug>-banner-palette.txt       # only when colors are proposed
```

Because a vector source is created, generate the 1024, 512, and 128 px icon
family. Do not overwrite a different existing asset; use `-v2` and report it.

## 6. Verify before reporting

Every requested file must exist. Inspect the SVG and every final image visually
at native size and as a small thumbnail. Verify:

```sh
xmllint --noout FILE.svg
magick identify -format '%f %wx%h opaque=%[opaque] corner=%[pixel:p{0,0}]\n' FILE.png
```

Confirm the character remains recognizable, strongly pixelated, centered, and
distinct from sibling icons. Confirm the banner has seven rows, each row has
12 bytes, and every byte is one of `.hms`. Confirm the preview uses live or
explicitly proposed colors.

Report the chosen name, one-sentence rationale, and clickable absolute paths to
the final assets. Show the primary image inline and keep the reply concise.

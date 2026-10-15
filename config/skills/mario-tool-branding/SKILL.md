---
name: mario-tool-branding
description: >-
  Name an internal CLI after a recognizable Mario-universe character, place,
  object, or concept and create its matching Soilytix pixel-vector icon and
  terminal mascot (.mascot.toml). Also use when the user supplies a Mario name and asks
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
$SOILYTIX_VAULT/team/brand/icon/
```

`brand/` lives in `team/`, the vault's Soilytix/vault checkout (not
`private/`); with `$SOILYTIX_VAULT` unset, use `$MARIO_VAULT_DIR`.
Inspect sibling assets and `$SOILYTIX_VAULT/team/DESIGN.md` first. Use the
current Obsidian base (`#29332E`) and current project tokens rather than
hard-coding a stale palette.

## 3. Render one pixel-vector source

Use SVG directly; do not use image generation. The icon and every terminal
mascot version depict the same character; do not invent a second mascot concept.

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

## 4. Write the terminal mascot file

Every mascot is one standalone file, `<slug>.mascot.toml`, holding all its
terminal versions: symbols, layout, colours and animation. The format is
specified in the docstring of the renderer, which is the only spec:

```text
$SOILYTIX_VAULT/team/brand/icon/render-terminal-mascots.py
```

Read it, and one or two sibling `*.mascot.toml` files, before writing. In short:
top-level `name` (= filename), `source` and a `[palette]` of single-character
keys (`.` is transparent), then one `[[version]]` per rendering,
in display order. A version is `kind = "pixels"` (rows of palette keys, drawn as
`render = "block" | "half" | "sextant" | "octant"`) or `kind = "glyphs"` (literal
characters coloured by `default`/`fg`). `frames` is a list of frames, or the name
of another version to reuse; two or more frames plus `fps` animate, `sequence`
orders them (holds, blinks) and glyph `frame_fg` recolours per frame. The page
behind a mascot is always the Soilytix TUI page, so the file carries no background.

- The first version is `banner`: 12 columns by 7 rows of `h`, `m`, `s`, `.`
  (highlight, mid, shadow, empty), derived from the icon's pixel grid. Its rows
  are quoted and comma-terminated, so they paste straight into a Go string array.
  Go CLIs draw it with `▀` half blocks, upper tone as foreground, lower as background.
- Add further versions only when asked or clearly useful: `nes`/`mini` pixel art,
  `sext`/`oct` (reuse a pixel version's frames with a packed render), or glyph
  versions such as `dots` (braille) and `chibi` (box drawing).
- Colours are the character's own recognizable colours; they need not be
  Soilytix tokens. When the target Go CLI has a live theme, preview the banner
  with it.
- Do not create separate banner, palette, Unicode, Nerd Font or ANSI files: the
  mascot file is the whole terminal deliverable, and the CLI renderer owns its
  fallback and colour treatment.

Preview a pixel version as a PNG (all frames side by side) with the bundled
script, and glyph versions in the terminal:

```sh
scripts/render-mascot-preview.py <slug>.mascot.toml banner /tmp/<slug>-banner.png [--go-theme theme.go]
$SOILYTIX_VAULT/team/brand/icon/render-terminal-mascots.py <slug>
```

## 5. Save deliverables

Canonical location:

```text
$SOILYTIX_VAULT/team/brand/icon/
```

Use these names:

```text
<slug>-on-obsidian-1024.svg
<slug>-on-obsidian-1024.png
<slug>-on-obsidian-512.png
<slug>-on-obsidian-128.png
<slug>-character.svg
<slug>-character-512.png
<slug>.mascot.toml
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
distinct from sibling icons. Confirm the mascot file loads and lists its
versions (`render-terminal-mascots.py --list`), that the `banner` version has
seven rows of 12 bytes from `.hms`, and inspect the PNG preview of every pixel
version.

Report the chosen name, one-sentence rationale, and clickable absolute paths to
the final assets. Show the primary image inline and keep the reply concise.

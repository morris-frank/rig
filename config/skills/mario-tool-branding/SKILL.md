---
name: mario-tool-branding
description: >-
  Name an internal tool after a recognizable Mario-universe character, place,
  object, or concept and create its matching Soilytix app icon. Trigger when the
  user asks for a name and icon together, asks to brand or codename an internal
  app, or wants another icon in the existing Mario/Luigi/Yoshi, shaded pixel-art,
  or on-Obsidian family. Also use when the user supplies a chosen Mario name and
  asks only for its icon. Do not use for customer-facing product naming or for
  generic brand identity work unrelated to this internal-tool system.
---

# Mario tool branding

Produce one practical internal-tool name and its finished icon assets. The
user's instructions override this skill. Work autonomously when the tool's
purpose is discoverable from the request or repository; ask one short question
only when there is no usable product context.

## 1. Understand the tool

Capture its main job in one concrete phrase, its primary object, and the quality
the name should evoke. Inspect the target repository when available. Do not
invent capabilities from the requested name alone.

## 2. Choose the name

Read `references/mario-names.md`. Select by semantic fit, then recognizability,
then distinctness from existing internal tools. Check sibling repositories and
current `brand/icon/` filenames before deciding.

- If the user supplied a name, keep it and skip selection.
- Prefer one strong name. Give alternatives only when two candidates are truly
  tied or the user asks for options.
- Use the canonical display name for the explanation and a lowercase kebab-case
  slug for files and repositories.
- Avoid obscure lore, antagonists for trusted workflows, and names whose obvious
  metaphor conflicts with the tool.
- State the mapping in one sentence: `<Name> fits because <functional metaphor>`.

This is an internal codename system. Do not present the choice as a trademark or
public brand clearance.

## 3. Establish the visual metaphor

Use the named entity's most recognizable silhouette, pose, object, or behavior,
adapted to the tool's job. Keep one dominant subject. At 32 px, the icon must
still answer “what is that?” without text.

Canonical references live in:

```text
~/code/morris-frank/vault/brand/icon/
```

Inspect the current assets before prompting. Prefer these style anchors when
present:

- `granular-on-obsidian-1024.png` — shaded pixel cells and spacing
- `vault-on-obsidian-1024.png` — bone/mint construction
- `terraform-on-obsidian-1024.png` — product-specific accent color
- `mario-on-obsidian.svg` — minimal vector construction
- `yoshi-on-obsidian.svg` — character-vector construction

Read `~/code/morris-frank/vault/DESIGN.md` for current tokens. The stable base is
Obsidian `#29332E`; use the current file rather than copying the rest of the
palette into this skill.

## 4. Render the icon

### Shaded raster — default

Use the built-in image-generation tool and its `imagegen` skill. Each requested
asset gets its own generation call. Reference images are style inputs, never
edit targets unless the user asks to change one.

Prompt for:

- square app icon, 1024×1024;
- full-bleed Obsidian background during generation;
- a centered subject occupying roughly 58–64% of width and height;
- coarse, crisp pixel geometry with gentle cell-by-cell tonal shading;
- one dominant silhouette, generous breathing room, no text or watermark;
- project-relevant colors from `DESIGN.md`, with a recognizable external-tool
  accent allowed when appropriate;
- no rounded corners, transparency, checkerboard, or border in the generated
  image—the deterministic export step owns those.

Save the generated result under `$CODEX_HOME` first, then export the project
asset. Never report the generated-cache path as the deliverable.

Apply the standard mask after resizing:

```sh
magick GENERATED.png -resize 1024x1024\! /tmp/ICON_SLUG-1024.png
magick -size 1024x1024 xc:black -fill white \
  -draw 'roundrectangle 0,0 1023,1023 144,144' /tmp/ICON_SLUG-mask.png
magick /tmp/ICON_SLUG-1024.png /tmp/ICON_SLUG-mask.png \
  -alpha off -compose CopyOpacity -composite OUTPUT.png
```

### Pixel vector — when requested or clearly simpler

Author SVG directly. Use a 32×32 viewBox, a `<rect width="32" height="32"
rx="5" fill="#29332e"/>`, integer-aligned paths/rectangles, and
`shape-rendering="crispEdges"` on the mark. Keep rounded corners smooth in PNG
exports by rasterizing the background separately and compositing a
nearest-neighbour-scaled mark.

For a transparent character/mark, also create `<slug>.svg` without the tile
and a 512 px transparent PNG preview.

### Terminal banner sprite — for CLI tools

When the branded tool is a CLI, also derive a compact banner sprite from the
same dominant silhouette. Use exactly 12 columns by 7 rows so a half-block
renderer can preserve square source pixels in four terminal lines. The only
bytes are `h` (highlight), `m` (mid tone), `s` (shadow), and `.` (empty); these
name tones rather than fixed colours. In Mario's renderer they map to
`MarkHighlight`, `MarkMid`, and `MarkShadow` on `theme.Profile`; mixed vertical
pixels use the upper tone as foreground and the lower tone as background on a
`▀`. Read the target's current theme rather than copying colour values into the
sprite or this skill.

Save seven quoted, comma-terminated rows that can be pasted directly into a Go
string array. Generate `<slug>-banner-preview.png` with the bundled
`scripts/render-banner-preview.sh`. Pass the target's Go theme file when the
preview represents live renderer colours. For a deliberately differentiated
palette, choose existing tokens from the vault's `DESIGN.md`, save them as
`highlight=`, `mid=`, `shadow=`, and `background=` in
`<slug>-banner-palette.txt`, and pass that file instead. Treat such a
preview as proposed until the target renderer is wired to those colours. Use
the intended terminal background when known, otherwise Obsidian `#29332E`.
Also preview with the target CLI's real half-block renderer when it can accept
the candidate sprite.

### Terminal mascot — for CLI tools and terminal-facing status surfaces

When the branded tool has a terminal UI, also propose a compact terminal mascot
using the same dominant silhouette and functional metaphor. For a note taker,
the current concept is **Toadette Terminal**: an approachable pink-capped note
keeper holding one note card, with Soilytix Lime as the primary terminal accent.

Produce three equivalent renderings, ordered by reliability:

1. **Full-Unicode fallback** — plain Unicode box-drawing, block, shade, and
   braille characters only when they preserve one terminal cell per character.
   Keep it legible in a default monospace terminal with no special font and no
   colour support. Include a one-line and a compact multi-line form when useful.
2. **Nerd Font enhancement** — an optional single-cell or fixed-width glyph
   treatment using a named Nerd Font glyph. Record the codepoint and expected
   width. Never make Nerd Font support a layout requirement, and do not use a
   wide emoji glyph in a line-stable status row.
3. **ANSI colour treatment** — apply the current primary brand colour to the
   mascot's mark, with a readable dark/background pairing and a monochrome
   fallback. Prefer named theme roles over raw escapes; when raw output is
   needed, provide both 16-colour ANSI and truecolour forms and reset styles at
   the end of every sample.

Read `DESIGN.md` before choosing colours. The default mapping is `brand-primary`
(`#8EDE3D`) for the mark, `brand-primary-deep` (`#779E29`) for darker ANSI
terminals, `text-on-dark` (`#F0EEE1`) for highlights, and `primary-dark-green`
(`#29332E`) for the intended dark background. Treat these as defaults: use the
target CLI's live theme when one exists, and label any design-only palette as
proposed. Keep the mascot text-free and compact enough for a terminal header,
prompt, status line, or help screen.

Save the terminal deliverable beside the other brand assets:

```text
<slug>-terminal-mascot-unicode.txt
<slug>-terminal-mascot-nerd-font.txt
<slug>-terminal-mascot-ansi.txt
<slug>-terminal-mascot-palette.txt
```

The palette file must name primary, deep, highlight, shadow, background, ANSI-16,
and truecolour values, and identify each value as live or proposed. When a target
CLI exists, also provide a tiny executable preview or captured sample using its
real renderer; do not claim terminal compatibility from a static string alone.

## 5. Name and save every deliverable

Canonical save location:

```text
~/code/morris-frank/vault/brand/icon/
```

App icon names:

```text
<slug>-on-obsidian-1024.png
<slug>-on-obsidian-512.png
<slug>-on-obsidian-128.png
<slug>-on-obsidian.svg          # only when a vector source exists
<slug>-banner.txt               # CLI tools only; 12x7 tone grid
<slug>-banner-preview.png       # CLI tools only; resolved colours
<slug>-banner-palette.txt       # only for proposed character colours
<slug>-terminal-mascot-unicode.txt    # CLI tools with terminal mascot
<slug>-terminal-mascot-nerd-font.txt  # optional Nerd Font enhancement
<slug>-terminal-mascot-ansi.txt       # ANSI 16-colour and truecolour forms
<slug>-terminal-mascot-palette.txt    # mascot colour mapping and provenance
```

Generate 1024 px by default. Add 512 and 128 px when the user requests an app
icon family, when sibling assets have those sizes, or when a vector source is
created. Do not overwrite an existing different asset; create `-v2` and say so.

## 6. Verify before reporting

Maintain a checklist of requested slugs; every slug must have a real file before
completion. Inspect every final image visually, not just the generated preview.
Verify:

```sh
magick identify -format '%f %wx%h opaque=%[opaque] corner=%[pixel:p{0,0}]\n' FILE
xmllint --noout FILE.svg   # SVG only
```

The 1024 raster must be 1024×1024, report `opaque=False`, and have a transparent
corner. Confirm the subject is centered, recognizable, distinct from sibling
icons, and matches the requested tool. For a banner sprite, confirm there are
seven rows, every decoded row is 12 bytes, every pixel is one of `.hms`, and
the preview reports the expected live or explicitly proposed colours. Inspect
the preview at native size and as a small thumbnail. Regenerate rather than
delivering a scope-mismatched image.

For a terminal mascot, verify the Unicode form renders without a special font,
the Nerd Font form records its glyph and expected cell width, ANSI output resets
style at the end of every sample, and the primary brand colour is present in the
palette. Check that fallback output remains readable with colour disabled and
that no emoji or other ambiguous-width glyph is used in a line-stable row.

Report the chosen name, its one-sentence rationale, and clickable absolute paths
to final assets. Show the primary image inline. Keep the reply concise.

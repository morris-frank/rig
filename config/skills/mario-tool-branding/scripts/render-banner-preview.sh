#!/usr/bin/env bash
set -euo pipefail

if [ "$#" -lt 3 ] || [ "$#" -gt 4 ]; then
  echo "usage: render-banner-preview.sh SPRITE OUTPUT THEME_GO_OR_PALETTE [BACKGROUND]" >&2
  exit 2
fi

sprite=$1
output=$2
palette=$3
background=${4:-#29332E}

tone() {
  sed -n "s/.*$1:.*Color(\"\(#[0-9A-Fa-f]\{6\}\)\").*/\1/p" "$palette" | head -n 1
}

highlight=$(tone MarkHighlight)
mid=$(tone MarkMid)
shadow=$(tone MarkShadow)
if [ -z "$highlight" ]; then
  highlight=$(sed -n 's/^highlight=\(#[0-9A-Fa-f]\{6\}\)$/\1/p' "$palette")
  mid=$(sed -n 's/^mid=\(#[0-9A-Fa-f]\{6\}\)$/\1/p' "$palette")
  shadow=$(sed -n 's/^shadow=\(#[0-9A-Fa-f]\{6\}\)$/\1/p' "$palette")
  palette_background=$(sed -n 's/^background=\(#[0-9A-Fa-f]\{6\}\)$/\1/p' "$palette")
  if [ "$#" -eq 3 ] && [ -n "$palette_background" ]; then
    background=$palette_background
  fi
fi
if [ -z "$highlight" ] || [ -z "$mid" ] || [ -z "$shadow" ]; then
  echo "render-banner-preview: could not read three tones from $palette" >&2
  exit 1
fi

cell=48
row_number=0
draw=()
while IFS= read -r quoted; do
  row=${quoted#\"}
  row=${row%\",}
  if [ "${#row}" -ne 12 ] || [[ "$row" == *[!.hms]* ]]; then
    echo "render-banner-preview: row $((row_number + 1)) is not a 12-byte .hms row" >&2
    exit 1
  fi
  for ((column = 0; column < 12; column++)); do
    pixel=${row:column:1}
    case "$pixel" in
      h) colour=$highlight ;;
      m) colour=$mid ;;
      s) colour=$shadow ;;
      .) continue ;;
    esac
    x0=$((column * cell))
    y0=$((row_number * cell))
    x1=$((x0 + cell - 1))
    y1=$((y0 + cell - 1))
    draw+=( -fill "$colour" -draw "rectangle $x0,$y0 $x1,$y1" )
  done
  row_number=$((row_number + 1))
done < "$sprite"

if [ "$row_number" -ne 7 ]; then
  echo "render-banner-preview: got $row_number rows, want 7" >&2
  exit 1
fi

# The Go renderer pairs the odd seventh row with a blank eighth row.
magick -size 576x384 "xc:$background" "${draw[@]}" "$output"
printf '%s\n' "highlight=$highlight mid=$mid shadow=$shadow background=$background output=$output"

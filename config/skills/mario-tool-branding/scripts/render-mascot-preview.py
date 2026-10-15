#!/usr/bin/env python3
"""Render a pixel version of a <slug>.mascot.toml to a PNG preview, all frames side by side.

usage: render-mascot-preview.py MASCOT.toml VERSION OUTPUT.png [--go-theme THEME.go] [--light]

--go-theme overrides h/m/s with a Go CLI theme's MarkHighlight/MarkMid/MarkShadow colours.
"""
import argparse, re, subprocess, tomllib
from pathlib import Path

p = argparse.ArgumentParser()
p.add_argument("mascot"); p.add_argument("version"); p.add_argument("output")
p.add_argument("--go-theme"); p.add_argument("--light", action="store_true"); p.add_argument("--cell", type=int, default=24)
a = p.parse_args()
data = tomllib.loads(Path(a.mascot).read_text())
versions = {v["name"]: v for v in data["version"]}
v = versions[a.version]
if v["kind"] != "pixels":
    raise SystemExit(f"{a.version} is a glyphs version; preview it with render-terminal-mascots.py")
frames = v["frames"] if isinstance(v["frames"], list) else versions[v["frames"]]["frames"]
palette = data.get("palette", {}) | v.get("palette", {})
page = "#F3F7F2" if a.light else "#171916"  # Soilytix TUI page, dark or light
if a.go_theme:
    theme = Path(a.go_theme).read_text()
    for key, tone in (("h", "MarkHighlight"), ("m", "MarkMid"), ("s", "MarkShadow")):
        if hit := re.search(tone + r'.*Color\("(#[0-9A-Fa-f]{6})"\)', theme):
            palette[key] = hit.group(1)
c, h, w = a.cell, len(frames[0]), len(frames[0][0])
draw = []
for i, frame in enumerate(frames):
    for y, row in enumerate(frame):
        for x, k in enumerate(row):
            if k != ".":
                x0, y0 = (i * (w + 1) + x) * c, y * c
                draw += ["-fill", palette[k], "-draw", f"rectangle {x0},{y0} {x0 + c - 1},{y0 + c - 1}"]
size = f"{(len(frames) * (w + 1) - 1) * c}x{h * c}"
subprocess.run(["magick", "-size", size, f"xc:{page}", *draw, a.output], check=True)
print(f"{a.output} {size} frames={len(frames)} page={page}")

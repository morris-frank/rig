#!/usr/bin/env python3
"""iterm-profiles -- generate iTerm2 dynamic profiles from colour presets.

Colour presets in iTerm2 are flat: one set of colours, blind to macOS
appearance. Only *profiles* carry "(Light)"/"(Dark)" pairs and switch
themselves when the system flips. So identity (which scope / which agent) is
expressed as a profile, never as a preset override, and the light/dark
decision belongs entirely to iTerm2 -- no script ever reads
AppleInterfaceStyle.

Switching profiles mid-session applies *every* key, not just colours, and the
base profiles disagree on font, rows, transparency and status bar. A switch
must therefore stay inside one lineage, so each identity is emitted once per
lineage as a child that overrides colours and inherits the rest:

    Claude, Codex, Soilytix                    -> parent "Hotkey Window"
    Claude (Window), Codex (Window), ...       -> parent "Default"

Emitters pick the lineage from $ITERM_PROFILE (see iterm-location.zsh and
~/.claude/hooks/iterm-agent-state.sh).

Non-colour keys already in a generated file -- fonts, Initial Text -- are
round-tripped, so this is safe to re-run. GUIDs are
kept where a profile already exists and derived from the name otherwise, so
open windows keep working.
"""

from __future__ import annotations

import json
import plistlib
import subprocess
import sys
import uuid
from pathlib import Path

REPO = Path(__file__).resolve().parent.parent.parent
PLIST = REPO / ".config/iterm2/com.googlecode.iterm2.plist"
OUTDIR = REPO / "Library/Application Support/iTerm2/DynamicProfiles"

# suffix -> parent profile. The unsuffixed name stays on Hotkey Window: that
# is where these profiles have always lived and what open tabs refer to.
LINEAGES = [("", "Hotkey Window"), (" (Window)", "Default")]

# identity -> (light preset, dark preset, extra keys for a fresh profile)
IDENTITIES = {
    "soilytix": ("Soilytix", "Soilytix Dark", {"Tags": ["Scope/Soilytix"]}),
    "claude": ("Claude Light", "Claude Dark", {}),
    "codex": ("Codex Light", "Codex", {}),
}

NS = uuid.UUID("6ba7b811-9dad-11d1-80b4-00c04fd430c8")

# Quiet chrome, identical for every identity and every lineage. These are
# *overrides* of the parent profile, so they have to be written into each
# child explicitly -- an absent key inherits, and the hand-maintained parents
# have historically disagreed (cursor guide on in light mode, transparency and
# blur on the hotkey lineage, mark indicators on everywhere). Transparency is
# the load-bearing one: with it on, every background colour is composited with
# the desktop, so brand Lime lands on screen as some other colour and the
# window, tab bar and status bar each pick up a different wash. Zero it and
# the whole surface is one solid profile background.
CHROME = {
    "Blur": False,
    "Initial Use Transparency": False,
    "Show Mark Indicators": False,
    "Show Offscreen Command line": False,
    "Show Offscreen Command line for Current Command": False,
    "Transparency": 0.0,
    "Use Cursor Guide": False,
    "Use Cursor Guide (Dark)": False,
    "Use Cursor Guide (Light)": False,
    # Session name only. The parents (and the old generated Claude profile)
    # also carried bit 1024 -- the "115X61" cell count -- which is noise in a
    # tab strip where every tab is a split-pane agent session anyway. What a
    # tab actually holds is written by the tab-state-aggregator instead.
    "Title Components": 2,
}

# Global prefs that are not profile keys and so cannot ride along in a dynamic
# profile. These are written into the plist itself, which iTerm2 rewrites from
# memory on quit -- so the patch only runs when iTerm2 is NOT running, and is
# skipped with a note otherwise.
PLIST_GLOBALS = {
    # The floating copy/share/bookmark toolbar that shell integration hangs off
    # every command block. It is meant to follow the selected command; in a
    # full-screen TUI it ends up drawn over several blocks at once, so it is off.
    "ShowButtonsForSelectedCommand": False,
    # Quiet the rules between panes: the Minimal theme's divider at its
    # faintest, one point wide.
    "minimalSplitPaneDividerProminence": 0.05,
    "splitPaneDividerWidth": 1,
}

# --- status bar ------------------------------------------------------------
#
# Generated here rather than copied out of a profile in the plist. It used to
# be hand-maintained in iTerm2's UI, but it cannot be any more: a component's
# colour is a fixed knob, so "colour by where you are" and "colour by how full
# the context is" have to be expressed as several components that differ only
# in colour, of which exactly one is ever non-empty. The layout drops empty
# components, so only the live one is drawn. Composing that by hand in a GUI is
# not maintainable; composing it from a table is.
#
# Text colours are the hard constraint: a component has ONE colour for both
# appearances, and the light (#FAF9F5/#F5F3EF) and dark (#262624/#29332E)
# grounds leave only a narrow band of mid-tones that clear ~3.5:1 on both.
# Every INK value below sits in that band. Brand Lime and Mint do not -- they
# are chip backgrounds, never ink -- so where you are is drawn as a filled
# chip with its own ink, which is legible in either appearance by construction
# and gives the status bar the same branded block the shell prompt carries.

BONE = "#F5F3EF"
OBSIDIAN = "#29332E"
LIME = "#8EDE3D"
MINT = "#1AB172"
SLATE = "#4A534D"

# Mid-tones, each ~3.3-3.9:1 against both the light and the dark ground.
INK_GREEN = "#5C9A26"   # lime family
INK_MINT = "#0F9A62"    # mint family -- "healthy"
INK_WARN = "#D96A22"    # warn family -- "getting full"
INK_RISK = "#E05138"    # "nearly out"
INK_MUTED = "#8A857C"

# Location chip: (user var, background, ink). The hooks set exactly one.
WHERE_CHIPS = [
    ("ccWhereSoilytix", LIME, OBSIDIAN),
    ("ccWhereMine", MINT, OBSIDIAN),
    ("ccWhereOther", SLATE, BONE),
]

# Gauge: (var stem, priority). Each gets an ok/warn/high triple; the statusline
# picks which one to fill, so the colour is the gradient.
GAUGES = [("ccCtx", 8), ("ccLimit", 6)]
GAUGE_INKS = {"Ok": INK_MINT, "Warn": INK_WARN, "High": INK_RISK}
# The bar glyphs are U+2588 block elements, so the component is pinned to a
# monospace font -- in the proportional UI font a partly-filled bar jitters.
GAUGE_FONT = "Menlo-Regular 11"

UI_FONT = ".AppleSystemUIFont 12"

ADVANCED = {
    "algorithm": 0,
    "auto-rainbow style": 0,
    # One of the rules this setup spends its time removing: the hairline
    # between the status bar and the terminal split the one continuous surface
    # the Minimal tab style otherwise gives.
    "draw separator between status bar and terminal": False,
    "font": UI_FONT,
    "remove empty components": True,
    "separator color 2": {"Alpha Component": 0.04, "Color Space": "sRGB",
                          "Red Component": 0.55, "Green Component": 0.55,
                          "Blue Component": 0.55},
}


def rgb(hexstr: str, alpha: float = 1.0) -> dict:
    h = hexstr.lstrip("#")
    r, g, b = (int(h[i:i + 2], 16) / 255 for i in (0, 2, 4))
    return {"Alpha Component": alpha, "Color Space": "sRGB",
            "Red Component": r, "Green Component": g, "Blue Component": b}


def swifty(expression, priority, ink, *, background=None, font=None,
           maxwidth=None, minwidth=0, resist=False) -> dict:
    knobs = {
        "base: priority": priority,
        "expression": expression,
        "minwidth": minwidth,
        "shared text color": rgb(ink),
    }
    if background:
        knobs["shared background color"] = rgb(background)
    if font:
        knobs["shared font"] = font
    if maxwidth:
        knobs["maxwidth"] = maxwidth
    if resist:
        knobs["base: compression resistance"] = 1
    return {"class": "iTermStatusBarSwiftyStringComponent",
            "configuration": {
                "knobs": knobs,
                "layout advanced configuration dictionary value": ADVANCED}}


def status_bar() -> dict:
    components = [
        swifty(f"\\(user.{var}?)", 10, ink, background=bg,
               minwidth=6, resist=True)
        for var, bg, ink in WHERE_CHIPS
    ]
    components.append(swifty("\\(user.ccMode?)", 9, INK_WARN))
    components.append(swifty("\\(user.ccName?)", 3, INK_MUTED, maxwidth=260))
    components.append({
        "class": "iTermStatusBarSpringComponent",
        "configuration": {
            "knobs": {"base: priority": 1, "minwidth": 8,
                      "shared text color": rgb(INK_MUTED)},
            "layout advanced configuration dictionary value": ADVANCED}})
    for stem, priority in GAUGES:
        for level, ink in GAUGE_INKS.items():
            components.append(
                swifty(f"\\(user.{stem}{level}?)", priority, ink,
                       font=GAUGE_FONT))
    components.append(swifty("\\(user.ccCost?)", 4, INK_MUTED))
    components.append(swifty("\\(user.ccModel?)", 2, INK_GREEN, maxwidth=200))
    return {"advanced configuration": ADVANCED, "components": components}

# The terminal-palette keys this script owns. A "Custom Color Preset" is
# nominally just these, but iTerm2's own preset export has been seen to carry
# along a stray "Badge Color" from whatever profile it was exported from --
# that contaminant would otherwise get replayed onto every profile using the
# preset, clobbering the hand-set brand badge colour on every regen. Keying
# off this explicit set instead of "whatever the preset dict happens to
# contain" is what keeps that contamination out.
PALETTE_KEYS = {f"Ansi {i} Color" for i in range(16)} | {
    "Background Color", "Bold Color", "Cursor Color", "Cursor Guide Color",
    "Cursor Text Color", "Foreground Color", "Link Color",
    "Selected Text Color", "Selection Color", "Tab Color", "Underline Color",
}


def guid_for(name: str, known: dict[str, str]) -> str:
    return known.get(name) or str(uuid.uuid5(NS, f"iterm-profile:{name}")).upper()


def colour_keys(light: dict, dark: dict) -> dict:
    """Emit each preset key three times: bare (== light), (Light), (Dark).

    iTerm2 reads the suffixed pair when separate colours are on and the bare
    key otherwise, so writing all three keeps the profile correct either way.
    """
    out: dict[str, object] = {}
    for key in sorted((set(light) | set(dark)) & PALETTE_KEYS):
        lv, dv = light.get(key), dark.get(key)
        lv = dv if lv is None else lv
        dv = lv if dv is None else dv
        out[key] = lv
        out[f"{key} (Light)"] = lv
        out[f"{key} (Dark)"] = dv
    for key in ("Use Separate Colors for Light and Dark Mode",):
        out[key] = True
    for key in ("Use Selected Text Color",):
        out[key] = True
        out[f"{key} (Light)"] = True
        out[f"{key} (Dark)"] = True
    return out


def patch_plist_globals(plist: dict) -> None:
    """Write PLIST_GLOBALS into the live prefs file, if that is safe.

    Unlike everything else here, these are not profile keys, so they cannot
    ride a dynamic profile and be picked up live -- they only exist in
    com.googlecode.iterm2.plist, which iTerm2 rewrites from memory when it
    quits. Editing it under a running iTerm2 therefore loses the edit, so this
    only writes when iTerm2 is not running and otherwise says so.
    """
    # Matched on the executable path out of ps: the process's comm is the full
    # path inside the bundle, so `pgrep -x iTerm2` never matches it, and pgrep
    # -f is not always allowed to see other users' argv.
    running = subprocess.run(["ps", "-A", "-o", "comm="],
                             capture_output=True, text=True).stdout
    if "/iTerm.app/Contents/MacOS/iTerm2" in running:
        pending = {k: v for k, v in PLIST_GLOBALS.items() if plist.get(k) != v}
        if pending:
            print(f"iTerm2 is running -- {', '.join(sorted(pending))} not written; "
                  "quit iTerm2 and re-run")
        return
    if all(plist.get(k) == v for k, v in PLIST_GLOBALS.items()):
        return
    plist.update(PLIST_GLOBALS)
    PLIST.write_bytes(plistlib.dumps(plist))
    print(f"{PLIST.name}: " + ", ".join(f"{k}={v!r}" for k, v in PLIST_GLOBALS.items()))


def main() -> int:
    plist = plistlib.loads(PLIST.read_bytes())
    presets = plist["Custom Color Presets"]
    chrome = dict(CHROME)
    chrome["Status Bar Layout"] = status_bar()
    missing = {p for l, d, _ in IDENTITIES.values() for p in (l, d)} - set(presets)
    if missing:
        sys.exit(f"missing colour presets in {PLIST.name}: {sorted(missing)}")

    for stem, (light_name, dark_name, extra) in IDENTITIES.items():
        path = OUTDIR / f"{stem}.json"
        old = json.loads(path.read_text())["Profiles"] if path.exists() else []
        guids = {p["Name"]: p["Guid"] for p in old if "Name" in p and "Guid" in p}
        # Keys this script owns: PALETTE_KEYS plus their "(Light)"/"(Dark)"
        # siblings. Anything else -- fonts, status bar layout, and hand-set
        # colours no preset should cover, like Badge Color -- is hand-maintained
        # in the generated file and must be round-tripped, or it silently
        # vanishes (or gets clobbered by preset contamination) on the next regen.
        owned_keys = {f"{k}{suffix}" for k in PALETTE_KEYS for suffix in ("", " (Light)", " (Dark)")}
        owned_keys |= set(chrome)
        base = next(
            ({k: v for k, v in p.items() if k not in owned_keys} for p in old),
            dict(extra),
        )
        for drop in ("Name", "Guid", "Dynamic Profile Parent Name",
                     "Use Separate Colors for Light and Dark Mode"):
            base.pop(drop, None)

        profiles = []
        for suffix, parent in LINEAGES:
            name = f"{stem.capitalize()}{suffix}"
            profile = dict(base)
            profile.update(colour_keys(presets[light_name], presets[dark_name]))
            profile.update(chrome)
            profile["Name"] = name
            profile["Guid"] = guid_for(name, guids)
            profile["Dynamic Profile Parent Name"] = parent
            profile["Has Hotkey"] = False
            profiles.append(dict(sorted(profile.items())))

        path.write_text(json.dumps({"Profiles": profiles}, indent=2, allow_nan=False) + "\n")
        print(f"{path.name}: " + ", ".join(f'{p["Name"]!r} -> {p["Dynamic Profile Parent Name"]!r}'
                                          for p in profiles))

    patch_plist_globals(plist)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())

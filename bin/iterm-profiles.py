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

import colorsys
import copy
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
    # The tab icon is the focused session's app icon, so in a tab of split
    # panes it says which pane you clicked last -- not what the tab holds. The
    # title already carries one glyph per pane, which is the honest version of
    # the same signal, so the icon is off. 0 = none, 1 = automatic.
    "Icon": 0,
    "Initial Use Transparency": False,
    "Show Mark Indicators": False,
    "Show Offscreen Command line": False,
    "Show Offscreen Command line for Current Command": False,
    "Transparency": 0.0,
    "Use Cursor Guide": False,
    "Use Cursor Guide (Dark)": False,
    "Use Cursor Guide (Light)": False,
    # Every profile shows the bar, plain shells included: with a bar per pane
    # a shell gets one anyway the moment an agent starts beside it, so the only
    # choice is whether that strip says "-zsh" or something worth the row.
    # Soilytix had drifted to off.
    "Show Status Bar": True,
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
    # The tab's second line and the dot beside it are OSC 21337 session status
    # ("idle" / "working"), which an agent writes per session -- so a tab of
    # panes shows whichever one has focus. The text duplicates what the
    # progress bar already says, and the dot says it less clearly, so both are
    # off. The progress bar is untouched: it is the one tab signal iTerm2
    # already aggregates over every pane.
    "ShowSessionStatusInTabSubtitle": False,
    # The floating copy/share/bookmark toolbar that shell integration hangs off
    # every command block. It is meant to follow the selected command; in a
    # full-screen TUI it ends up drawn over several blocks at once, so it is off.
    "ShowButtonsForSelectedCommand": False,
    # One status bar per pane. One bar per window was tried -- a per-pane bar
    # is drawn in a per-pane title bar, and iTerm2 gives every pane in the
    # window one the moment a single pane needs it, so starting an agent beside
    # a shell grew a strip on the shell too -- but a single bar answering only
    # for whatever has focus is worse: a window of agents then reports one of
    # them at random. The strip on the shell is kept and made to earn itself
    # instead (see the working-directory and clock components below).
    "SeparateStatusBarsPerPane": True,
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
# Every INK value below sits in that band -- brand Lime, Mint and Terracotta
# themselves do not, so each family is represented by its darkened, both-
# grounds member. Where you are is drawn in that ink, bold, on the bar's own
# ground: a filled brand block read as far too loud next to chrome this quiet,
# and a faint fill is not an option either, since one background colour would
# have to sit on both the light and the dark bar.

# Mid-tones, each ~3.3-4.1:1 against both the light and the dark ground.
INK_GREEN = "#5C9A26"  # Soilytix lime family
INK_TERRA = "#C96A52"  # personal terracotta family (#D78A7A, darkened to clear)
INK_MINT = "#0F9A62"  # mint family -- "healthy"
INK_GLACIER = "#5E8C7A"  # glacier family -- the personal palette's cool green
INK_WARN = "#D96A22"  # warn family -- "getting full"
INK_RISK = "#E05138"  # "nearly out"
INK_MUTED = "#8A857C"

# Location: (user var, ink). The hooks set exactly one -- and the ink is the
# scope's own brand, not one house palette: Soilytix work is Soilytix lime,
# personal work is the terracotta accent from the maurice-document tokens, and
# anywhere else is unbranded muted. Mint was simply wrong here; it said
# "Soilytix" in a personal repo.
#
# These three are the *middle* of the path, not a separate chip. The name and
# the working directory used to be two items saying overlapping things --
# "soilytix/mario" beside "~/c/s/mario" -- so they are now one, split across
# components only because a component has one colour: ccPathHead carries the
# abbreviated ancestors and ccPathTail the remainder inside the repo, both in
# path muted, with the branded scope/repo between them. The bar reads
# "~/c/soilytix/mario/src" with colour on the part that identifies the work.
WHERE_INKS = [
    ("ccWhereSoilytix", INK_GREEN),
    ("ccWhereMine", INK_TERRA),
    ("ccWhereOther", INK_MUTED),
]
WHERE_FONT = ".AppleSystemUIFontBold 12"

# Gauge: (var stem, priority, healthy ink). Each gets an ok/warn/high triple;
# the statusline picks which one to fill, so the colour is the gradient. The
# two gauges answer different questions -- how full this conversation is, how
# much of the rate-limit window is gone -- and side by side in the same mint
# they read as one two-part bar, so only the healthy end differs: mint for
# context, the cooler glacier for the limit. Warn and High stay shared, since
# "getting full" should look the same whichever gauge is saying it.
GAUGES = [("ccCtx", 8, INK_MINT), ("ccLimit", 6, INK_GLACIER)]
# The bar glyphs are U+2588 block elements, so the component is pinned to a
# monospace font -- in the proportional UI font a partly-filled bar jitters.
# At the UI size: a bar is made longer by adding a cell (seven, in the
# statusline), not by setting it larger than everything around it.
GAUGE_FONT = "Menlo-Regular 11"

UI_FONT = ".AppleSystemUIFont 12"

ADVANCED = {
    # Tightly packed (1), not stable (0). Stable holds each component at a
    # width that does not move as its text changes, which is the right trade
    # for a bar of independent widgets and the wrong one here: everything is
    # anchored to one edge or the other around the spring, nothing jitters,
    # and the padding just pushed the right-hand cluster apart.
    "algorithm": 1,
    "auto-rainbow style": 0,
    # One of the rules this setup spends its time removing: the hairline
    # between the status bar and the terminal split the one continuous surface
    # the Minimal tab style otherwise gives.
    "draw separator between status bar and terminal": False,
    "font": UI_FONT,
    "remove empty components": True,
    "separator color 2": {
        "Alpha Component": 0.01,
        "Color Space": "sRGB",
        "Red Component": 0.55,
        "Green Component": 0.55,
        "Blue Component": 0.55,
    },
}


# --- background brightness -------------------------------------------------
#
# Identity is hue, and nothing else. The backgrounds had drifted to four
# different lightnesses AND four saturations, so switching profile read as the
# lights going up or down, or as one scope simply being greener than the rest.
# Claude is the anchor: every other identity keeps its own hue and is pinned to
# Claude's HSL lightness and saturation, light and dark. Soilytix included --
# Bone and Obsidian stay the brand tokens everywhere they are seen as colour
# (ink, chips, documents), but a terminal background is a surface, and a
# surface that changes brightness or gets louder when you cd is the thing being
# fixed. Claude's own saturation is very low, so the grounds end up near
# identical and hue alone separates them; identity is carried by the badge,
# the chip and the prompt, which is where it is legible anyway.
#
# A plain shell is the same background with the tint taken out: Claude's
# lightness at zero saturation. That is not a generated profile (Default and
# Hotkey Window are the lineage *parents*), so it is patched into the plist
# alongside PLIST_GLOBALS, under the same quit-iTerm2 gate.
ANCHOR = "claude"
ANCHORED = ("codex", "soilytix")
PLAIN_PARENTS = ("Default", "Hotkey Window")


def _hls(colour: dict) -> tuple[float, float, float]:
    return colorsys.rgb_to_hls(colour["Red Component"], colour["Green Component"], colour["Blue Component"])


def relight(colour: dict, lightness: float, saturation: float | None = None) -> dict:
    """Same hue, a new lightness -- and optionally a new saturation."""
    h, _, s = _hls(colour)
    r, g, b = colorsys.hls_to_rgb(h, lightness, s if saturation is None else saturation)
    return dict(colour, **{"Red Component": r, "Green Component": g, "Blue Component": b})


def rgb(hexstr: str, alpha: float = 1.0) -> dict:
    h = hexstr.lstrip("#")
    r, g, b = (int(h[i : i + 2], 16) / 255 for i in (0, 2, 4))
    return {"Alpha Component": alpha, "Color Space": "sRGB", "Red Component": r, "Green Component": g, "Blue Component": b}


def swifty(expression, priority, ink, *, background=None, font=None, maxwidth=None, minwidth=0, resist=False) -> dict:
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
    return {
        "class": "iTermStatusBarSwiftyStringComponent",
        "configuration": {"knobs": knobs, "layout advanced configuration dictionary value": ADVANCED},
    }


def builtin(cls, priority, knobs=None) -> dict:
    """One of iTerm2's own components, muted and dropped first when space runs out."""
    return {
        "class": cls,
        "configuration": {
            "knobs": dict({"base: priority": priority, "shared text color": rgb(INK_MUTED)}, **(knobs or {})),
            "layout advanced configuration dictionary value": ADVANCED,
        },
    }


def status_bar() -> dict:
    # Head, name, tail: one path, three components (see WHERE_INKS). The tail
    # is the lowest priority in the bar, so on a crowded agent pane the depth
    # inside the repo is the first thing dropped and the name survives; the
    # head is short enough to keep. This is also what replaced iTerm2's own
    # working-directory component, and with it that component's click-to-open
    # recent-directories menu -- a builtin cannot be trimmed to the ancestors
    # or recoloured per scope, so it could not be half of a two-tone path.
    components = [swifty("\\(user.ccPathHead?)", 7, INK_MUTED, resist=True)]
    components += [swifty(f"\\(user.{var}?)", 10, ink, font=WHERE_FONT, minwidth=6, resist=True) for var, ink in WHERE_INKS]
    components.append(swifty("\\(user.ccPathTail?)", 2, INK_MUTED, maxwidth=260))
    components.append(swifty("\\(user.ccMode?)", 9, INK_WARN))
    # The title takes the middle: it starts right of the location and runs as
    # far as the spring allows, since nothing else is competing for that space
    # and a truncated session name is no name at all.
    components.append(swifty("\\(user.ccName?)", 3, INK_MUTED, maxwidth=620))
    components.append(
        {
            "class": "iTermStatusBarSpringComponent",
            "configuration": {
                "knobs": {"base: priority": 1, "minwidth": 8, "shared text color": rgb(INK_MUTED)},
                "layout advanced configuration dictionary value": ADVANCED,
            },
        }
    )
    for stem, priority, ok_ink in GAUGES:
        for level, ink in (("Ok", ok_ink), ("Warn", INK_WARN), ("High", INK_RISK)):
            components.append(swifty(f"\\(user.{stem}{level}?)", priority, ink, font=GAUGE_FONT))
    # Cost takes the same Ok/Warn/High treatment as the gauges: muted while it
    # is unremarkable, and the gradient once it is not. The statusline owns the
    # thresholds.
    for level, ink in (("Ok", INK_MUTED), ("Warn", INK_WARN), ("High", INK_RISK)):
        components.append(swifty(f"\\(user.ccCost{level}?)", 4, ink))
    components.append(swifty("\\(user.ccModel?)", 2, INK_GREEN, maxwidth=200))
    components.append(builtin("iTermStatusBarClockComponent", 2, {"format": "HH:mm"}))
    return {"advanced configuration": ADVANCED, "components": components}


# The terminal-palette keys this script owns. A "Custom Color Preset" is
# nominally just these, but iTerm2's own preset export has been seen to carry
# along a stray "Badge Color" from whatever profile it was exported from --
# that contaminant would otherwise get replayed onto every profile using the
# preset, clobbering the hand-set brand badge colour on every regen. Keying
# off this explicit set instead of "whatever the preset dict happens to
# contain" is what keeps that contamination out.
PALETTE_KEYS = {f"Ansi {i} Color" for i in range(16)} | {
    "Background Color",
    "Bold Color",
    "Cursor Color",
    "Cursor Guide Color",
    "Cursor Text Color",
    "Foreground Color",
    "Link Color",
    "Selected Text Color",
    "Selection Color",
    "Tab Color",
    "Underline Color",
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


def patch_plist(plist: dict, plain: dict) -> None:
    """Write PLIST_GLOBALS and the plain-shell parents into the live prefs file.

    Unlike everything else here, these are not keys a dynamic profile can carry
    -- the globals are not profile keys at all, and Default / Hotkey Window are
    the lineage parents, which live only in com.googlecode.iterm2.plist. iTerm2
    rewrites that file from memory when it quits, so editing it under a running
    iTerm2 loses the edit: this only writes when iTerm2 is not running and
    otherwise says what is still pending.
    """
    parents = [b for b in plist.get("New Bookmarks", []) if b.get("Name") in PLAIN_PARENTS]
    pending = sorted(k for k, v in PLIST_GLOBALS.items() if plist.get(k) != v)
    pending += sorted(b["Name"] for b in parents if any(b.get(k) != v for k, v in plain.items()))
    if not pending:
        return
    # Matched on the executable path out of ps: the process's comm is the full
    # path inside the bundle, so `pgrep -x iTerm2` never matches it, and pgrep
    # -f is not always allowed to see other users' argv.
    running = subprocess.run(["ps", "-A", "-o", "comm="], capture_output=True, text=True).stdout
    if "/iTerm.app/Contents/MacOS/iTerm2" in running:
        print(f"iTerm2 is running -- {', '.join(pending)} not written; quit iTerm2 and re-run")
        return
    plist.update(PLIST_GLOBALS)
    for bookmark in parents:
        bookmark.update(plain)
    PLIST.write_bytes(plistlib.dumps(plist))
    print(f"{PLIST.name}: " + ", ".join(pending))


def main() -> int:
    plist = plistlib.loads(PLIST.read_bytes())
    # Deep-copied: the anchoring below rewrites backgrounds, and the presets
    # are the hand-editable source of truth -- a patched copy must never be
    # written back over what the user tweaked in iTerm2's UI.
    presets = copy.deepcopy(plist["Custom Color Presets"])
    chrome = dict(CHROME)
    chrome["Status Bar Layout"] = status_bar()
    missing = {p for l, d, _ in IDENTITIES.values() for p in (l, d)} - set(presets)
    if missing:
        sys.exit(f"missing colour presets in {PLIST.name}: {sorted(missing)}")

    anchor = [presets[name]["Background Color"] for name in IDENTITIES[ANCHOR][:2]]
    tone = [_hls(c)[1:] for c in anchor]  # (lightness, saturation), light and dark
    for stem in ANCHORED:
        for name, (lightness, saturation) in zip(IDENTITIES[stem][:2], tone):
            presets[name]["Background Color"] = relight(presets[name]["Background Color"], lightness, saturation)
    plain_light, plain_dark = (relight(c, l, 0.0) for c, (l, _) in zip(anchor, tone))
    plain = {
        "Background Color": plain_light,
        "Background Color (Light)": plain_light,
        "Background Color (Dark)": plain_dark,
        "Use Separate Colors for Light and Dark Mode": True,
        "Icon": 0,
        # The parents carry the bar too: a shell pane gets a strip anyway once
        # an agent starts beside it. It fills the location chip, the working
        # directory and the clock; the agent slots stay empty and the layout
        # drops them.
        "Show Status Bar": True,
        "Status Bar Layout": chrome["Status Bar Layout"],
    }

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
        for drop in ("Name", "Guid", "Dynamic Profile Parent Name", "Use Separate Colors for Light and Dark Mode"):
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
        print(f"{path.name}: " + ", ".join(f'{p["Name"]!r} -> {p["Dynamic Profile Parent Name"]!r}' for p in profiles))

    patch_plist(plist, plain)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())

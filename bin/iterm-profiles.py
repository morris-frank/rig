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

Non-colour keys already in a generated file -- fonts, Initial Text, the
status bar layout -- are round-tripped, so this is safe to re-run. GUIDs are
kept where a profile already exists and derived from the name otherwise, so
open windows keep working.
"""

from __future__ import annotations

import json
import plistlib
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
}

# The status bar is one layout for every profile, taken from the Default
# profile in the plist -- the same "edit it in the UI, then re-run" deal the
# colour presets get. Before this it was per-profile and had drifted: the
# hotkey lineage still carried the old three-component layout whose Composer
# put a command input in the bar of every non-agent session.
STATUS_BAR_SOURCE = "Default"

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


def finite(value):
    """Replace infinite floats, which json.dumps writes as bare Infinity.

    The status bar layout carries "maxwidth": inf for uncapped components.
    Python round-trips that happily; iTerm2's JSON parser rejects the whole
    file. A large finite width is indistinguishable in practice.
    """
    if isinstance(value, dict):
        return {k: finite(v) for k, v in value.items()}
    if isinstance(value, list):
        return [finite(v) for v in value]
    if isinstance(value, float) and value == float("inf"):
        return 1_000_000
    return value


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


def main() -> int:
    plist = plistlib.loads(PLIST.read_bytes())
    presets = plist["Custom Color Presets"]
    chrome = dict(CHROME)
    chrome["Status Bar Layout"] = finite(next(
        b["Status Bar Layout"] for b in plist["New Bookmarks"]
        if b.get("Name") == STATUS_BAR_SOURCE))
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
    return 0


if __name__ == "__main__":
    raise SystemExit(main())

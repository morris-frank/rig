#!/usr/bin/env python3
"""tab-state-aggregator -- reconcile a tab's colour across its split panes.

The shell hooks (~/.claude/hooks/iterm-agent-state.sh,
~/.config/shell/iterm-location.zsh) each colour only the ONE session they run
in via OSC 1337 SetColors=tab=. iTerm2 then shows the tab strip as whichever
session in it currently has focus -- so a tab holding a busy pane and an idle
pane reads as idle the moment you focus the idle one, hiding the thing that
actually needs you.

This script is a pure aggregator: it owns no colour policy of its own. Both
hooks already write a "ccColor" user var (the same hex they send via OSC) and
an agent-hook session also writes "ccState" (busy/attn/idle). Whenever any
session's ccColor changes, this recomputes the worst state across every
session in that session's tab -- attn beats busy beats everything else -- and
pushes that one colour onto every sibling, so the tab reads correctly no
matter which pane is focused.

Uses LocalWriteOnlyProfile's tab-colour override rather than re-sending the
raw OSC, since that's a per-session profile property the API can set
directly without needing a live pty to write escape codes into.
"""

import iterm2

PRIORITY = {"attn": 2, "busy": 1}  # anything else (idle, or no ccState at all) is lowest


def to_color(hexstr):
    hexstr = hexstr.strip().lstrip("#")
    r, g, b = (int(hexstr[i:i + 2], 16) for i in (0, 2, 4))
    return iterm2.Color(r, g, b)


async def worst_color(tab):
    best_priority = -1
    best_hex = None
    for session in tab.sessions:
        try:
            state = await session.async_get_variable("user.ccState")
            color_hex = await session.async_get_variable("user.ccColor")
        except Exception:
            continue
        if not color_hex:
            continue
        priority = PRIORITY.get(state, 0)
        if priority > best_priority:
            best_priority = priority
            best_hex = color_hex
    return best_hex


async def apply_to_tab(tab, color_hex):
    # color_hex is None once every session in the tab has cleared its ccColor
    # (e.g. the last agent session in it ended) -- drop the override instead
    # of leaving sibling panes stuck on whatever colour was last set.
    color = to_color(color_hex) if color_hex else None
    for session in tab.sessions:
        try:
            change = iterm2.LocalWriteOnlyProfile()
            change.set_use_tab_color(color is not None)
            if color is not None:
                change.set_tab_color(color)
            await session.async_set_profile_properties(change)
        except Exception:
            continue


async def main(connection):
    app = await iterm2.async_get_app(connection)

    async def monitor(session_id):
        session = app.get_session_by_id(session_id)
        if not session:
            return
        async with iterm2.VariableMonitor(
                connection, iterm2.VariableScopes.SESSION, "user.ccColor", session_id) as mon:
            while True:
                await mon.async_get()
                session = app.get_session_by_id(session_id)
                if not session or not session.tab:
                    continue
                color_hex = await worst_color(session.tab)
                await apply_to_tab(session.tab, color_hex)

    await iterm2.EachSessionOnceMonitor.async_foreach_session_create_task(app, monitor)


iterm2.run_forever(main)

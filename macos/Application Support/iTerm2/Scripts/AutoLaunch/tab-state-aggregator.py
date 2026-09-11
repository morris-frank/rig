#!/usr/bin/env python3
"""tab-state-aggregator -- reconcile a tab's colour and title across its panes.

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

It owns the tab TITLE for the same reason. A tab's default title is just the
focused session's, which in a window where every tab is a stack of split panes
says nothing about what the tab holds -- and carried the cell dimensions along
with it. Instead the title names what is running in the tab, one word per pane
with adjacent duplicates counted ("4 claude"). Profile-side, "Title Components"
is set to session-name-only (see `iterm-profiles`); this override is what is
actually drawn.

The words used to be Nerd Font glyphs, which was a bet on the tab bar falling
back to an installed Nerd Font for a private-use codepoint. It does not: they
came out empty, leaving a title of whatever was left over -- unknown jobs
truncated to four characters -- so five panes read "2 rosa pyth". A job name
is already short and is the thing being looked for, so it is written out now.
Plain shells are dropped on the way: a naked zsh says nothing about what a tab
holds, and a tab of nothing but shells says so once.
"""

import asyncio

import iterm2

PRIORITY = {"attn": 2, "busy": 1}  # anything else (idle, or no ccState at all) is lowest

# Recompute a tab whenever any of these change in any of its sessions: colour
# comes from ccColor/ccState, the title from ccAgent (an agent session names
# itself) falling back to jobName (everything else).
WATCHED = ("user.ccColor", "user.ccAgent", "jobName")

# A pane sitting at a shell prompt is the absence of information: it is where
# you would start something, not something the tab holds. Dropped from the
# title unless the whole tab is shells.
SHELLS = {"zsh", "bash", "fish", "sh", "dash", "tcsh", "login"}
MAX_GROUPS = 5  # past this the title is noise; the ellipsis stands in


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


async def names(tab):
    """What is running in each pane, in pane order."""
    out = []
    for session in tab.sessions:
        try:
            name = await session.async_get_variable("user.ccAgent") or ""
            if not name:
                name = await session.async_get_variable("jobName") or ""
        except Exception:
            continue
        name = name.strip().lstrip("-")  # a login shell reports as "-zsh"
        if name:
            out.append(name)
    return out


async def apply_title(tab):
    panes = await names(tab)
    work = [n for n in panes if n not in SHELLS]
    if not work:
        # Nothing but shells: the tab is a shell tab and says so once, without
        # a count -- "3 zsh" is three of the same nothing.
        work = sorted(set(panes))
    if not work:
        return
    # Run-length count adjacent identical names: four claude panes is
    # "4 claude", not the word four times.
    groups = []
    for name in work:
        if groups and groups[-1][0] == name:
            groups[-1][1] += 1
        else:
            groups.append([name, 1])
    if len(groups) > MAX_GROUPS:
        groups = groups[:MAX_GROUPS] + [["…", 1]]
    title = " · ".join(m if n == 1 else f"{n} {m}" for m, n in groups)
    try:
        await tab.async_set_title(title)
    except Exception:
        pass


async def refresh(tab):
    await apply_to_tab(tab, await worst_color(tab))
    await apply_title(tab)


async def main(connection):
    app = await iterm2.async_get_app(connection)

    async def watch(session_id, name):
        async with iterm2.VariableMonitor(
                connection, iterm2.VariableScopes.SESSION, name, session_id) as mon:
            while True:
                await mon.async_get()
                session = app.get_session_by_id(session_id)
                if not session or not session.tab:
                    continue
                await refresh(session.tab)

    async def monitor(session_id):
        session = app.get_session_by_id(session_id)
        if not session:
            return
        if session.tab:
            await refresh(session.tab)
        await asyncio.gather(*(watch(session_id, name) for name in WATCHED))

    await iterm2.EachSessionOnceMonitor.async_foreach_session_create_task(app, monitor)


iterm2.run_forever(main)

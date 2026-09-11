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

A known tool is drawn as its Nerd Font mark, anything else as its job name.
The table of marks was silently emptied once -- every value a zero-length
string -- which is not a thing you notice by reading it, but it made a tab of
claude + rosalina + python + two shells read "2 rosa pyth": every known tool
contributed nothing, and what was left were unknown jobs truncated to four
characters. They are written as escape sequences now for that reason: a
private-use codepoint does not survive every tool that touches this file.

The tab bar draws in the system UI font, which is not the font these marks
live in, and macOS has no supported way to swap a UI font. Wrapping each mark
in its own font-family was tried and does not work: iTerm2's HTMLTabTitles
setting does not reach a title set through the API, and the tab rendered the
span markup as text. A mark is therefore emitted as its bare codepoint and
left to CoreText's font fallback -- MARK_STYLE = "plain". If one comes out a
tofu box or an empty gap, MARK_STYLE = "off" goes back to job names, which
always render.

Plain shells are dropped either way: a naked zsh says nothing about what a tab
holds, and a tab of nothing but shells says so once.
"""

import asyncio
import html
import re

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

# "plain": the mark as its bare codepoint, drawn by whatever font macOS falls
# back to. "html": wrapped in a font-family -- kept only because it is the
# obvious next idea and it does NOT work (see above). "off": job names only.
MARK_STYLE = "plain"
MARK_FONT = "LiterationSans Nerd Font"  # the same Nerd Font the badge uses

# Only marks that are certain live here. Anything else is written out as its
# job name, which is never wrong and never a tofu box -- a guessed codepoint
# is both. A trailing version is trimmed before the lookup, so the "python3.14"
# that a uv-installed tool reports still finds "python".
GLYPHS = {
    "claude": "\uec82",  # the same mark the agent hook sets as the badge
    "codex": "\uec81",  # OpenAI
    "python": "\ue73c",
    "node": "\ue718",
    "git": "\ue702",
    "docker": "\ue7b0",
    "vim": "\ue62b", "nvim": "\ue62b",
    "zsh": "\uf120", "bash": "\uf120", "sh": "\uf120", "fish": "\uf120", "login": "\uf120",
}
VERSION = re.compile(r"\d+(\.\d+)+$")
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
        # Claude's versioned binary IS named after the version
        # (~/.local/share/claude/versions/2.1.232), so a pane running one --
        # a teammate or subagent session, which sets no ccAgent -- reports a
        # bare version number as its job name and the tab read "2 2.1.232".
        if VERSION.match(name):
            name = "claude"
        if name:
            out.append(name)
    return out


def mark(name):
    """A known tool's glyph; anything else, its own name."""
    glyph = GLYPHS.get(name.rstrip("0123456789.")) if MARK_STYLE != "off" else None
    if not glyph:
        return html.escape(name)
    if MARK_STYLE == "html":
        return '<span style="font-family:\'' + MARK_FONT + '\'">' + glyph + '</span>'
    return glyph


async def apply_title(tab):
    panes = await names(tab)
    work = [n for n in panes if n not in SHELLS]
    if not work:
        # Nothing but shells: the tab is a shell tab and says so once, without
        # a count -- "3 zsh" is three of the same nothing.
        work = sorted(set(panes))
    if not work:
        return
    work = [mark(n) for n in work]
    # Run-length count adjacent identical marks: four claude panes is
    # "4 <claude>", not the same mark four times.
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

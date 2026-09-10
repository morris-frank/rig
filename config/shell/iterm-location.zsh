# Switches the iTerm2 profile and tints the tab by location, mirroring the
# scope buckets in ~/.claude/hooks/iterm-agent-state.sh (shell_profile there).
#
# Identity is a *profile*, never a colour preset. Presets are flat -- one set
# of colours, blind to macOS appearance -- and a preset arrives as a session
# override that outranks the profile, so it clobbered the profile's own dark
# variant a beat after the system flipped and pinned every session to light.
# Profiles carry baked "(Light)"/"(Dark)" pairs and switch themselves, so
# nothing here reads AppleInterfaceStyle. See `iterm-profiles`.
#
# A profile switch applies every key, not just colours, and the base profiles
# disagree on font, rows, transparency and status bar -- so it has to stay
# inside one lineage. $ITERM_PROFILE is set once at session creation and names
# the profile we started in, which is the lineage we must not leave.
#
# A Claude/Codex session's own identity always wins while it's running:
# nothing cd's while an agent holds the foreground, so this and the hook never
# race for the same tab.
[[ "$LC_TERMINAL" == "iTerm2" ]] || return

_iterm_location_tab_color() {
  local scope base suffix profile
  case "${ITERM_PROFILE:-}" in
    tmux)                return ;;  # OSC here would need tmux passthrough wrapping
    Default|*"(Window)") base="Default";       suffix=" (Window)" ;;
    *)                   base="Hotkey Window"; suffix="" ;;
  esac
  case "$PWD" in
    "$HOME"/code/soilytix*)     scope=8ede3d; profile="Soilytix$suffix" ;;  # Lime       -- company work
    "$HOME"/code/morris-frank*) scope=d78a7a; profile="$base"           ;;  # Terracotta -- own repos
    *)                          scope=29332e; profile="$base"           ;;  # Obsidian   -- everywhere else
  esac
  # Profile first: it reapplies every profile key and drops session overrides,
  # which would otherwise wipe the tab colour set below.
  printf '\033]1337;SetProfile=%s\007' "$profile"
  printf '\033]1337;SetColors=tab=%s\007' "$scope"
  # Same value as ccColor, so a plain shell pane sitting next to an agent pane
  # in a split still has *some* colour for the tab-state-aggregator to fall
  # back to when nothing else in the tab carries agent state. No ccState here
  # -- a plain shell is never "busy"/"attn" in the aggregator's sense.
  printf '\033]1337;SetUserVar=ccColor=%s\007' "$(printf '%s' "$scope" | base64 | tr -d '\n')"
}

autoload -Uz add-zsh-hook
add-zsh-hook chpwd _iterm_location_tab_color
_iterm_location_tab_color

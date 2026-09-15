# Switches the iTerm2 profile by location and publishes where you are into
# the status bar, mirroring the scope buckets in
# ~/.claude/hooks/iterm-agent-state.sh (shell_profile there).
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
# Nothing here colours the tab. Tab colour is reserved for one signal only --
# an agent that is blocked on you -- and even that is written tab-wide by the
# tab-state-aggregator, never per session, so a wall of tabs stays quiet until
# something actually wants you. Location lives in the status bar instead, in
# the same location slot an agent session uses, so a plain shell and an agent
# read identically.
#
# A Claude/Codex session's own identity always wins while it's running:
# nothing cd's while an agent holds the foreground, so this and the hook never
# race for the same session.
[[ "$LC_TERMINAL" == "iTerm2" ]] || return

_iterm_set_var() {
  printf '\033]1337;SetUserVar=%s=%s\007' \
    "$1" "$(printf '%s' "${2:-}" | base64 | tr -d '\n')"
}

# Every segment of a path abbreviated to its first character, the way iTerm2's
# own working-directory component does it: "~/code" -> "~/c/".
_iterm_abbrev() {
  local out="" s
  for s in ${(s:/:)1}; do
    if [[ "$s" == .?* ]]; then out+="${s[1,2]}/"; else out+="${s[1]}/"; fi
  done
  [[ "$1" == /* ]] && out="/$out"
  print -r -- "$out"
}

_iterm_location() {
  local base suffix profile scope repo where chip b anc sub
  case "${ITERM_PROFILE:-}" in
    tmux)                return ;;  # OSC here would need tmux passthrough wrapping
    Default|*"(Window)") base="Default";       suffix=" (Window)" ;;
    *)                   base="Hotkey Window"; suffix="" ;;
  esac
  case "$PWD" in
    "$HOME"/code/soilytix*) profile="Soilytix$suffix" ;;
    *)                      profile="$base"           ;;
  esac
  # scope/repo from ~/code/<scope>/<repo>; anywhere else, parent/basename --
  # the same derivation as the agent hook, so the two agree on ccWhere.
  if [[ "$PWD" == "$HOME/code/"* ]]; then
    local rest=${PWD#$HOME/code/}
    scope=${rest%%/*}
    repo=${rest#*/}; repo=${repo%%/*}
    [[ "$repo" == "$scope" ]] && repo=""
  else
    repo=${PWD:t}
    scope=${${PWD:h}:t}
  fi
  where=$scope
  [[ -n "$repo" ]] && where="$scope/$repo"
  # The name is the middle of one path, not a chip beside it: the ancestors
  # above the scope are abbreviated and the remainder inside the repo is kept
  # whole, both in muted path styling, so the bar reads one item --
  # "~/c/soilytix/mario/src" with only "soilytix/mario" in the scope's colour.
  anc=${PWD%%/$where*}
  sub=${PWD#$anc/$where}
  case "$anc" in "$HOME"*) anc="~${anc#$HOME}" ;; esac
  # Where you are is the scope's own brand colour, bold, and a component's
  # colour is a fixed knob -- so the colour comes from WHICH of the three
  # buckets is filled. Exactly one is non-empty; the layout drops the others.
  # Same buckets as the agent hook, so a plain shell and an agent read
  # identically.
  case "$scope" in
    soilytix)     chip=Soilytix ;;
    morris-frank) chip=Mine ;;
    *)            chip=Other ;;
  esac
  # Profile first: it reapplies every profile key and drops session overrides,
  # which would otherwise wipe the user vars set below.
  printf '\033]1337;SetProfile=%s\007' "$profile"
  _iterm_set_var ccScope "$scope"
  _iterm_set_var ccRepo  "$repo"
  # Head and tail carry the bar's own padding, since they are always set --
  # the tail is a bare space at a repo root rather than empty, which the layout
  # would drop along with the trailing margin.
  _iterm_set_var ccPathHead " $(_iterm_abbrev "$anc")"
  _iterm_set_var ccPathTail "$sub "
  for b in Soilytix Mine Other; do
    [[ "$b" == "$chip" ]] && _iterm_set_var "ccWhere$b" "$where" || _iterm_set_var "ccWhere$b" ""
  done
}

autoload -Uz add-zsh-hook
add-zsh-hook chpwd _iterm_location
_iterm_location

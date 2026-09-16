#!/usr/bin/env bash
# Surface agent-session state in iTerm2. One script, one event per invocation:
#
#   start   SessionStart      -- identity: scope/repo/model/mode, badge, vars
#   busy    UserPromptSubmit  -- the agent is working
#   attn    Notification      -- the agent wants you (permission, question)
#   idle    Stop              -- turn finished, your move
#   end     SessionEnd        -- hand the tab back to the shell
#
# Tab colour carries exactly ONE signal: an agent is blocked on you. Only
# "attn" tints the tab (warn #EE7931); busy and idle clear it, as does a plain
# shell. A wall of tabs is therefore blank until something actually wants you,
# and the orange means the same thing every time. Which project a session is
# in lives in the status bar (the location chip), not in the tab.
#
# Nothing here writes that colour to the tab, though: a tab is a stack of split
# panes and iTerm2 draws the strip from whichever one has focus, so a
# per-session `SetColors=tab=` says which pane you clicked last, not what the
# tab holds -- and an idle pane's "default" wiped a sibling's attn the moment
# you looked at it. That session override is gone. The state is published as
# the ccColor user var (no #, no OSC framing) and the tab-state-aggregator
# AutoLaunch script owns the tab: it takes the worst state across every pane
# and paints the whole tab, focus or not, the way iTerm2's own progress bar
# already behaves. That script also writes the tab's title -- a row of one
# glyph per pane -- from ccAgent and jobName. See
# ~/Library/Application Support/iTerm2/Scripts/AutoLaunch/.
#
# The PROFILE is the agent-identity signal -- the whole background/foreground/
# ANSI scheme plus the agent status bar: claude -> Claude, codex -> Codex. On
# end it reverts to whatever a plain shell in that directory would pick (see
# ~/.config/shell/iterm-location.zsh) -- soilytix scope -> Soilytix, else the
# lineage's own base profile.
#
# Identity is a profile and never a colour preset. Presets are flat -- one set
# of colours, blind to macOS appearance -- and a preset arrives as a session
# override outranking the profile, so it clobbered the profile's dark variant
# a beat after the system flipped. Profiles carry baked "(Light)"/"(Dark)"
# pairs and switch themselves, so nothing here reads AppleInterfaceStyle; the
# light/dark decision is iTerm2's alone. See `iterm-profiles`.
#
# A profile switch applies every key, not just colours, and the base profiles
# disagree on font, rows, transparency and status bar -- so it has to stay
# inside one lineage. $ITERM_PROFILE is set once at session creation and names
# the profile the session started in, which is the lineage we must not leave.
#
# Everything else goes into iTerm2 user vars, which the profile's status bar
# renders as \(user.ccScope) et al. Every var is always set -- an empty
# string is defined, an unset var makes the status bar render an error.
#
# Hooks have no controlling terminal (/dev/tty is "Device not configured"),
# so the OSC sequences go to the pty the agent itself owns, found by walking
# up the process tree to the first ancestor with a real tty. That ancestor's
# name also tells us which agent we are (claude / codex), so the same script
# serves ~/.claude/settings.json and ~/.codex/hooks.json unchanged.
#
# A background session is the exception: `claude attach <id>` displays it in a
# terminal its own process tree knows nothing about, since the session hangs
# off the daemon's pty host. The walk finds that host's pty, every OSC goes
# into a device iTerm2 never reads, and the tab keeps whatever the plain shell
# gave it -- no profile, no badge, no status bar. So the attach client is
# looked up first, by session id; it owns the real pty, and its environment is
# also the only honest source of the lineage, $ITERM_PROFILE here naming
# whatever window the session was *created* in.
#
# Prints nothing: SessionStart stdout is injected into the session context.

set -uo pipefail

event=${1:-start}
payload=$(cat 2>/dev/null || true)

# --- find the terminal to draw in, and the agent's name ---
# An attached background session first: the attach client is `claude attach
# <id>` with the session id as a prefix, and it owns the tab we want. Its env
# carries the lineage and confirms the terminal is iTerm2 at all -- LC_TERMINAL
# here is whatever the daemon happened to inherit, which is nobody's answer.
dev="" agent="" attached=""
sid=$(printf '%s' "$payload" | jq -r '.session_id // empty' 2>/dev/null)
if [[ -n "$sid" ]]; then
  read -r att apid <<<"$(ps -eo tty=,pid=,args= | awk -v s="$sid" \
    '$1 != "??" && $3 ~ /claude$/ && $4 == "attach" && $5 != "" && index(s, $5) == 1 { print $1, $2; exit }')"
  if [[ -n "${att:-}" && -w "/dev/$att" ]]; then
    aenv=$(ps -Eww -p "$apid" 2>/dev/null)
    case "$aenv" in
      *LC_TERMINAL=iTerm2*)
        dev="/dev/$att"; agent=claude; attached=1
        ITERM_PROFILE=$(printf '%s' "$aenv" | sed -n 's/.*ITERM_PROFILE=\(.*\)/\1/p' \
          | sed 's/ [A-Za-z_][A-Za-z0-9_]*=.*//')
        ;;
    esac
  fi
fi

if [[ -z "$dev" ]]; then
  [[ "${LC_TERMINAL:-}" == "iTerm2" ]] || exit 0
  pid=$$
  for _ in 1 2 3 4 5 6 7 8; do
    t=$(ps -o tty= -p "$pid" 2>/dev/null | tr -d '[:space:]')
    if [[ -n "$t" && "$t" != "??" && -w "/dev/$t" ]]; then
      dev="/dev/$t"
      agent=$(basename "$(ps -o comm= -p "$pid" 2>/dev/null)")
      break
    fi
    pid=$(ps -o ppid= -p "$pid" 2>/dev/null | tr -d '[:space:]')
    [[ -n "$pid" && "$pid" != "1" && "$pid" != "0" ]] || break
  done
  [[ -n "$dev" ]] || exit 0
  # The first tty-owning ancestor is the agent; a login shell means we could
  # not find one, so fall back to whatever the config told us it was.
  case "$agent" in
    claude|codex) ;;
    *) agent=${CLAUDE_PID:+claude}; agent=${agent:-agent} ;;
  esac
fi

# Every sequence this script emits is buffered and written to the pty ONCE,
# on exit. The agent's own renderer is writing to that same pty, and a frame
# big enough to be split across several write()s can have one of ours land
# between two bytes of a box-drawing character -- iTerm2 then drops the partial
# UTF-8 sequence and draws its tail as replacement glyphs in the middle of a
# border. One write instead of a dozen is one window instead of a dozen.
osc=""
add_osc() { local s; printf -v s "$@"; osc+="$s"; }
flush_osc() { [[ -n "$osc" ]] && printf '%s' "$osc" > "$dev"; osc=""; }
trap flush_osc EXIT

set_var() {
  add_osc '\033]1337;SetUserVar=%s=%s\007' \
    "$1" "$(printf '%s' "${2:-}" | base64 | tr -d '\n')"
}
set_profile() { add_osc '\033]1337;SetProfile=%s\007' "$1"; }

jqp() { printf '%s' "$payload" | jq -r "$1 // empty" 2>/dev/null; }

# Where you are is drawn in the scope's own brand colour, bold, and a status
# bar component's colour is a fixed knob -- so the colour has to come from
# WHICH component is filled. There is one per bucket (lime ink for soilytix,
# terracotta for personal, muted for anywhere else) and exactly one is ever
# non-empty; the layout drops the other two. Mirrors the same buckets in
# ~/.config/shell/iterm-location.zsh, so a plain shell and an agent read
# identically.
#
# The name is the middle of one path, not a chip beside it: ccPathHead carries
# the ancestors above the scope, abbreviated to a character each the way
# iTerm2's own working-directory component does it, and ccPathTail the
# remainder inside the repo -- both muted, so the bar reads one item,
# "~/c/soilytix/mario/src", with colour only on the part that names the work.
abbrev() {
  local out="" s IFS=/
  for s in $1; do
    [[ -z "$s" ]] && continue
    case "$s" in .?*) out="$out${s:0:2}/" ;; *) out="$out${s:0:1}/" ;; esac
  done
  [[ "$1" == /* ]] && out="/$out"
  printf '%s' "$out"
}

set_where() {
  local where=$scope chip b anc sub
  [[ -n "$repo" ]] && where="$scope/$repo"
  anc=${dir%%/$where*}
  sub=${dir#$anc/$where}
  case "$anc" in "$HOME"*) anc="~${anc#$HOME}" ;; esac
  case "$scope" in
    soilytix)     chip=Soilytix ;;
    morris-frank) chip=Mine ;;
    *)            chip=Other ;;
  esac
  # Head and tail carry the bar's own padding, since they are always set -- the
  # tail is a bare space at a repo root rather than empty, which the layout
  # would drop along with the trailing margin.
  set_var ccPathHead " $(abbrev "$anc")"
  set_var ccPathTail "$sub "
  for b in Soilytix Mine Other; do
    if [[ "$b" == "$chip" ]]; then set_var "ccWhere$b" "$where"; else set_var "ccWhere$b" ""; fi
  done
}

dir=${CLAUDE_PROJECT_DIR:-$(jqp '.cwd')}
dir=${dir:-$PWD}

# Worktrees live under <repo>/.claude/worktrees/<name> -- attribute them to
# the repo, not to the worktree directory.
dir=${dir%%/.claude/worktrees/*}

# scope/repo from ~/code/<scope>/<repo>; anywhere else, parent/basename.
if [[ "$dir" == "$HOME/code/"* ]]; then
  rest=${dir#"$HOME/code/"}
  scope=${rest%%/*}
  repo=${rest#*/}; repo=${repo%%/*}
  [[ "$repo" == "$scope" ]] && repo=""
else
  repo=$(basename "$dir")
  scope=$(basename "$(dirname "$dir")")
fi

# Lineage: which base profile this session started in, and hence which of an
# identity's per-lineage children we are allowed to switch to.
case "${ITERM_PROFILE:-}" in
  Default|*"(Window)") base="Default";       suffix=" (Window)" ;;
  *)                   base="Hotkey Window"; suffix="" ;;
esac

# The profile a plain shell in this directory would pick -- shared with
# ~/.config/shell/iterm-location.zsh's bucket, and what "end" reverts to.
case "$scope" in
  soilytix) shell_profile="Soilytix$suffix" ;;
  *)        shell_profile="$base" ;;
esac

# --- end: give the tab back before doing anything else ---
if [[ "$event" == "end" ]]; then
  # Profile first: it drops session overrides, which would wipe the badge.
  set_profile "$shell_profile"
  add_osc '\033]1337;SetBadgeFormat=%s\007' ""
  for v in ccAgent ccModel ccMode ccName ccState ccColor \
           ccCostOk ccCostWarn ccCostHigh \
           ccCtxOk ccCtxWarn ccCtxHigh ccLimitOk ccLimitWarn ccLimitHigh; do
    set_var "$v" ""
  done
  # The location is handed over, not cleared: nothing runs chpwd when the
  # agent exits, so clearing it would leave the bar blank until the next cd.
  set_where
  exit 0
fi

mode=$(jqp '.permission_mode')
model=$(jqp '.model.display_name')

# Remote host: just flag that we're not local -- no per-host styling.
remote=""
[[ -n "${SSH_CONNECTION:-}${SSH_TTY:-}" ]] && remote=$(hostname -s 2>/dev/null)

case "$event" in
  attn) state=attn; colour=ee7931 ;;   # warn -- the only state that tints a tab
  idle) state=idle; colour="" ;;
  *)    state=busy; colour="" ;;
esac

# Agent identity is the profile, independent of scope and state. It goes
# first: switching profile reapplies every profile key and drops session
# overrides, which would otherwise wipe the badge and user vars set below.
# macOS appearance is the profile's own business.
# An attached session re-asserts it on every prompt instead of once: its own
# "start" fired in another terminal or in none, and detach/re-attach can hand
# the session to a different tab at any time. A prompt is the moment the tab is
# actually being looked at, and SetProfile is idempotent.
if [[ "$event" == "start" || ( -n "$attached" && "$event" == "busy" ) ]]; then
  case "$agent" in
    claude) set_profile "Claude$suffix" ;;
    codex)  set_profile "Codex$suffix" ;;
  esac
fi

set_var ccState "$state"
set_var ccColor "$colour"

# Identity is stable for the session; only start knows the payload that
# carries it, and re-sending it on every turn is free anyway.
if [[ "$event" == "start" || "$event" == "busy" ]]; then
  set_var ccAgent "$agent"
  set_var ccScope "$scope"
  set_var ccRepo  "$repo"
  # The location chip / ccMode are pre-composed display strings, padding,
  # units and separators included, because the status bar drops empty
  # components -- an expression like "\(user.ccScope?)/\(user.ccRepo?)" would
  # render a bare "soilytix/" at a scope root, and the component would never be
  # empty enough to drop.
  set_where
  case "$mode" in
    plan)              set_var ccMode "plan" ;;
    acceptEdits)       set_var ccMode "accept edits" ;;
    bypassPermissions) set_var ccMode "⚠ bypass" ;;
    *)                 set_var ccMode "" ;;   # default/auto is the norm here
  esac
  [[ -n "$model" ]] && set_var ccModel "$model"

  # The badge is the agent's own mark -- which tool holds this pane. Where you
  # are is the status bar's job, so the badge never repeats it. The
  # glyphs are Nerd Font private-use codepoints, written literally because
  # macOS's stock bash 3.2 has no $'\uXXXX'; every badge font here is a Nerd
  # Font. An unrecognised agent falls back to the repo name.
  case "$agent" in
    claude) badge="" ;;
    codex)  badge="" ;;   # OpenAI
    *)      badge='\(user.ccRepo)' ;;
  esac
  [[ -n "$remote" ]] && badge+=$'\n'"on $remote"
  add_osc '\033]1337;SetBadgeFormat=%s\007' \
    "$(printf '%s' "$badge" | base64 | tr -d '\n')"
fi

exit 0

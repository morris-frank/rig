# Tints the iTerm2 tab and switches the color preset by location, mirroring
# the scope buckets and preset choice in ~/.claude/hooks/iterm-agent-state.sh
# (shell_preset there). A Claude/Codex session's own state/identity always
# wins while it's running: nothing cd's while an agent holds the foreground,
# so this and the hook never race for the same tab.
[[ "$LC_TERMINAL" == "iTerm2" ]] || return

_iterm_location_tab_color() {
  local scope preset
  case "$PWD" in
    "$HOME"/code/soilytix*)     scope=1ab172; preset=Soilytix ;;  # Mint       -- company work
    "$HOME"/code/morris-frank*) scope=d78a7a; preset=Default  ;;  # Terracotta -- own repos
    *)                          scope=29332e; preset=Default  ;;  # Obsidian   -- everywhere else
  esac
  printf '\033]1337;SetColors=tab=%s\007' "$scope"
  printf '\033]1337;SetColors=preset=%s\007' "$preset"
}

autoload -Uz add-zsh-hook
add-zsh-hook chpwd _iterm_location_tab_color
_iterm_location_tab_color

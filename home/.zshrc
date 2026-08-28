 # =============================================================================
# ~/.zshrc
# ========================================================
# Maximum lines kept in memory
export HISTSIZE=100000
# Maximum lines saved to $HISTFILE
export SAVEHIST=100000
# Like INC_APPEND_HISTORY + re-read history whenever accessing it
setopt SHARE_HISTORY

# -----------------------------------------------------------------------------
# Prompt
# -----------------------------------------------------------------------------
eval "$(starship init zsh)"

# preexec() {
#   clear
# }

# -----------------------------------------------------------------------------
# Keymap and navigation
# -----------------------------------------------------------------------------
autoload -U select-word-style
select-word-style bash
zstyle ':zle:*' word-chars ''

bindkey "^[b" backward-word
bindkey "^[f" forward-word
bindkey "^[^?" backward-kill-word

# -----------------------------------------------------------------------------
# PATH
# -----------------------------------------------------------------------------
export PATH="/opt/homebrew/bin:/opt/homebrew/sbin:$PATH"
export PATH="/opt/homebrew/opt/postgresql@15/bin:$PATH"

export PNPM_HOME="$HOME/Library/pnpm"
case ":$PATH:" in
*":$PNPM_HOME:"*) ;;
*) export PATH="$PNPM_HOME:$PATH" ;;
esac
export PATH="$HOME/.local/bin:$PATH"

# -----------------------------------------------------------------------------
# Tool shims / version managers
# -----------------------------------------------------------------------------
# Keep before Python/Node-dependent aliases and functions.
[[ -x "$HOME/.local/bin/mise" ]] && eval "$("$HOME/.local/bin/mise" activate zsh)"

# -----------------------------------------------------------------------------
# Core aliases
# -----------------------------------------------------------------------------
alias q='exit'
alias s='sudo '

alias o='open '
alias n='nano '
alias code='cursor -n '
#alias cot='cot --new '
alias obs='obsidian '

alias l='eza -ar --smart-group -F always --icons=always --color=always --no-user --header --git --hyperlink=always'
alias ls='eza -lar --smart-group -F always --icons=always --color=always --color-scale all --color-scale-mode gradient --sort=age --no-permissions --no-user --header --git --time-style=relative --hyperlink=always'
alias lsc='eza -lar --smart-group -F always --icons=always --color=always --color-scale all --color-scale-mode gradient --sort=age --no-permissions --no-user --header --git --time-style=relative --hyperlink=always --code=both'
alias tree='eza --git --tree'


alias enf='env|fzf'
alias m='mise '

alias cat='bat --style=auto,-numbers --theme-dark=gruvbox-dark --theme-light=gruvbox-light '
# alias find='fd '

alias g='git '
alias gd='git diff '
alias gadd='git add -A '
alias gs='git status '
# alias gc='git commit -m '
alias gc='git-go-commit'
alias gsm='git switch main && git pull && git worktree list && git branch --list '
alias gwl='git worktree list '
alias gbl='git branch --list '
alias gl='git worktree list && git branch --list '
alias gwr='git worktree remove '
alias gbr='git branch -D '
alias gp='git push origin '
alias got='git-go'

alias cl='claude '
alias cr='claude -r '

# alias l='luigi '
alias ..='cd ..'
alias ...='cd ../..'

clip() {
    pbcopy < "$1"
}

# Run a command, fzf-pick one line, copy its absolute path to the clipboard.
# With no args, lists files and folders in the current directory.
# e.g. pick   pick fd .   pick git ls-files
pick() {
  local sel
  if (( $# )); then
    sel=$("$@" | fzf) || return 1
  elif command -v fd >/dev/null 2>&1; then
    sel=$(fd . --max-depth 1 | fzf) || return 1
  else
    sel=$(find . -mindepth 1 -maxdepth 1 ! -name '.*' | fzf) || return 1
  fi
  sel="${sel:A}"
  print -r -- "$sel" | pbcopy
  print -r -- "$sel"
}

soilytix-file-inbox() {
  local source="$1"
  local filename="${source:t}"
  local inbox="$HOME/code/morris-frank/vault/_inbox"
  local target="$filename"

  if [[ ! "$filename" =~ '^[0-9]{4}-[0-9]{2}-[0-9]{2} ' ]]; then
    target="$(date +%F) $filename"
  fi

  mv -- "$source" "$inbox/$target"
}


# -----------------------------------------------------------------------------
# Navigation
# -----------------------------------------------------------------------------
if command -v zoxide >/dev/null 2>&1; then
	eval "$(zoxide init zsh)"
	alias c='z '
else
	alias c='cd '
fi

# -----------------------------------------------------------------------------
# Completions
# -----------------------------------------------------------------------------
fpath=("$HOME/.local/share/git" "$HOME/.local/share/zsh/completions" $fpath)

autoload -Uz compinit
compinit

autoload -Uz bashcompinit
bashcompinit

compdef g=git
compdef ga=git
compdef gd=git
compdef gc=git
compdef gadd=git
compdef m=mise

[[ -f '/opt/homebrew/share/google-cloud-sdk/completion.zsh.inc' ]] &&
	source '/opt/homebrew/share/google-cloud-sdk/completion.zsh.inc'

[[ -f '/opt/homebrew/opt/gdal/etc/bash_completion.d/gdalinfo' ]] &&
	source '/opt/homebrew/opt/gdal/etc/bash_completion.d/gdalinfo'

source <(fzf --zsh)

# -----------------------------------------------------------------------------
# Pip completion
# -----------------------------------------------------------------------------
__pip() {
	compadd $(COMP_WORDS="$words[*]" \
		COMP_CWORD=$((CURRENT - 1)) \
		PIP_AUTO_COMPLETE=1 "$words[1]" 2>/dev/null)
}

if [[ $zsh_eval_context[-1] == loadautofunc ]]; then
	__pip "$@"
else
	compdef __pip -P 'pip[0-9.]#'
fi

export PYTHONBREAKPOINT=ipdb.set_trace

# -----------------------------------------------------------------------------
# Local env / secrets
# -----------------------------------------------------------------------------
[[ -f "$HOME/.config/shell/env.zsh" ]] && source "$HOME/.config/shell/env.zsh"

fpath+=~/.zfunc; autoload -Uz compinit; compinit

ls-latest() {
  local epoch file

  if git rev-parse --is-inside-work-tree >/dev/null 2>&1; then
    git ls-files -co --exclude-standard -z
  else
    find . -path '*/.*' -prune -o -type f -print0
  fi |
    xargs -0 stat -f '%m %N' |
    sort -nr |
    head -20 |
    while IFS=' ' read -r epoch file; do
      printf '%s  %s\n' "$(date -r "$epoch" '+%Y-%m-%d %H:%M')" "$file"
    done
}



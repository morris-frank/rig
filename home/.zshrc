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
alias gc='git-go-commit'
alias gsm='git switch main && git pull && git worktree list && git branch --list '
alias gwl='git worktree list '
alias gbl='git branch --list '
alias gl='git worktree list && git branch --list && git log'
alias gwr='git worktree remove '
alias gbr='git branch -D '
alias gp='git push origin '
alias got='git-go'
alias gpr='gh pr create --fill'
alias gcpr='git-go-commit && gh pr create --fill && git switch main && git pull && git worktree list && git branch --list'
alias gprune='git-go-prune'

# fzf-pick an open PR (repo inferred from the current folder) and squash-merge it.
# Extra args pass through to gh, e.g. gmerge --delete-branch
gmerge() {
  local repo pr
  repo=$(gh repo view --json nameWithOwner -q .nameWithOwner 2>/dev/null) \
    || repo="$(gh api user -q .login)/$(basename "$PWD")"
  pr=$(GH_REPO=$repo gh pr list --limit 50 --json number,title,headRefName \
         --jq '.[] | "\(.number)\t\(.title)\t\(.headRefName)"' \
       | fzf --delimiter='\t' --preview="GH_REPO=$repo gh pr view {1}" \
       | cut -f1) || return 1
  [[ -n $pr ]] || return 1
  read -q "?Squash-merge ${repo}#${pr}? [y/N] " || { print; return 1 }
  print
  GH_REPO=$repo gh pr merge "$pr" --squash "$@"
}

alias cl='claude '
alias clr='claude -r '
alias clp='claude -p '
clpr() {
  # claude, worktree-first, ends in a PR
  local repo; repo=$(basename "$(git rev-parse --show-toplevel 2>/dev/null || pwd)")
  claude --permission-mode auto "$* — Do not work on main/master or the root checkout. Create a git worktree on a new branch OUTSIDE this repo, as a sibling folder: 'git worktree add ../${repo}-<branch> -b <branch>' (never inside the repo directory). Do the work there, commit, then open a PR with 'gh pr create --fill'."
}


alias ..='cd ..'
alias ...='cd ../..'

clip() {
    pbcopy < "$1"
}

# Run a command, fzf-pick one line, copy its absolute path to the clipboard.
# With no args, lists the current directory itself plus its files and folders.
# e.g. pick   pick fd .   pick git ls-files
pick() {
  local sel
  if (( $# )); then
    sel=$("$@" | fzf) || return 1
  elif command -v fd >/dev/null 2>&1; then
    sel=$({ print -r -- .; fd . --max-depth 1 } | fzf) || return 1
  else
    sel=$({ print -r -- .; find . -mindepth 1 -maxdepth 1 ! -name '.*' } | fzf) || return 1
  fi
  sel="${sel:A}"
  print -r -- "$sel" | pbcopy
  print -r -- "$sel"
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


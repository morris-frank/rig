# =============================================================================
# ~/.zshrc
# =============================================================================
#
# Cheat-sheet
# -----------
# Navigation:
#   c foo                  fuzzy jump with zoxide
#   zi                     interactive zoxide picker
#   .. / ...               up one / two dirs
#
# Files:
#   ls                     eza -la --git
#   l                      eza
#   tree                   eza --tree --git
#   cat file               bat file
#   find pattern           fd pattern
#
# Search / data:
#   rg foo                 fast recursive grep, respects .gitignore
#   curl ... | jq '.'      JSON
#   yq '.foo' file.yml     YAML
#
# Git:
#   delta                  configured as git pager if enabled in ~/.gitconfig
#
# System:
#   dust                   disk usage by directory
#   duf                    filesystem usage
#
# Workflow:
#   find . -name '*.py' | entr pytest
#   atuin                  shell history search
#
# Health:
#   doctor                 check expected CLI tools / paths
#
# =============================================================================

# -----------------------------------------------------------------------------
# Prompt
# -----------------------------------------------------------------------------
setopt promptsubst
autoload -Uz vcs_info
zstyle ':vcs_info:git:*' formats ' %F{244}⎇ %f%F{220}%b%f'
zstyle ':vcs_info:*' enable git

precmd() {
	vcs_info
	local env_name=''
	if [[ -n $CONDA_DEFAULT_ENV ]]; then
		env_name=" %F{244}∈%f%F{111}${CONDA_DEFAULT_ENV}%f"
	elif [[ -n $VIRTUAL_ENV ]]; then
		env_name=" %F{244}∈%f%F{111}${VIRTUAL_ENV:t}%f"
	fi

	RPS1="%F{244}%~%f${vcs_info_msg_0_}${env_name}"
}
PROMPT='%(?.%F{green}.%F{red})•%f '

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
export PATH="$HOME/.local/bin:$PATH"
export PATH="/opt/homebrew/bin:/opt/homebrew/sbin:$PATH"
export PATH="/opt/homebrew/opt/postgresql@15/bin:$PATH"

export PNPM_HOME="$HOME/Library/pnpm"
case ":$PATH:" in
*":$PNPM_HOME:"*) ;;
*) export PATH="$PNPM_HOME:$PATH" ;;
esac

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
alias code='cursor --classic '
alias cot='cot --new '
alias obs='obsidian '

alias l='eza'
alias ls='eza -la --git'
alias tree='eza --git --tree'

alias cat='bat --style=auto,-numbers --theme-dark=gruvbox-dark --theme-light=gruvbox-light '
alias find='fd '

alias ..='cd ..'
alias ...='cd ../..'

clip() {
    pbcopy < "$1"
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
fpath=("$HOME/.local/share/git" $fpath)

autoload -Uz compinit
compinit

autoload -Uz bashcompinit
bashcompinit

[[ -f '/opt/homebrew/share/google-cloud-sdk/completion.zsh.inc' ]] &&
	source '/opt/homebrew/share/google-cloud-sdk/completion.zsh.inc'

[[ -f '/opt/homebrew/opt/gdal/etc/bash_completion.d/gdalinfo' ]] &&
	source '/opt/homebrew/opt/gdal/etc/bash_completion.d/gdalinfo'

export PROJ_DATA="/opt/homebrew/opt/proj/share/proj"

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

# -----------------------------------------------------------------------------
# Micromamba / Python
# -----------------------------------------------------------------------------
export MAMBA_EXE="$HOME/.local/bin/micromamba"
export MAMBA_ROOT_PREFIX="$HOME/mamba"

if [[ -x $MAMBA_EXE ]]; then
	__mamba_setup="$("$MAMBA_EXE" shell hook --shell zsh --root-prefix "$MAMBA_ROOT_PREFIX" 2>/dev/null)"
	if [[ $? -eq 0 ]]; then
		eval "$__mamba_setup"
	else
		alias micromamba="$MAMBA_EXE"
	fi
	unset __mamba_setup
fi

alias m='micromamba'
alias mamba='micromamba'
alias conda='micromamba'

# Auto-activate default env. Disable if startup gets slow.
if command -v micromamba >/dev/null 2>&1; then
	micromamba activate basic
fi

py() {
	if command -v ipython >/dev/null 2>&1; then
		ipython "$@"
	else
		python "$@"
	fi
}

alias ipy='py'
export PYTHONBREAKPOINT=ipdb.set_trace

# -----------------------------------------------------------------------------
# Local env / secrets
# -----------------------------------------------------------------------------
[[ -f "$HOME/.config/shell/env.zsh" ]] && source "$HOME/.config/shell/env.zsh"
[[ -f "$HOME/.config/shell/secrets.zsh" ]] && source "$HOME/.config/shell/secrets.zsh"

# -----------------------------------------------------------------------------
# Doctor
# -----------------------------------------------------------------------------
zshrc-doctor() {
	local missing=0

	local bins=(
		brew
		eza
		bat
		fd
		rg
		fzf
		zoxide
		jq
		yq
		dust
		duf
		entr
		atuin
		delta
		mise
		micromamba
		gcloud
		psql
		cot
		cursor
	)

	echo "CLI tools"
	echo "---------"

	for bin in "${bins[@]}"; do
		if command -v "$bin" >/dev/null 2>&1; then
			printf "✓ %-12s %s\n" "$bin" "$(command -v "$bin")"
		else
			printf "✗ %-12s missing\n" "$bin"
			missing=1
		fi
	done

	echo
	echo "Important paths"
	echo "---------------"

	local paths=(
		"$HOME/.local/bin"
		"/opt/homebrew/bin"
		"/opt/homebrew/opt/postgresql@15/bin"
		"$PNPM_HOME"
		"$MAMBA_ROOT_PREFIX"
		"$PROJ_DATA"
		"$HOME/.config/shell/env.zsh"
		"$HOME/.config/shell/secrets.zsh"
	)

	for path in "${paths[@]}"; do
		if [[ -e $path ]]; then
			printf "✓ %s\n" "$path"
		else
			printf "✗ %s\n" "$path"
			missing=1
		fi
	done

	echo
	echo "Shell integration"
	echo "-----------------"

	if command -v z >/dev/null 2>&1; then
		echo "✓ zoxide shell hook loaded"
	else
		echo "✗ zoxide shell hook not loaded"
		missing=1
	fi

	if command -v micromamba >/dev/null 2>&1 && [[ -n $CONDA_PREFIX ]]; then
		echo "✓ micromamba env active: $CONDA_PREFIX"
	elif command -v micromamba >/dev/null 2>&1; then
		echo "△ micromamba installed, no env active"
	else
		echo "✗ micromamba unavailable"
		missing=1
	fi

	if [[ $missing -eq 0 ]]; then
		echo
		echo "System looks sane."
	else
		echo
		echo "Some checks failed. The machine remains tragically physical."
		return 1
	fi
}

brew-health() {
  echo "== doctor =="
  brew doctor

  echo
  echo "== outdated =="
  brew outdated

  echo
  echo "== leaves =="
  brew leaves

  echo
  echo "== autoremove candidates =="
  brew autoremove --dry-run

  echo
  echo "== cleanup candidates =="
  brew cleanup --dry-run
}

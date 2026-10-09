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
alias ..='cd ..'
alias ...='cd ../..'
alias o='open '
alias n='nano '
alias obs='obsidian '
alias l='eza -ar --smart-group -F always --icons=always --color=always --no-user --header --git --hyperlink=always'
alias ls='eza -lar --smart-group -F always --icons=always --color=always --color-scale all --color-scale-mode gradient --sort=age --no-permissions --no-user --header --git --time-style=relative --hyperlink=always'
alias lsc='eza -lar --smart-group -F always --icons=always --color=always --color-scale all --color-scale-mode gradient --sort=age --no-permissions --no-user --header --git --time-style=relative --hyperlink=always --code=both'
alias tree='eza --git --tree'
alias enf='env|fzf'
alias m='mise '
alias mr='mise run '
alias cat='bat --style=auto,-numbers --theme-dark=gruvbox-dark --theme-light=gruvbox-light '

alias g='git '

# Local status: worktrees (when there are several), branches with upstream drift, then changes.
gs() {
  local -a wt names; local n w=0
  wt=(${(f)"$(git worktree list)"}) || return
  (( $#wt > 1 )) && print -rl -- "${wt[@]//$HOME/~}" && print
  names=(${(f)"$(git for-each-ref --format='%(refname:short)' refs/heads)"})
  for n in $names; (( w = $#n > w ? $#n : w ))
  # On GitHub the upstream is an OSC 8 link to its branch page, as in gl.
  local url=$(git remote get-url origin 2>/dev/null | sed -E 's#^git@([^:]+):#https://\1/#; s#^ssh://git@#https://#; s#\.git$##')
  local up='%(color:cyan)%(upstream:short)%(color:reset)'
  [[ $url == https://github.com/* ]] && up="%(if)%(upstream)%(then)%1b]8;;$url/tree/%(upstream:lstrip=3)%1b\\$up%1b]8;;%1b\\%(end)"
  git for-each-ref --sort=-committerdate --color=always refs/heads --format="%(HEAD) %(color:bold green)%(align:$w)%(refname:short)%(end)%(color:reset)  %(color:blue)%(align:14)%(committerdate:relative)%(end)%(color:reset) $up %(color:yellow)%(upstream:track)%(color:reset)"
  print
  local st=$(git -c color.status=always status -s "$@")
  [[ -z $st ]] && { print -P '%F{8}clean%f'; return }
  # One line per path: an over-long path loses its head to a leading ellipsis instead of wrapping.
  print -r -- "$st" | W=$COLUMNS perl -CS -pe 's{^((?:(?:\e\[[\d;]*m)*[^\e]){2}(?:\e\[[\d;]*m)* )(.*)$}{my ($p, $f) = ($1, $2); my $n = $ENV{W} - 4; $p . ($n > 10 && length $f > $n ? "\x{2026}" . substr($f, -($n - 1)) : $f)}e'
}

# Refresh: git-prune (stale lock, switch to main, fetch, prune branches/worktrees), pull, then gs.
# -k keeps every branch and worktree: just switch to main.
gr() {
  if [[ $1 == -k ]]; then git switch main; else git-prune "$@"; fi && git pull && gs
}

# Condensed graph log, newest last: HEAD and upstream side by side, hash and (#PR) as OSC 8 links on GitHub.
gl() {
  local url=$(git remote get-url origin 2>/dev/null | sed -E 's#^git@([^:]+):#https://\1/#; s#^ssh://git@#https://#; s#\.git$##')
  local hash='%C(yellow)%h%C(reset)' refs=(HEAD)
  git rev-parse -q --verify '@{u}' >/dev/null && refs+=('@{u}')
  (( $# )) && refs=()
  [[ $url == https://github.com/* ]] && hash="%x1b]8;;$url/commit/%H%x1b\\$hash%x1b]8;;%x1b\\"
  git --no-pager log --graph --color=always -n 30 --date=format-local:'%m-%d %H:%M' \
    --format="$hash %C(blue)%ad%C(reset)%C(auto)%d%C(reset) %s" "${refs[@]}" "$@" |
    U=${(M)url:#https://github.com/*} perl -ne '
      s{\(#(\d+)\)}{(\e]8;;$ENV{U}/pull/$1\e\\#$1\e]8;;\e\\)}g if $ENV{U};
      s{^((?:\e\[[\d;]*m|[*|/\\ _])*)}{$1 =~ tr|/\\|\\/|r}e;  # newest at the bottom: flip the graph
      unshift @l, $_; END { print @l }'
}

# Changed files in fzf, each one's diff against HEAD in the preview; enter pages it. Args: plain `git diff HEAD`.
gd() (
  (( $# )) && exec git diff HEAD "$@"
  cd "$(git rev-parse --show-toplevel)" || exit
  local files=$(git status --porcelain -uall | sed -E 's/^(..) (.* -> )?/\1\t/')
  [[ -n $files ]] || { print -P '%F{8}clean%f'; exit }
  local show='if [ {1} = "??" ]; then git diff --no-index -- /dev/null {2}; else git diff HEAD -- {2}; fi'
  print -r -- "$files" | fzf --delimiter='\t' --reverse --no-sort \
    --preview "$show | delta --paging=never --width=\$FZF_PREVIEW_COLUMNS" \
    --preview-window=right,75%,border-left --bind "enter:execute($show | delta)"
)
alias gc='git-auto-commit'
alias gcb='git-auto-commit -b'
alias gcpr='git-auto-commit -pr'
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
  GH_REPO=$repo gh pr merge "$pr" --squash "$@" && gr
}

function _cl { if (( $# )); then claude "$*"; else claude; fi; }
alias cl='noglob _cl'
alias cl.='cd $HOME/code; noglob _cl'
alias clr='claude -r '
function _clp { claude -p "$*"; }
alias clp='noglob _clp'  # noglob so ? and * in prompts don't trigger glob errors
clpr() {
  # claude, worktree-first, ends in a PR
  local repo; repo=$(basename "$(git rev-parse --show-toplevel 2>/dev/null || pwd)")
  claude --permission-mode auto "$* — Do not work on main/master or the root checkout. Create a git worktree on a new branch OUTSIDE this repo, as a sibling folder: 'git worktree add ../${repo}-<branch> -b <branch>' (never inside the repo directory). Do the work there, commit, then open a PR with 'gh pr create --fill'."
}




# Copy a file's contents to the clipboard. With no file, fzf-pick one: from a
# command's output if given, else files in the current directory.
# e.g. clip notes.md   clip   clip fd -e md
clip() {
  local sel
  if (( $# == 1 )) && [[ -f $1 ]]; then
    sel=$1
  elif (( $# )); then
    sel=$("$@" | fzf) || return 1
  elif command -v fd >/dev/null 2>&1; then
    sel=$(fd . --no-ignore --max-depth 1 --type f | fzf) || return 1
  else
    sel=$(find . -mindepth 1 -maxdepth 1 -type f ! -name '.*' | fzf) || return 1
  fi
  pbcopy < "$sel" && print -r -- "${sel:A}"
}

# Run a command, fzf-pick one line, copy its absolute path to the clipboard.
# With no args, lists the current directory itself plus its files and folders.
# e.g. pick   pick fd .   pick git ls-files
pick() {
  local sel
  if (( $# )); then
    sel=$("$@" | fzf) || return 1
  elif command -v fd >/dev/null 2>&1; then
    sel=$({ print -r -- .; fd . --no-ignore --max-depth 1 } | fzf) || return 1
  else
    sel=$({ print -r -- .; find . -mindepth 1 -maxdepth 1 ! -name '.*' } | fzf) || return 1
  fi
  sel="${sel:A}"
  print -r -- "$sel" | pbcopy
  print -r -- "$sel"
}

# fzf over markdown files under a dir (default .), glow-rendered preview; enter pages the pick in glow.
mdf() {
  local sel
  sel=$(fd -e md "$@" | fzf --preview 'glow -s dark -w $FZF_PREVIEW_COLUMNS {}') || return 1
  glow -p "$sel"
}

# Live ripgrep in fzf, one row per file ranked by match count (rg reruns per keystroke); ctrl-t toggles
# fuzzy-filtering the file names. Preview: the file's matches in context; enter copies the path and prints it.
rgf() {
  local rg='rg --count-matches --with-filename --smart-case --color=never -t markdown -t txt -t rst -t org'
  local rank="sed -E 's/^(.*):([0-9]+)\$/\\2:\\1/' | sort -t: -k1,1nr"
  # The rg pattern, even in fzf mode, where ctrl-t has parked it in /tmp/rgf-r.
  local pat='p={q}; [[ $FZF_PROMPT == fzf* ]] && p=$(</tmp/rgf-r);'
  fzf --disabled --query "$*" --prompt 'rg> ' --delimiter : --nth 2.. --header 'ctrl-t: rg ⇄ fzf' \
    --bind "start:reload:$rg -- {q} | $rank" \
    --bind "change:reload:sleep 0.1; $rg -- {q} | $rank" \
    --bind 'ctrl-t:transform:[[ ! $FZF_PROMPT =~ rg ]] &&
      echo "rebind(change)+change-prompt(rg> )+disable-search+transform-query:echo \{q} > /tmp/rgf-f; cat /tmp/rgf-r" ||
      echo "unbind(change)+change-prompt(fzf> )+enable-search+transform-query:echo \{q} > /tmp/rgf-r; cat /tmp/rgf-f"' \
    --preview "$pat"' hl() { rg --color=always --colors match:bg:yellow --colors match:fg:black --smart-case "$@"; }
      [[ {2..} == *.md ]] && glow -s dark -w $FZF_PREVIEW_COLUMNS {2..} | hl --passthru -- "$p" ||
        hl --line-number --context 2 -- "$p" {2..}' \
    --preview-window 'right,60%,border-left' \
    --bind 'enter:become(printf %s {2..} | pbcopy; echo {2..})'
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

# Aliases (g, m, …) complete as what they expand to; only the git wrapper functions need telling.
compdef _git gs=git-status gd=git-diff gl=git-log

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
export GITLEAKS_CONFIG="$HOME/.config/gitleaks/gitleaks.toml"

# -----------------------------------------------------------------------------
# iTerm2 tab color by location (consistent with agent-session theming)
# -----------------------------------------------------------------------------
[[ -f "$HOME/.config/shell/iterm-location.zsh" ]] && source "$HOME/.config/shell/iterm-location.zsh"

fpath+=~/.zfunc; autoload -Uz compinit; compinit

compdef _mario mario

# zsh completion for mario                                -*- shell-script -*-

__mario_debug()
{
    local file="$BASH_COMP_DEBUG_FILE"
    if [[ -n ${file} ]]; then
        echo "$*" >> "${file}"
    fi
}

_mario()
{
    local shellCompDirectiveError=1
    local shellCompDirectiveNoSpace=2
    local shellCompDirectiveNoFileComp=4
    local shellCompDirectiveFilterFileExt=8
    local shellCompDirectiveFilterDirs=16
    local shellCompDirectiveKeepOrder=32

    local lastParam lastChar flagPrefix requestComp out directive comp lastComp noSpace keepOrder
    local -a completions

    __mario_debug "\n========= starting completion logic =========="
    __mario_debug "CURRENT: ${CURRENT}, words[*]: ${words[*]}"

    # The user could have moved the cursor backwards on the command-line.
    # We need to trigger completion from the $CURRENT location, so we need
    # to truncate the command-line ($words) up to the $CURRENT location.
    # (We cannot use $CURSOR as its value does not work when a command is an alias.)
    words=("${=words[1,CURRENT]}")
    __mario_debug "Truncated words[*]: ${words[*]},"

    lastParam=${words[-1]}
    lastChar=${lastParam[-1]}
    __mario_debug "lastParam: ${lastParam}, lastChar: ${lastChar}"

    # For zsh, when completing a flag with an = (e.g., mario -n=<TAB>)
    # completions must be prefixed with the flag
    setopt local_options BASH_REMATCH
    if [[ "${lastParam}" =~ '-.*=' ]]; then
        # We are dealing with a flag with an =
        flagPrefix="-P ${BASH_REMATCH}"
    fi

    # Prepare the command to obtain completions
    requestComp="${words[1]} __complete ${words[2,-1]}"
    if [ "${lastChar}" = "" ]; then
        # If the last parameter is complete (there is a space following it)
        # We add an extra empty parameter so we can indicate this to the go completion code.
        __mario_debug "Adding extra empty parameter"
        requestComp="${requestComp} \"\""
    fi

    __mario_debug "About to call: eval ${requestComp}"

    # Use eval to handle any environment variables and such
    out=$(eval ${requestComp} 2>/dev/null)
    __mario_debug "completion output: ${out}"

    # Extract the directive integer following a : from the last line
    local lastLine
    while IFS='\n' read -r line; do
        lastLine=${line}
    done < <(printf "%s\n" "${out[@]}")
    __mario_debug "last line: ${lastLine}"

    if [ "${lastLine[1]}" = : ]; then
        directive=${lastLine[2,-1]}
        # Remove the directive including the : and the newline
        local suffix
        (( suffix=${#lastLine}+2))
        out=${out[1,-$suffix]}
    else
        # There is no directive specified.  Leave $out as is.
        __mario_debug "No directive found.  Setting do default"
        directive=0
    fi

    __mario_debug "directive: ${directive}"
    __mario_debug "completions: ${out}"
    __mario_debug "flagPrefix: ${flagPrefix}"

    if [ $((directive & shellCompDirectiveError)) -ne 0 ]; then
        __mario_debug "Completion received error. Ignoring completions."
        return
    fi

    local activeHelpMarker="_activeHelp_ "
    local endIndex=${#activeHelpMarker}
    local startIndex=$((${#activeHelpMarker}+1))
    local hasActiveHelp=0
    while IFS='\n' read -r comp; do
        # Check if this is an activeHelp statement (i.e., prefixed with $activeHelpMarker)
        if [ "${comp[1,$endIndex]}" = "$activeHelpMarker" ];then
            __mario_debug "ActiveHelp found: $comp"
            comp="${comp[$startIndex,-1]}"
            if [ -n "$comp" ]; then
                compadd -x "${comp}"
                __mario_debug "ActiveHelp will need delimiter"
                hasActiveHelp=1
            fi

            continue
        fi

        if [ -n "$comp" ]; then
            # If requested, completions are returned with a description.
            # The description is preceded by a TAB character.
            # For zsh's _describe, we need to use a : instead of a TAB.
            # We first need to escape any : as part of the completion itself.
            comp=${comp//:/\\:}

            local tab="$(printf '\t')"
            comp=${comp//$tab/:}

            __mario_debug "Adding completion: ${comp}"
            completions+=${comp}
            lastComp=$comp
        fi
    done < <(printf "%s\n" "${out[@]}")

    # Add a delimiter after the activeHelp statements, but only if:
    # - there are completions following the activeHelp statements, or
    # - file completion will be performed (so there will be choices after the activeHelp)
    if [ $hasActiveHelp -eq 1 ]; then
        if [ ${#completions} -ne 0 ] || [ $((directive & shellCompDirectiveNoFileComp)) -eq 0 ]; then
            __mario_debug "Adding activeHelp delimiter"
            compadd -x "--"
            hasActiveHelp=0
        fi
    fi

    if [ $((directive & shellCompDirectiveNoSpace)) -ne 0 ]; then
        __mario_debug "Activating nospace."
        noSpace="-S ''"
    fi

    if [ $((directive & shellCompDirectiveKeepOrder)) -ne 0 ]; then
        __mario_debug "Activating keep order."
        keepOrder="-V"
    fi

    if [ $((directive & shellCompDirectiveFilterFileExt)) -ne 0 ]; then
        # File extension filtering
        local filteringCmd
        filteringCmd='_files'
        for filter in ${completions[@]}; do
            if [ ${filter[1]} != '*' ]; then
                # zsh requires a glob pattern to do file filtering
                filter="\*.$filter"
            fi
            filteringCmd+=" -g $filter"
        done
        filteringCmd+=" ${flagPrefix}"

        __mario_debug "File filtering command: $filteringCmd"
        _arguments '*:filename:'"$filteringCmd"
    elif [ $((directive & shellCompDirectiveFilterDirs)) -ne 0 ]; then
        # File completion for directories only
        local subdir
        subdir="${completions[1]}"
        if [ -n "$subdir" ]; then
            __mario_debug "Listing directories in $subdir"
            pushd "${subdir}" >/dev/null 2>&1
        else
            __mario_debug "Listing directories in ."
        fi

        local result
        _arguments '*:dirname:_files -/'" ${flagPrefix}"
        result=$?
        if [ -n "$subdir" ]; then
            popd >/dev/null 2>&1
        fi
        return $result
    else
        __mario_debug "Calling _describe"
        if eval _describe $keepOrder "completions" completions $flagPrefix $noSpace; then
            __mario_debug "_describe found some completions"

            # Return the success of having called _describe
            return 0
        else
            __mario_debug "_describe did not find completions."
            __mario_debug "Checking if we should do file completion."
            if [ $((directive & shellCompDirectiveNoFileComp)) -ne 0 ]; then
                __mario_debug "deactivating file completion"

                # We must return an error code here to let zsh know that there were no
                # completions found by _describe; this is what will trigger other
                # matching algorithms to attempt to find completions.
                # For example zsh can match letters in the middle of words.
                return 1
            else
                # Perform file completion
                __mario_debug "Activating file completion"

                # We must return the result of this command, so it must be the
                # last command, or else we must store its result to return it.
                _arguments '*:filename:_files'" ${flagPrefix}"
            fi
        fi
    fi
}

# don't run the completion function when being source-ed or eval-ed
if [ "$funcstack[1]" = "_mario" ]; then
    _mario
fi

# mario's binaries, with the checkout's mise env (mise.local.toml there holds every MARIO_* setting),
# in a subshell so the caller's directory and environment are untouched.
# A MARIO_* the caller set (`MARIO_VAULT_DIR=/tmp/x poltergust …`) outranks the checkout's.
mario_env() {
  local own; own=$(typeset -px | grep '^export MARIO_')
  eval "$(cd -q "$HOME/code/soilytix/mario" && mise env -s zsh 2>/dev/null)"
  eval "$own"
}
# rosalina is the loop's own binary: `rosalina upgrade` rebuilds it from origin/main after a merge.
rosalina() ( mario_env; exec "$HOME/bin/rosalina" "$@" )
# cappy and poltergust are the checkout's dist/, fresh only as of the last `mise run build`.
cappy() ( mario_env; exec "$HOME/code/soilytix/mario/dist/cappy" "$@" )
# A workstation reads the hosted bucket: pull publishes from it and never sweeps.
# The bucket and a 1h gcloud token reach this one binary and nothing else.
poltergust() (
  mario_env
  export MARIO_GCS_BUCKET=${MARIO_GCS_BUCKET-soilytix-corpus}
  export MARIO_PROFILE=${MARIO_PROFILE:-workstation}
  export MARIO_GCS_TOKEN=${MARIO_GCS_TOKEN:-$(gcloud auth print-access-token)}
  exec "$HOME/code/soilytix/mario/dist/poltergust" "$@"
)

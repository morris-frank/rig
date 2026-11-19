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

[[ -x "/opt/homebrew/bin/psychic" ]] && eval "$("/opt/homebrew/bin/psychic" zsh)"


# -----------------------------------------------------------------------------
# Core aliases
# -----------------------------------------------------------------------------
alias q='exit'
alias s='sudo '
alias ..='cd ..'
alias ...='cd ../..'
alias o='open '
alias ,='pick'
alias n='nano '
alias obs='obsidian '
alias l='eza -ar --smart-group -F always --icons=always --color=always --no-user --header --git --hyperlink=always'
alias ls='eza -lar --smart-group -F always --icons=always --color=always --color-scale all --color-scale-mode gradient --sort=age --no-permissions --no-user --header --git --time-style=relative --hyperlink=always'
alias lss='eza -la --sort=name --smart-group -F always --icons=always --color=always --color-scale all --color-scale-mode gradient --no-permissions --no-user --header --git --time-style=relative --hyperlink=always'
alias lsc='eza -lar --smart-group -F always --icons=always --color=always --color-scale all --color-scale-mode gradient --sort=age --no-permissions --no-user --header --git --time-style=relative --hyperlink=always --code=both'
alias tree='eza --git --tree'
alias enf='env|fzf'
alias m='mise '
alias mr='mise run '
alias mcl='mise config list'
alias cat='bat --style=auto,-numbers --theme-dark=gruvbox-dark --theme-light=gruvbox-light '
alias yt-dlp='noglob yt-dlp --cookies-from-browser chrome -P ~/Downloads'
function crt { cappy recording transcribe "$1" > "${1%.*}.md"; }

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
alias gp='git push'
alias gal='gcloud auth login'
alias gaal='gcloud auth application-default login'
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
alias clc='cd $HOME/code; noglob _cl'
alias clv='cd $HOME/vault; noglob _cl'
alias clpl='cd $HOME/code/soilytix/platform; noglob _cl'
alias clr='claude -r '
function _cls { claude "Find my past agent sessions matching this description: \"$*\". List the best matches, most recent first, with date, title, repo and how to resume each."; }
alias cls='noglob _cls'  # search past sessions by topics
# claude, clean slate: fresh config (no memory/plugins/MCP), file tools confined to cwd, sandbox on
function clx { CLAUDE_CONFIG_DIR="$(mktemp -d)" claude --restricted --strict-mcp-config --settings '{"sandbox":{"enabled":true}}' "$@"; }
function _clp { claude -p "$*"; }
alias clp='noglob _clp'  # noglob so ? and * in prompts don't trigger glob errors
clpr() {
  # claude, worktree-first, ends in a PR
  local repo; repo=$(basename "$(git rev-parse --show-toplevel 2>/dev/null || pwd)")
  claude --permission-mode auto "$* — Do not work on main/master or the root checkout. Create a git worktree on a new branch OUTSIDE this repo, as a sibling folder: 'git worktree add ../${repo}-<branch> -b <branch>' (never inside the repo directory). Do the work there, commit, then open a PR with 'gh pr create --fill'."
}

# Last command + its output, via iTerm2 Python API + Shell Integration
lastout() {
  uv run -q --with iterm2 python - <<'EOF'
import os, sys, iterm2

async def main(connection):
    session = os.environ["ITERM_SESSION_ID"].split(":")[-1]
    prompts = await iterm2.async_list_prompts(connection, session)
    # Newest prompt is the one running lastout itself; walk back to the last one that printed something.
    for pid in reversed(prompts[:-1]):
        prev = await iterm2.async_get_prompt_by_id(connection, session, pid)
        if not prev or not prev.output_range:
            continue
        span = iterm2.WindowedCoordRange(prev.output_range)
        out = await iterm2.SubSelection(span, iterm2.SelectionMode.CHARACTER, False).async_get_string(connection, session)
        if out.strip():
            sys.stdout.write(f"$ {prev.command}\n{out}" if prev.command else out)
            return
    sys.exit("No previous command with output found. Check that iTerm2 Shell Integration is enabled.")

iterm2.run_until_complete(main)
EOF
}
alias lc='lastout | pbcopy'
function _clo { local ctx; ctx=$(lastout) || return; claude "Fix the issue or bug visible in this terminal output. Find the root cause in the code and fix it.

$ctx${*:+

$*}"; }
alias clo='noglob _clo'  # clo [extra instructions]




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
  sel=$(fd -e md "$@" | awk -F/ '{print $NF "\t" $0}' | sort -r | cut -f2- | fzf --preview 'glow -s dark -w $FZF_PREVIEW_COLUMNS {}') || return 1
  glow -p "$sel"
}

# fzf-pick a markdown file (args as mdf), render it with typst-studio, send the PDF to Telegram.
tgmd() {
  local sel pdf
  sel=$(fd -e md "$@" | awk -F/ '{print $NF "\t" $0}' | sort -r | cut -f2- | fzf --preview 'glow -s dark -w $FZF_PREVIEW_COLUMNS {}') || return 1
  pdf="${TMPDIR:-/tmp}/${${sel:t}:r}.pdf"
  typst-studio "$sel" -o "$pdf" && telegram-send "$pdf"
}

# As tgmd, but speaks the pick with cappy speech dialogue, sends the audio and keeps it beside the .md as <name>.dialogue.<ext>. Works on a $TMPDIR copy,
# since cappy writes the audio beside its input (and would overwrite a meeting's original .mp3).
csd() {
  local sel tmp audio
  sel=$(fd -e md "$@" | awk -F/ '{print $NF "\t" $0}' | sort -r | cut -f2- | fzf --preview 'glow -s dark -w $FZF_PREVIEW_COLUMNS {}') || return 1
  tmp="${TMPDIR:-/tmp}/${sel:t}"
  cp "$sel" "$tmp" && cappy speech dialogue "$tmp" | tail -1 | read -r audio && telegram-send "$audio" &&
    cp "$audio" "${sel:r}.dialogue.${audio:e}"
}

# Audio-only .m4a from a video file or URL (ffmpeg reads http(s) directly), sent via telegram-send.
tga() {
  local name out
  name=${${1%%\?*}:t:r}
  out="${TMPDIR:-/tmp}/${name:-audio}.m4a"
  ffmpeg -hide_banner -loglevel error -y -i "$1" -vn -c:a aac -b:a 128k "$out" && telegram-send "$out"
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
fpath=("$HOME/.zfunc" "$HOME/.local/share/git" "$HOME/.local/share/zsh/completions" $fpath)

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


# mario's binaries run as installed (~/bin/cappy links into ~/Applications/Cappy.app), each reading
# its own ~/.config/mario/<binary>.env. `mise run install-local` hot-swaps all three.
path=("$HOME/bin" $path)

# Taildrop files to the Pixel: tdrop file1 file2 ...
tdrop() { /Applications/Tailscale.app/Contents/MacOS/Tailscale file cp "$@" pixel-10a:; }

eval "$(atuin init zsh)"
alias clt='tmux new -A -s claude claude'

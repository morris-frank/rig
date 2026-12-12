# =============================================================================
# ~/.zshrc
# =============================================================================

# -----------------------------------------------------------------------------
# History
# -----------------------------------------------------------------------------
HISTSIZE=100000    # lines kept in memory
SAVEHIST=100000    # lines saved to $HISTFILE
setopt SHARE_HISTORY  # INC_APPEND_HISTORY + re-read history whenever accessing it

# -----------------------------------------------------------------------------
# PATH and environment
# -----------------------------------------------------------------------------
export PNPM_HOME="$HOME/Library/pnpm"
# mario's binaries run as installed (~/bin/cappy links into ~/Applications/Cappy.app), each reading
# its own ~/.config/mario/<binary>.env. `mise run install-local` hot-swaps all three.
path=(
  "$HOME/bin"
  "$HOME/.local/bin"
  "$PNPM_HOME"
  /opt/homebrew/opt/postgresql@15/bin
  /opt/homebrew/bin
  /opt/homebrew/sbin
  $path
)
typeset -U path  # drop duplicates, first occurrence wins

export PYTHONBREAKPOINT=ipdb.set_trace
export GITLEAKS_CONFIG="$HOME/.config/gitleaks/gitleaks.toml"
# timers (brew): new jobs live in this repo and are symlinked into ~/Library/LaunchAgents.
export TIMERS_AGENTS_DIR="$HOME/code/morris-frank/rig/macos/LaunchAgents"
export TIMERS_LABEL_PREFIX="com.morris-frank."
export VISUAL="zed --wait" EDITOR="zed --wait"
[[ -f "$HOME/.config/shell/env.zsh" ]] && source "$HOME/.config/shell/env.zsh"

# Version managers and shims; keep before anything that needs Python/Node.
(( $+commands[mise] )) && eval "$(mise activate zsh)"
[[ -x /opt/homebrew/bin/psychic ]] && eval "$(/opt/homebrew/bin/psychic zsh)"

# -----------------------------------------------------------------------------
# Prompt and line editing
# -----------------------------------------------------------------------------
eval "$(starship init zsh)"

autoload -U select-word-style
select-word-style bash
zstyle ':zle:*' word-chars ''

bindkey "^[b" backward-word
bindkey "^[f" forward-word
bindkey "^[^?" backward-kill-word

# iTerm2 profile and status-bar location by cwd (consistent with agent-session theming)
[[ -f "$HOME/.config/shell/iterm-location.zsh" ]] && source "$HOME/.config/shell/iterm-location.zsh"

# -----------------------------------------------------------------------------
# Completions
# -----------------------------------------------------------------------------
fpath=("$HOME/.zfunc" "$HOME/.local/share/git" "$HOME/.local/share/zsh/completions" $fpath)

autoload -Uz compinit bashcompinit
compinit
bashcompinit

[[ -f /opt/homebrew/share/google-cloud-sdk/completion.zsh.inc ]] &&
  source /opt/homebrew/share/google-cloud-sdk/completion.zsh.inc
[[ -f /opt/homebrew/opt/gdal/etc/bash_completion.d/gdalinfo ]] &&
  source /opt/homebrew/opt/gdal/etc/bash_completion.d/gdalinfo

__pip() {
  compadd $(COMP_WORDS="$words[*]" COMP_CWORD=$((CURRENT - 1)) PIP_AUTO_COMPLETE=1 "$words[1]" 2>/dev/null)
}
compdef __pip -P 'pip[0-9.]#'

# Aliases (g, m, …) complete as what they expand to; only the git wrapper functions need telling.
compdef _git gs=git-status gd=git-diff gl=git-log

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
alias code='zed '
alias m='mise '
alias mr='mise run '
alias mcl='mise config list'
alias enf='env | fzf'
alias cat='bat --style=auto,-numbers --theme-dark=gruvbox-dark --theme-light=gruvbox-light '
alias yt-dlp='noglob yt-dlp --cookies-from-browser chrome -P ~/Downloads'
# `;` runs rig (`; args` → `rig args`). `;` is a separator, so a plain alias can't work; rewrite on Enter.
_semicolon_rig() { [[ $BUFFER == ';'* ]] && BUFFER="rig${BUFFER#;}"; zle .accept-line; }
zle -N accept-line _semicolon_rig

_eza='eza --smart-group -F always --icons=always --color=always --no-user --header --git --hyperlink=always'
_ezal="$_eza -l --color-scale all --color-scale-mode gradient --no-permissions --time-style=relative"
alias l="$_eza -ar"
alias ls="$_ezal -ar --sort=age"
alias lss="$_ezal -a --sort=name"
alias lsc="$_ezal -ar --sort=age --code=both"
alias tree='eza --git --tree'
unset _eza _ezal

if (( $+commands[zoxide] )); then
  eval "$(zoxide init zsh)"
  alias c='z '
else
  alias c='cd '
fi

# -----------------------------------------------------------------------------
# Git
# -----------------------------------------------------------------------------
alias g='git '
alias gc='git-auto-commit'
alias gcb='git-auto-commit -b'
alias gcpr='git-auto-commit -pr'
alias gp='git push'

# origin as an https URL (for OSC 8 links); empty when there is no origin.
_git_url() {
  git remote get-url origin 2>/dev/null | sed -E 's#^git@([^:]+):#https://\1/#; s#^ssh://git@#https://#; s#\.git$##'
}

# Local status: worktrees (when there are several), branches with upstream drift, then changes.
gs() {
  local -a wt names; local n w=0
  wt=(${(f)"$(git worktree list)"}) || return
  (( $#wt > 1 )) && print -rl -- "${wt[@]//$HOME/~}" && print
  names=(${(f)"$(git for-each-ref --format='%(refname:short)' refs/heads)"})
  for n in $names; (( w = $#n > w ? $#n : w ))
  # On GitHub the upstream is an OSC 8 link to its branch page, as in gl.
  local url=$(_git_url)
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
# Runs git-prune -y: never asks; drops safe ones and clean no-PR work idle 2+ days.
# -k keeps every branch and worktree: just switch to main.
gr() {
  # rebase onto @{u} instead of `git pull`: pull reads FETCH_HEAD, which VSCodium's autofetch can
  # rewrite mid-pull ("Cannot fast-forward to multiple branches"); git-prune already fetched.
  # Rebase, not --ff-only, so unpushed local commits (e.g. cappy's) replay over upstream.
  if [[ $1 == -k ]]; then git switch main && git fetch -q --no-write-fetch-head; else git-prune -y "$@"; fi && git rebase -q --autostash '@{u}' && gs
}

# Condensed graph log, newest last: HEAD and upstream side by side, hash and (#PR) as OSC 8 links on GitHub.
gl() {
  local url=$(_git_url)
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

# fzf-pick an open PR, squash-merge it, then gr.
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

# -----------------------------------------------------------------------------
# Cloud
# -----------------------------------------------------------------------------
# Over SSH (or on a Linux box with no display) a browser can't open where you
# are, so fall back to the copy-the-URL / paste-the-code-back flow.
_gauth_browser_flag() {
  if [[ -n $SSH_CONNECTION || -n $SSH_TTY ]] ||
     [[ $OSTYPE != darwin* && -z $DISPLAY && -z $WAYLAND_DISPLAY ]]; then
    print -- --no-launch-browser
  fi
}
gal()  { gcloud auth login --account=maurice@soilytix.com $(_gauth_browser_flag) "$@" }
gaal() { gcloud auth application-default login --account=maurice@soilytix.com $(_gauth_browser_flag) "$@" }

# Taildrop files to the Pixel: tdrop file1 file2 ... (no args: pick one)
tdrop() {
  (( $# )) || set -- "$(_fpick)" && [[ -n $1 ]] || return 1
  /Applications/Tailscale.app/Contents/MacOS/Tailscale file cp "$@" pixel-10a:
}

# -----------------------------------------------------------------------------
# Claude (the _fn + `noglob` alias pairs keep ? and * in prompts from globbing)
# -----------------------------------------------------------------------------
_cl() { if (( $# )); then claude "$*"; else claude; fi; }
alias cl='noglob _cl'
alias clc='cd $HOME/code; noglob _cl'
alias clpl='cd $HOME/code/soilytix/platform; noglob _cl'
_clwb() { claude "/soilytix-general:workbench-pair${*:+ $*}"; }
alias clwb='cd $HOME/code; noglob _clwb'
alias clr='claude -r '
alias clcr='cd $HOME/code; claude -r '
alias clt='tmux new -A -s claude claude'

_clp() { claude -p "$*"; }
alias clp='noglob _clp'

# Search past sessions by topic.
# rig: once
_cls() { claude "Find my past agent sessions matching this description: \"$*\". List the best matches, most recent first, with date, title, repo and how to resume each."; }
alias cls='noglob _cls'

# Clean slate: fresh config (no memory/plugins/MCP), file tools confined to cwd, sandbox on.
# rig: once
clx() { CLAUDE_CONFIG_DIR="$(mktemp -d)" claude --restricted --strict-mcp-config --settings '{"sandbox":{"enabled":true}}' "$@"; }

# Renew missing or revoked cswap logins.
cswap-relogin() (
  unset CLAUDE_CONFIG_DIR CLAUDE_SECURESTORAGE_CONFIG_DIR ANTHROPIC_API_KEY CLAUDE_CODE_OAUTH_TOKEN
  umask 077
  local roster pending row slot email org active profile auth browser failed=0 imported=0
  print 'Checking cswap logins...'
  roster=$(cswap list --json) || return 1
  pending=$(jq -r '.accounts[] | select(.usageStatus == "relogin_required" or .usageStatus == "no_credentials")
    | [.number, .email, .active, (.organizationUuid // "")] | @tsv' <<< "$roster") || return 1
  if [[ -z $pending ]]; then
    print 'No cswap accounts flagged for sign-in.'
    return 0
  fi

  if (( $+commands[pbcopy] )); then
    browser=$(mktemp) || return 1
    trap 'rm -f -- "$browser"' EXIT
    cat > "$browser" <<'EOF' || return 1
#!/bin/sh
printf '%s' "$1" | pbcopy
EOF
    chmod +x "$browser" || return 1
    export BROWSER="$browser"
  fi

  for row in ${(f)pending}; do
    IFS=$'\t' read -r slot email active org <<< "$row"
    print -r -- "Sign in as $email (cswap slot $slot)."
    if [[ -n $browser ]]; then
      print 'When the sign-in URL appears, paste it from the clipboard into your Incognito address bar.'
    fi
    if (
      if [[ $active == false ]]; then
        profile="$HOME/.claude-cswap-relogin/$slot"
        mkdir -p "$profile" || return 1
        export CLAUDE_CONFIG_DIR="$profile" CLAUDE_SECURESTORAGE_CONFIG_DIR="$profile"
      fi
      claude auth login --email "$email" || return 1
      auth=$(claude auth status --json) || return 1
      if ! jq -e --arg email "$email" --arg org "$org" '
        .loggedIn and .email == $email and ($org == "" or .orgId == $org)
      ' <<< "$auth" >/dev/null; then
        print -u2 -r -- "The browser login did not match cswap slot $slot."
        return 1
      fi
      cswap add
    ); then
      [[ $active == true ]] || imported=1
    else
      failed=1
    fi
  done

  # An isolated add also changes cswap's rotation pointer. Re-anchor it to the live account.
  if (( imported )) && [[ $(jq -r '.activeAccountNumber // empty' <<< "$roster") ]]; then
    cswap add >/dev/null || failed=1
  fi
  return $failed
)

# Worktree-first, ends in a PR.
# rig: once
clpr() {
  local repo; repo=$(basename "$(git rev-parse --show-toplevel 2>/dev/null || pwd)")
  claude --permission-mode auto "$* — Do not work on main/master or the root checkout. Create a git worktree on a new branch OUTSIDE this repo, as a sibling folder: 'git worktree add ../${repo}-<branch> -b <branch>' (never inside the repo directory). Do the work there, commit, then open a PR with 'gh pr create --fill'."
}

# merge <pr>: Claude gets PR <pr> merged, fixing CI, rebasing or resolving conflicts first if needed, then gr back to main.
merge() {
  [[ -n $1 ]] || { print "usage: merge <pr>"; return 1 }
  claude --permission-mode auto "Get PR #$1 merged. Check its state with 'gh pr view $1' and 'gh pr checks $1'. If CI fails or review comments block it, fix them on the PR branch (in a worktree, never on main) and push. If it is behind or conflicts with the base, rebase onto the base, resolve conflicts, and force-push with --force-with-lease. Once checks pass and it is mergeable, merge it with 'gh pr merge $1 --squash --delete-branch'. Stop and ask if a conflict or fix needs a judgement call." && gr
}

# Last command + its output, via iTerm2 Python API + Shell Integration.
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

# Fix whatever the last command's output shows: clo [extra instructions]
# rig: once
_clo() {
  local ctx; ctx=$(lastout) || return
  claude "Fix the issue or bug visible in this terminal output. Find the root cause in the code and fix it.

$ctx${*:+

$*}"
}
alias clo='noglob _clo'

# -----------------------------------------------------------------------------
# Pickers and clipboard
# -----------------------------------------------------------------------------
# Paths on stdin, newest-named first (dated notes lead).
_newest() { awk -F/ '{print $NF "\t" $0}' | sort -r | cut -f2-; }

# The one file picker: fzf over paths on stdin, in input order, with a preview:
# markdown rendered by glow, text by bat, a folder as a tree, anything else described by `file`.
# The pick goes to stdout and, as an absolute path, to stderr, so every caller shows what it is working on.
_fzfp() {
  local sel
  sel=$(fzf --preview '
    if [ -d {} ]; then eza --tree --level 2 --icons=always --color=always {}
    else case {} in
      *.md) glow -s dark -w $FZF_PREVIEW_COLUMNS {} ;;
      *) if file -b --mime {} | grep -q "text/\|json"; then bat --color=always --style=plain {}; else file -b {}; fi ;;
    esac; fi') || return
  print -Pru2 -- "%F{8}→%f ${${sel:A}//\%/%%}"
  print -r -- "$sel"
}
# Pick a file under the current directory; args go to fd, e.g. _fpick -e md notes/
_fpick() { fd --type f "$@" | _newest | _fzfp; }

# Copy a file's contents to the clipboard; with no file, pick one (args as _fpick).
# e.g. clip notes.md   clip   clip -e md
clip() {
  local sel=$1
  [[ $# == 1 && -f $1 ]] || sel=$(_fpick "$@") || return 1
  pbcopy < "$sel"
}

# rig: fzf menu of every command this repo ships; enter runs a pick and comes back, alt-enter puts it on the prompt.
rig() {
  (( $# )) && { command rig "$@"; return; }
  local out pick
  out=$(mktemp) || return
  RIG_OUT=$out command rig
  pick=$(<"$out"); rm -f "$out"
  [[ -n $pick ]] && print -z -- "$pick "
}

# Pick a file or folder (or a line of a command's output) and copy its absolute path.
# e.g. pick   pick git ls-files
pick() {
  local sel
  if (( $# )); then sel=$("$@" | _fzfp) || return 1
  else sel=$({ print -r -- .; fd --hidden --exclude .git | _newest } | _fzfp) || return 1  # . first: `, ⏎` copies the folder
  fi
  print -rn -- "${sel:A}" | pbcopy
}
alias ,='pick'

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
# Markdown, audio and Telegram
# -----------------------------------------------------------------------------
_audio=(-e m4a -e mp3 -e wav -e ogg -e opus -e flac)
_video=(-e mp4 -e mov -e mkv -e webm)

# Pick a markdown file and page it in glow.
mdf() { local sel; sel=$(_fpick -e md "$@") || return 1; glow -p "$sel"; }

# Pick a markdown file, render it with typst-studio, send the PDF to Telegram.
tgmd() {
  local sel pdf
  sel=$(_fpick -e md "$@") || return 1
  pdf="${TMPDIR:-/tmp}/${${sel:t}:r}.pdf"
  typst-studio "$sel" -o "$pdf" && tg "$pdf"
}

# As tgmd, but speaks the pick with cappy speech dialogue, sends the audio and keeps it beside the .md as <name>.dialogue.<ext>.
# Works on a $TMPDIR copy, since cappy writes the audio beside its input (and would overwrite a meeting's original .mp3).
csd() {
  local sel tmp audio f
  # Files that already have a .dialogue.mp3 beside them are listed in green.
  sel=$(fd --type f -e md "$@" | _newest | while IFS= read -r f; do
      [[ -e ${f:r}.dialogue.mp3 ]] && print -r -- $'\e[32m'"$f"$'\e[0m' || print -r -- "$f"
    done | FZF_DEFAULT_OPTS="$FZF_DEFAULT_OPTS --ansi" _fzfp) || return 1
  tmp="${TMPDIR:-/tmp}/${sel:t}"
  cp "$sel" "$tmp" && cappy speech dialogue "$tmp" | tail -1 | read -r audio && tg "$audio" &&
    cp "$audio" "${sel:r}.dialogue.${audio:e}"
}

# As csd, but with cappy speech narrate; keeps the audio as <name>.narrate.<ext>.
csn() {
  local sel tmp audio
  sel=$(_fpick -e md "$@") || return 1
  tmp="${TMPDIR:-/tmp}/${sel:t}"
  cp "$sel" "$tmp" && cappy speech narrate "$tmp" | tail -1 | read -r audio && tg "$audio" &&
    cp "$audio" "${sel:r}.narrate.${audio:e}"
}

# As csd, but with cappy speech say; keeps the audio as <name>.say.<ext>.
css() {
  local sel tmp audio
  sel=$(_fpick -e md "$@") || return 1
  tmp="${TMPDIR:-/tmp}/${sel:t}"
  cp "$sel" "$tmp" && cappy speech say "$tmp" | tail -1 | read -r audio && tg "$audio" &&
    cp "$audio" "${sel:r}.say.${audio:e}"
}


# Audio-only .m4a from a video file or URL (ffmpeg reads http(s) directly), sent via tg.
# With no argument, pick a video.
tga() {
  local name out
  (( $# )) || set -- "$(_fpick $_video)" && [[ -n $1 ]] || return 1
  name=${${1%%\?*}:t:r}
  out="${TMPDIR:-/tmp}/${name:-audio}.m4a"
  ffmpeg -hide_banner -loglevel error -y -i "$1" -vn -c:a aac -b:a 128k "$out" && tg "$out"
}

# Transcribe a recording to <name>.md beside it. With no argument, pick one.
crt() {
  local f=${1:-$(_fpick $_audio $_video)}
  [[ -n $f ]] && cappy recording transcribe "$f" > "${f%.*}.md"
}

# -----------------------------------------------------------------------------
# Last: fzf bindings, then atuin so it owns ctrl-r
# -----------------------------------------------------------------------------
source <(fzf --zsh)
eval "$(atuin init zsh)"

# Trial: inline history suggestions (right-arrow accepts) and command highlighting; highlighting must stay last.
source /opt/homebrew/share/zsh-autosuggestions/zsh-autosuggestions.zsh
source /opt/homebrew/share/zsh-syntax-highlighting/zsh-syntax-highlighting.zsh

#!/usr/bin/env bash
# Mirrors the Starship prompt, and mirrors *which* Starship prompt: mise puts
# a different config on each tree (~/.config/mise/config.toml and the per-scope
# mise.toml files), so this picks its palette and its badge the same way --
#   ~/code/soilytix     -> starship/soilytix.toml      [ S ]  on brand Lime
#   ~/code/morris-frank -> starship/morris-frank.toml  [ MF ] on Terracotta
#   anywhere else       -> starship/atlas.toml         no badge at all
# It used to hardcode the Soilytix badge and Lime everywhere, which said
# "Soilytix" in a personal repo -- a wrong indicator, worse than none.
#
# The palette hex values and glyphs below are a mirrored SNAPSHOT of those
# files, not a live read of them -- if a toml's palette or symbols change, ask
# for this script to be refreshed too. One deliberate divergence: a statusLine
# renders on the terminal's own background, which is light or dark by macOS
# appearance and unknowable from here, so where a toml uses an ink tuned for a
# light surface (lime_ink, terracotta) this takes the darkened both-appearance
# member of the same family instead -- the same values the iTerm2 status bar
# uses, see `iterm-profiles`. A badge is exempt: it is a filled brand chip
# carrying its own ink, legible either way.
#
# Layout (left -> right), following the toml's `format` string order:
#   badge -> directory -> git branch -> git status -> (gap) ->
#   env managers (pixi/direnv/nix) -> cloud context (docker/k8s/aws/gcloud/azure)
#   -> Claude meta (model / output style / context %) -> prompt-char glyph
#
# Adaptations from the toml (no Starship equivalent, or none that a
# statusLine can safely reproduce):
#   - $fill (dynamic right-justify to terminal width) -> a fixed gap. The
#     statusLine JSON never exposes the footer's actual render width, and
#     `tput cols` reflects the whole terminal, which can overshoot Claude
#     Code's own chrome -> a fixed gap is safer than risking mid-line wrap.
#   - repo_root_style (the distinct highlight on just the repo-root path
#     segment) is dropped -> the whole directory renders in the one plain
#     directory style, to keep the truncate-to-repo logic simple to get
#     right without being able to execute/preview this script beforehand.
#   - $cmd_duration has no analogue (the JSON carries no last-command
#     timing) -> that slot is repurposed for Claude-specific meta (model,
#     output style, context-window %), kept in the same muted/dim style.
#   - $character's error_symbol has no analogue (no exit-code signal in the
#     JSON) -> only vim mode is mapped (NORMAL -> vimcmd glyph, else the
#     default glyph). Decorative only: this statusLine isn't a live prompt.
#   - pixi/direnv/nix_shell/docker/kubernetes/aws/gcloud/azure are detected
#     via cheap env-var / local-config-file reads only -> never by invoking
#     docker, kubectl, aws, gcloud or az, to avoid spawning slow or hanging
#     CLIs on every render. Each shows its glyph + identifier, no version.
#   - Nerd Font glyphs need a Nerd-Font-patched terminal font and true-color
#     ANSI support to render correctly; this script was authored and edited
#     without the ability to execute it, so please flag anything that comes
#     out garbled (boxes, missing glyphs, colour mismatches) for a fix.

input=$(cat)

cwd=$(echo "$input" | jq -r '.workspace.current_dir // .cwd')
model=$(echo "$input" | jq -r '.model.display_name // empty')
output_style=$(echo "$input" | jq -r '.output_style.name // empty')
ctx_used=$(echo "$input" | jq -r '.context_window.used_percentage // empty')
vim_mode=$(echo "$input" | jq -r '.vim.mode // empty')

home="$HOME"

# --- Palette, by which starship config this tree gets (see header) ---
case "$cwd" in
    "$home"/code/soilytix*)     scope="soilytix" ;;
    "$home"/code/morris-frank*) scope="morris-frank" ;;
    *)                          scope="atlas" ;;
esac

case "$scope" in
    soilytix)
        badge_text=" S "
        c_badge_bg="#8EDE3D" ; c_badge_fg="#29332E"   # lime on obsidian
        c_accent="#5C9A26"                            # lime family
        c_ink_accent="#0F9A62"                        # mint family
        c_ink="#77817A" ; c_muted="#77817A" ; c_border="#77817A"
        c_risk="#E05138" ; c_h2="#0F9A62" ; c_h3="#0F9A62"
        ;;
    morris-frank)
        badge_text=" MF "
        c_badge_bg="#D78A7A" ; c_badge_fg="#2D2825"   # terracotta on charcoal
        c_accent="#C96A52"                            # terracotta family
        c_ink_accent="#5E8C7A"                        # glacier family
        c_ink="#8C7E72" ; c_muted="#8C7E72" ; c_border="#8C7E72"
        c_risk="#B0714A" ; c_h2="#5E8C7A" ; c_h3="#5E8C7A"
        ;;
    *)
        badge_text=""                                 # atlas carries no badge
        c_badge_bg="" ; c_badge_fg=""
        c_accent="#8A857C" ; c_ink_accent="#5E8C7A"
        c_ink="#8A857C" ; c_muted="#8A857C" ; c_border="#8A857C"
        c_risk="#B0714A" ; c_h2="#8A857C" ; c_h3="#8A857C"
        ;;
esac

# --- Glyphs, mirrored from the toml's per-module `symbol` values (the
# tomls are the source of truth and are intact -- these are the same
# codepoints). The BMP private-use marks are written as octal byte escapes
# rather than literals: a codepoint in U+E000-U+F8FF does not survive every
# tool that touches this file, and six of them had already been silently
# stripped to empty strings here -- which reads as a stray double space in
# the footer, not as a missing glyph. bash 3.2 has neither \u nor \U, so
# octal is the only escape; the plane-15 nf-md marks are 4-byte UTF-8 and
# have survived as literals. ---
glyph_readonly="󰌾"             # U+F033E nf-md-lock
glyph_branch=$'\357\220\230'    # U+F418 nf-oct-git-branch
glyph_pixi="󰏗"                 # U+F03D7 nf-md-package-variant-closed
glyph_direnv=$'\356\230\223'    # U+E613 nf-seti-config
glyph_nix=$'\357\214\223'       # U+F313 nf-linux-nixos
glyph_docker=$'\357\214\210'    # U+F308 nf-linux-docker
glyph_k8s="󱃾"                  # U+F10FE nf-md-kubernetes
glyph_aws=$'\357\203\257'       # U+F0EF nf-fa-cloud
glyph_gcloud="󱇶"               # U+F11F6 nf-md-google-cloud
glyph_azure=$'\356\235\224'     # U+E754 nf-dev-azure

# --- truecolor ANSI helpers ---
fg() { local h="${1#\#}"; printf '\033[38;2;%d;%d;%dm' "0x${h:0:2}" "0x${h:2:2}" "0x${h:4:2}"; }
bg() { local h="${1#\#}"; printf '\033[48;2;%d;%d;%dm' "0x${h:0:2}" "0x${h:2:2}" "0x${h:4:2}"; }
BOLD=$'\033[1m'
RESET=$'\033[0m'

# --- Scope badge: the brand chip, bg:brand fg:ink bold. Empty off-brand. ---
badge=""
[ -n "$badge_text" ] && badge="$(bg "$c_badge_bg")$(fg "$c_badge_fg")${BOLD}${badge_text}${RESET}"

# --- Directory: Starship default truncates to the last 3 path components,
# collapses $HOME to ~, and prefixes truncated paths with "…/"; inside a
# repo, truncate_to_repo shows the full path from the repo root instead. ---
repo_root=$(GIT_OPTIONAL_LOCKS=0 git -C "$cwd" rev-parse --show-toplevel 2>/dev/null)

if [ -n "$repo_root" ]; then
    repo_name=$(basename "$repo_root")
    rel="${cwd#"$repo_root"}"
    rel="${rel#/}"
    if [ -n "$rel" ]; then
        display_dir="${repo_name}/${rel}"
    else
        display_dir="${repo_name}"
    fi
elif [ "$cwd" = "$home" ]; then
    display_dir="~"
else
    case "$cwd" in
        "$home"/*)
            rel="${cwd#"$home"/}"
            # shellcheck disable=SC2088  # literal display text, not a path to expand
            prefix="~/"
            ;;
        *)
            rel="${cwd#/}"
            prefix="/"
            ;;
    esac

    IFS='/' read -ra segs <<< "$rel"
    n=${#segs[@]}
    if [ "$n" -gt 3 ]; then
        start=$((n - 3))
        trunc=("${segs[@]:$start:3}")
        joined=$(IFS=/; echo "${trunc[*]}")
        display_dir="…/${joined}"
    else
        display_dir="${prefix}${rel}"
    fi
fi

dir_body="$(fg "$c_accent")${BOLD} ${display_dir}"
if [ ! -w "$cwd" ]; then
    # read_only glyph, fg:risk, then back to the directory colour to close out.
    dir_body="${dir_body} $(fg "$c_risk")${glyph_readonly}$(fg "$c_accent")"
fi
dir_body="${dir_body} ${RESET}"

# --- Git branch + status (skip optional locks so we never block/write) ---
branch=$(GIT_OPTIONAL_LOCKS=0 git -C "$cwd" symbolic-ref --short HEAD 2>/dev/null)
git_branch_seg=""
git_status_seg=""

if [ -n "$branch" ]; then
    # git_branch: symbol " ", fg:ink, format "[ $symbol$branch ]"
    git_branch_seg="$(fg "$c_ink") ${glyph_branch} ${branch} ${RESET}"

    # git_status: fg:muted, format "[$all_status$ahead_behind ]"
    status_flags=""
    if GIT_OPTIONAL_LOCKS=0 git -C "$cwd" diff --staged --quiet 2>/dev/null; then :; else
        status_flags="${status_flags}+"
    fi
    if GIT_OPTIONAL_LOCKS=0 git -C "$cwd" diff --quiet 2>/dev/null; then :; else
        status_flags="${status_flags}!"
    fi
    if [ -n "$(GIT_OPTIONAL_LOCKS=0 git -C "$cwd" ls-files --others --exclude-standard 2>/dev/null)" ]; then
        status_flags="${status_flags}?"
    fi
    if [ -n "$(GIT_OPTIONAL_LOCKS=0 git -C "$cwd" diff --name-only --diff-filter=U 2>/dev/null)" ]; then
        status_flags="${status_flags}="
    fi

    counts=$(GIT_OPTIONAL_LOCKS=0 git -C "$cwd" rev-list --left-right --count '@{upstream}...HEAD' 2>/dev/null)
    if [ -n "$counts" ]; then
        behind=$(echo "$counts" | awk '{print $1}')
        ahead=$(echo "$counts" | awk '{print $2}')
        [ "$ahead" -gt 0 ] 2>/dev/null && status_flags="${status_flags}⇡${ahead}"
        [ "$behind" -gt 0 ] 2>/dev/null && status_flags="${status_flags}⇣${behind}"
    fi
    if [ -n "$status_flags" ]; then
        git_status_seg="$(fg "$c_muted")${status_flags} ${RESET}"
    fi
fi

# --- Env managers (pixi/direnv/nix_shell): cheap env-var checks only,
# never a project-directory scan. ---
env_seg=""
[ -n "$PIXI_IN_SHELL" ] && env_seg="${env_seg}$(fg "$c_accent")${glyph_pixi} ${RESET}"
[ -n "$DIRENV_DIR" ]    && env_seg="${env_seg}$(fg "$c_border")${glyph_direnv} ${RESET}"
[ -n "$IN_NIX_SHELL" ]  && env_seg="${env_seg}$(fg "$c_border")${glyph_nix} ${RESET}"

# --- Cloud context (docker/kubernetes/aws/gcloud/azure): local config
# reads only, never a CLI invocation. Glyph + identifier only, no version. ---
cloud_seg=""

docker_cfg="${DOCKER_CONFIG:-$home/.docker}/config.json"
if [ -f "$docker_cfg" ]; then
    dctx=$(jq -r '.currentContext // empty' "$docker_cfg" 2>/dev/null)
    if [ -n "$dctx" ] && [ "$dctx" != "default" ]; then
        cloud_seg="${cloud_seg}$(fg "$c_h3")${glyph_docker} ${dctx} ${RESET}"
    fi
fi

kube_cfg="${KUBECONFIG:-$home/.kube/config}"
if [ -f "$kube_cfg" ]; then
    kctx=$(sed -n 's/^current-context: *//p' "$kube_cfg" 2>/dev/null | head -1)
    [ -n "$kctx" ] && cloud_seg="${cloud_seg}$(fg "$c_h3")${glyph_k8s} ${kctx} ${RESET}"
fi

aws_ctx="${AWS_PROFILE:-$AWS_VAULT}"
[ -n "$aws_ctx" ] && cloud_seg="${cloud_seg}$(fg "$c_h2")${glyph_aws} ${aws_ctx} ${RESET}"

gcloud_cfg="${CLOUDSDK_CONFIG:-$home/.config/gcloud}/active_config"
if [ -f "$gcloud_cfg" ]; then
    gctx=$(cat "$gcloud_cfg" 2>/dev/null)
    if [ -n "$gctx" ] && [ "$gctx" != "default" ]; then
        cloud_seg="${cloud_seg}$(fg "$c_h2")${glyph_gcloud} ${gctx} ${RESET}"
    fi
fi

az_ctx="${AZURE_SUBSCRIPTION_ID:-$ARM_SUBSCRIPTION_ID}"
[ -n "$az_ctx" ] && cloud_seg="${cloud_seg}$(fg "$c_h2")${glyph_azure} ${az_ctx:0:8} ${RESET}"

# --- Claude meta: repurposed cmd_duration slot (fg:muted). ---
meta_bits=""
[ -n "$model" ] && meta_bits="$model"

if [ -n "$output_style" ] && [ "$output_style" != "default" ]; then
    [ -n "$meta_bits" ] && meta_bits="${meta_bits} · "
    meta_bits="${meta_bits}${output_style}"
fi
if [ -n "$ctx_used" ]; then
    # Truncate rather than round, via parameter expansion. printf '%.0f' is not
    # usable here: under a comma-decimal locale (this machine is nl_NL.UTF-8)
    # bash rejects "34.7" as an invalid number and errors on every render, and
    # an LC_ALL=C prefix does not fix it because bash 3.2 has already cached the
    # locale by the time the builtin runs. One percent of rounding is not worth
    # a subshell to awk.
    ctx_int="${ctx_used%%.*}"
    [ -n "$meta_bits" ] && meta_bits="${meta_bits} · "
    meta_bits="${meta_bits}ctx:${ctx_int}%"
fi
meta_seg=""
[ -n "$meta_bits" ] && meta_seg="$(fg "$c_muted")${meta_bits}${RESET}"

# --- Prompt-char glyph (character: success_symbol/vimcmd_symbol). Mapped
# only where a Claude Code equivalent exists (vim mode); no exit-code
# analogue exists, so error_symbol is never shown. Decorative only. ---
if [ "$vim_mode" = "NORMAL" ]; then
    char_seg="$(fg "$c_accent")${BOLD}❮${RESET}"
else
    char_seg="$(fg "$c_ink_accent")${BOLD}❯${RESET}"
fi

# --- iTerm2 live user vars -------------------------------------------------
# The identity of the session (scope, repo, mode) is pushed once by
# ~/.claude/hooks/iterm-agent-state.sh; the live numbers only exist in this
# payload, so they are pushed from here. Both feed the agent profiles' status
# bar via \(user.ccCtxOk) et al -- see `iterm-profiles`.
#
# Same pty problem as the hook: stdout here IS the status line, so the OSC
# sequences go to the agent's own pty, found by walking up to the first
# ancestor with a real tty. Ten duplicated lines beats a third script.
if [ "${LC_TERMINAL:-}" = "iTerm2" ]; then
    _pid=$$ _dev=""
    for _ in 1 2 3 4 5 6 7 8; do
        _t=$(ps -o tty= -p "$_pid" 2>/dev/null | tr -d '[:space:]')
        if [ -n "$_t" ] && [ "$_t" != "??" ] && [ -w "/dev/$_t" ]; then
            _dev="/dev/$_t"; break
        fi
        _pid=$(ps -o ppid= -p "$_pid" 2>/dev/null | tr -d '[:space:]')
        { [ -n "$_pid" ] && [ "$_pid" != 1 ] && [ "$_pid" != 0 ]; } || break
    done

    if [ -n "$_dev" ]; then
        session_id=$(echo "$input" | jq -r '.session_id // empty')
        session_name=$(echo "$input" | jq -r '.session_name // empty')
        cost=$(echo "$input" | jq -r '.cost.total_cost_usd // empty')
        lim5=$(echo "$input" | jq -r '.rate_limits.five_hour.used_percentage // empty')
        lim7=$(echo "$input" | jq -r '.rate_limits.seven_day.used_percentage // empty')

        # Truncate rather than round: printf '%.2f' is unusable here for the
        # same locale reason documented above for the context percentage.
        # Units live in the value, not in the status bar expression: the bar
        # drops empty components, and "ctx \(user.ccCtx?)%" is never empty.
        cost_int="${cost%%.*}"
        cost_frac="${cost#*.}"
        [ "$cost_frac" = "$cost" ] && cost_frac="00"
        v_cost=""
        [ -n "$cost" ] && v_cost="\$${cost_int}.${cost_frac:0:2}"

        # Cost rides the same Ok/Warn/High gradient as the gauges, for the same
        # reason: a component's colour is a fixed knob, so "how much" picks
        # WHICH of the three carries the value. Under $2 is the resting state
        # most sessions never leave, $2-4 is worth noticing, past $4 is worth a
        # decision -- a /clear, a smaller model, or just knowing.
        v_cost_ok=""; v_cost_warn=""; v_cost_high=""
        if [ -n "$v_cost" ]; then
            if   [ "${cost_int:-0}" -lt 2 ] 2>/dev/null; then v_cost_ok="$v_cost"
            elif [ "${cost_int:-0}" -lt 4 ] 2>/dev/null; then v_cost_warn="$v_cost"
            else                                              v_cost_high="$v_cost"
            fi
        fi

        # One rate-limit slot, showing whichever window is closer to its cap.
        lim5="${lim5%%.*}"; lim7="${lim7%%.*}"
        lim_pct=""; lim_label=""
        if [ -n "$lim5" ] || [ -n "$lim7" ]; then
            if [ "${lim7:-0}" -gt "${lim5:-0}" ] 2>/dev/null; then
                lim_pct="$lim7"; lim_label="7d"
            else
                lim_pct="$lim5"; lim_label="5h"
            fi
        fi

        # Context and usage read as fill bars, not as bare numbers: seven block
        # cells of U+2588/U+2591 in the status bar's monospace slot. The colour
        # is the second signal, and a status bar component's colour is a fixed
        # knob -- so "how full" picks WHICH of an Ok/Warn/High triple carries
        # the value, and the layout drops the two that stay empty. Same trick
        # as the location chip in ~/.claude/hooks/iterm-agent-state.sh.
        gauge() {  # gauge <label> <percent> -> "<label> ███░░░ 52%"
            local pct=$2 filled= i=0 bar=""
            [ "$pct" -gt 100 ] 2>/dev/null && pct=100
            filled=$(( (pct * 7 + 50) / 100 ))
            while [ "$i" -lt 7 ]; do
                if [ "$i" -lt "$filled" ]; then bar="${bar}█"; else bar="${bar}░"; fi
                i=$(( i + 1 ))
            done
            printf '%s %s %s%%' "$1" "$bar" "$pct"
        }

        ctx_pct="${ctx_used%%.*}"
        v_ctx_ok=""; v_ctx_warn=""; v_ctx_high=""
        if [ -n "$ctx_pct" ]; then
            if   [ "$ctx_pct" -lt 60 ]; then v_ctx_ok=$(gauge ctx "$ctx_pct")
            elif [ "$ctx_pct" -lt 85 ]; then v_ctx_warn=$(gauge ctx "$ctx_pct")
            else                             v_ctx_high=$(gauge ctx "$ctx_pct")
            fi
        fi

        v_lim_ok=""; v_lim_warn=""; v_lim_high=""
        if [ -n "$lim_pct" ]; then
            if   [ "$lim_pct" -lt 50 ]; then v_lim_ok=$(gauge "$lim_label" "$lim_pct")
            elif [ "$lim_pct" -lt 80 ]; then v_lim_warn=$(gauge "$lim_label" "$lim_pct")
            else                             v_lim_high=$(gauge "$lim_label" "$lim_pct")
            fi
        fi

        # Only write when something actually changed: this renders every few
        # hundred milliseconds and the pty write is otherwise pure noise.
        # The effort level ("high") is deliberately not published -- the model
        # name already says which engine this is, and the two together read as
        # one setting split across two slots.
        blob="${ctx_pct}|${v_cost}|${lim_label}${lim_pct}|${model}|${session_name}"
        stamp="${TMPDIR:-/tmp}/cc-iterm-vars-${session_id:-$$}"
        if [ "$(cat "$stamp" 2>/dev/null)" != "$blob" ]; then
            printf '%s' "$blob" > "$stamp"
            # A background session shown by `claude attach <id>` renders in a
            # terminal its process tree knows nothing about -- the walk above
            # lands on the daemon's pty host. The attach client owns the real
            # one; find it by session id, exactly as the hook does. Looked up
            # here rather than beside the walk because this script renders
            # every few hundred milliseconds and only a changed value is worth
            # a scan of the whole process table.
            _att=$(ps -eo tty=,args= | awk -v s="$session_id" \
                '$1 != "??" && $2 ~ /claude$/ && $3 == "attach" && $4 != "" && index(s, $4) == 1 { print $1; exit }')
            if [ -n "$_att" ] && [ -w "/dev/$_att" ]; then _dev="/dev/$_att"; fi
            # Buffered into ONE write. Claude Code is rendering to this same
            # pty, and a frame large enough to be split across several
            # write()s can have one of ours land between two bytes of a
            # box-drawing character; iTerm2 drops the partial UTF-8 sequence
            # and draws its tail as replacement glyphs inside a border.
            _osc=""
            for kv in "ccCtxOk=$v_ctx_ok" "ccCtxWarn=$v_ctx_warn" "ccCtxHigh=$v_ctx_high" \
                      "ccLimitOk=$v_lim_ok" "ccLimitWarn=$v_lim_warn" "ccLimitHigh=$v_lim_high" \
                      "ccCostOk=$v_cost_ok" "ccCostWarn=$v_cost_warn" "ccCostHigh=$v_cost_high" \
                      "ccModel=$model" "ccName=$session_name"; do
                printf -v _one '\033]1337;SetUserVar=%s=%s\007' \
                    "${kv%%=*}" \
                    "$(printf '%s' "${kv#*=}" | base64 | tr -d '\n')"
                _osc="${_osc}${_one}"
            done
            printf '%s' "$_osc" > "$_dev"
        fi
    fi
fi

# --- Assemble: left cluster (badge, dir, git) ... fixed gap ("$fill"
# approximation, see header note) ... right cluster (env, cloud, meta, char) ---
left="${badge}${dir_body}${git_branch_seg}${git_status_seg}"

right=""
[ -n "$env_seg" ] && right="${right}${env_seg}"
[ -n "$cloud_seg" ] && right="${right}${cloud_seg}"
if [ -n "$meta_seg" ]; then
    [ -n "$right" ] && right="${right} "
    right="${right}${meta_seg}"
fi
[ -n "$right" ] && right="${right}  "
right="${right}${char_seg}"

printf '%s   %s' "$left" "$right"

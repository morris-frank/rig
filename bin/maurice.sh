#!/usr/bin/env bash
# maurice — manage your local home directory and CLI tools
set -euo pipefail

resolve_script_dir() {
  local source="${BASH_SOURCE[0]:-$0}"
  while [[ -L "$source" ]]; do
    local dir
    dir="$(cd "$(dirname "$source")" && pwd)"
    source="$(readlink "$source")"
    [[ "$source" == /* ]] || source="$dir/$source"
  done
  cd "$(dirname "$source")" && pwd
}

SCRIPT_DIR="$(resolve_script_dir)"
REPO_ROOT="$(cd "$SCRIPT_DIR/../../.." && pwd)"
BACKUP_ROOT="$REPO_ROOT/backups"
HOME_ROOT="$REPO_ROOT/home"
PLUGIN_DIR="$REPO_ROOT/plugin"
PLUGIN_MANIFEST="$PLUGIN_DIR/.claude-plugin/plugin.json"
MARKETPLACE_MANIFEST="$REPO_ROOT/.claude-plugin/marketplace.json"
DIST_DIR="$REPO_ROOT/dist"
REPO_URL="${MAURICE_REPO_URL:-https://github.com/morris-frank/.config.git}"
INSTALL_DIR="${MAURICE_HOME:-$HOME/.config/maurice}"
LLM_DIR="${MAURICE_LLM_DIR:-${XDG_CONFIG_HOME:-$HOME/.config}/llm-prompts}"
LLM_MODEL_DEFAULT="${MAURICE_LLM_MODEL:-gemini}"
LLM_BACKEND_DEFAULT="${MAURICE_LLM_BACKEND:-claude}"
LLM_STYLE_DEFAULT="${MAURICE_LLM_STYLE:-/Users/mfr/code/soilytix/claude-plugin/general/skills/phrasing/SKILL.md}"
LLM_INSTRUCTION_DEFAULT="Apply the skill given in your system instructions to the provided file content. Return only the result, with no preamble or commentary."
# shellcheck source=.cli-common.sh
source "$SCRIPT_DIR/.cli-common.sh"

MAURICE_SET1_KEYS=(elite-2 blurvision-ascii block-shade ansi-shadow rectangles)
MAURICE_SET2_KEYS=(script mini small-shadow small-block small-braille rounded box)
if [[ -n "${CLI_COLOR_MAURICE_PALETTE:-}" ]]; then
  IFS=',' read -r -a MAURICE_PALETTE <<<"$CLI_COLOR_MAURICE_PALETTE"
else
  MAURICE_PALETTE=(214 180 151 115 109 252)
fi

maurice_art() {
  case "${1:-}" in
    ansi-shadow)
      cat <<'EOF'
███╗   ███╗ █████╗ ██╗   ██╗██████╗ ██╗ ██████╗███████╗
████╗ ████║██╔══██╗██║   ██║██╔══██╗██║██╔════╝██╔════╝
██╔████╔██║███████║██║   ██║██████╔╝██║██║     █████╗
██║╚██╔╝██║██╔══██║██║   ██║██╔══██╗██║██║     ██╔══╝
██║ ╚═╝ ██║██║  ██║╚██████╔╝██║  ██║██║╚██████╗███████╗
╚═╝     ╚═╝╚═╝  ╚═╝ ╚═════╝ ╚═╝  ╚═╝╚═╝ ╚═════╝╚══════╝
EOF
      ;;
    block-shade)
      cat <<'EOF'
                                                 ███
                                                ░░░
 █████████████    ██████   █████ ████ ████████  ████   ██████   ██████
░░███░░███░░███  ░░░░░███ ░░███ ░███ ░░███░░███░░███  ███░░███ ███░░███
 ░███ ░███ ░███   ███████  ░███ ░███  ░███ ░░░  ░███ ░███ ░░░ ░███████
 ░███ ░███ ░███  ███░░███  ░███ ░███  ░███      ░███ ░███  ███░███░░░
 █████░███ █████░░████████ ░░████████ █████     █████░░██████ ░░██████
░░░░░ ░░░ ░░░░░  ░░░░░░░░   ░░░░░░░░ ░░░░░     ░░░░░  ░░░░░░   ░░░░░░
EOF
      ;;
    script)
      cat <<'EOF'
                               o
  _  _  _    __,          ,_       __   _
 / |/ |/ |  /  |  |   |  /  |  |  /    |/
   |  |  |_/\_/|_/ \_/|_/   |_|_/\___/|__/
EOF
      ;;
    mini)
      cat <<'EOF'
,-,-. ,-. . . ,-. . ,-. ,-.
| | | ,-| | | |   | |   |-'
' ' ' `-^ `-' '   ' `-' `-'
EOF
      ;;
    small-shadow)
      cat <<'EOF'
                         _)
   ` \    _` |  |  |   _| |   _|   -_)
 _|_|_| \__,_| \_,_| _|  _| \__| \___|
EOF
      ;;
    small-block)
      cat <<'EOF'
             ▗
▛▚▀▖▝▀▖▌ ▌▙▀▖▄ ▞▀▖▞▀▖
▌▐ ▌▞▀▌▌ ▌▌  ▐ ▌ ▖▛▀
▘▝ ▘▝▀▘▝▀▘▘  ▀▘▝▀ ▝▀▘
EOF
      ;;
    small-braille)
      cat <<'EOF'
 ⣀⣀  ⢀⣀ ⡀⢀ ⡀⣀ ⠄ ⢀⣀ ⢀⡀
 ⠇⠇⠇ ⠣⠼ ⠣⠼ ⠏  ⠇ ⠣⠤ ⠣⠭
EOF
      ;;
    blurvision-ascii)
      cat <<'EOF'
░▒▓██████████████▓▒░ ░▒▓██████▓▒░░▒▓█▓▒░░▒▓█▓▒░▒▓███████▓▒░░▒▓█▓▒░░▒▓██████▓▒░░▒▓████████▓▒░
░▒▓█▓▒░░▒▓█▓▒░░▒▓█▓▒░▒▓█▓▒░░▒▓█▓▒░▒▓█▓▒░░▒▓█▓▒░▒▓█▓▒░░▒▓█▓▒░▒▓█▓▒░▒▓█▓▒░░▒▓█▓▒░▒▓█▓▒░
░▒▓█▓▒░░▒▓█▓▒░░▒▓█▓▒░▒▓█▓▒░░▒▓█▓▒░▒▓█▓▒░░▒▓█▓▒░▒▓█▓▒░░▒▓█▓▒░▒▓█▓▒░▒▓█▓▒░      ░▒▓█▓▒░
░▒▓█▓▒░░▒▓█▓▒░░▒▓█▓▒░▒▓████████▓▒░▒▓█▓▒░░▒▓█▓▒░▒▓███████▓▒░░▒▓█▓▒░▒▓█▓▒░      ░▒▓██████▓▒░
░▒▓█▓▒░░▒▓█▓▒░░▒▓█▓▒░▒▓█▓▒░░▒▓█▓▒░▒▓█▓▒░░▒▓█▓▒░▒▓█▓▒░░▒▓█▓▒░▒▓█▓▒░▒▓█▓▒░      ░▒▓█▓▒░
░▒▓█▓▒░░▒▓█▓▒░░▒▓█▓▒░▒▓█▓▒░░▒▓█▓▒░▒▓█▓▒░░▒▓█▓▒░▒▓█▓▒░░▒▓█▓▒░▒▓█▓▒░▒▓█▓▒░░▒▓█▓▒░▒▓█▓▒░
░▒▓█▓▒░░▒▓█▓▒░░▒▓█▓▒░▒▓█▓▒░░▒▓█▓▒░░▒▓██████▓▒░░▒▓█▓▒░░▒▓█▓▒░▒▓█▓▒░░▒▓██████▓▒░░▒▓████████▓▒░
EOF
      ;;
    box)
      cat <<'EOF'
                   _
 _____ ___ _ _ ___|_|___ ___
|     | .'| | |  _| |  _| -_|
|_|_|_|__,|___|_| |_|___|___|
EOF
      ;;
    rounded)
      cat <<'EOF'
┌┬┐┌─┐╷ ╷┌─┐╷┌─╴┌─╴
│││├─┤│ │├┬┘││  ├╴
╵ ╵╵ ╵└─┘╵└╴╵└─╴└─╴
EOF
      ;;
    elite-2)
      cat <<'EOF'
 ▄                    ▄    ▀▀
 ███▄███▄ ▄▀▀█▄ ██ ██ ████▄██ ▄███▀ ▄█▀█▄
 ██ ██ ██ ▄█▀██ ██ ██ ██   ██ ██    ██▄█▀
▄██ ██ ▀█▄▀█▄██▄▀██▀█▄█▀  ▄██▄▀███▄▄▀█▄▄▄
EOF
      ;;
    rectangles)
      cat <<'EOF'
• ▌ ▄ ·.  ▄▄▄· ▄• ▄▌▄▄▄  ▪   ▄▄· ▄▄▄ .
·██ ▐███▪▐█ ▀█ █▪██▌▀▄ █·██ ▐█ ▌▪▀▄.▀·
▐█ ▌▐▌▐█·▄█▀▀█ █▌▐█▌▐▀▀▄ ▐█·██ ▄▄▐▀▀▪▄
██ ██▌▐█▌▐█ ▪▐▌▐█▄█▌▐█•█▌▐█▌▐███▌▐█▄▄▌
▀▀  █▪▀▀▀ ▀  ▀  ▀▀▀ .▀  ▀▀▀▀·▀▀▀  ▀▀▀
EOF
      ;;
    *)
      return 1
      ;;
  esac
}

maurice_random_set2_key() {
  printf '%s\n' "${MAURICE_SET2_KEYS[RANDOM % ${#MAURICE_SET2_KEYS[@]}]}"
}

maurice_tty_cols() {
  if [[ -n "${COLUMNS:-}" && "${COLUMNS:-0}" -gt 0 ]]; then
    printf '%s\n' "$COLUMNS"
  else
    tput cols 2>/dev/null || printf '80\n'
  fi
}

maurice_tty_lines() {
  if [[ -n "${LINES:-}" && "${LINES:-0}" -gt 0 ]]; then
    printf '%s\n' "$LINES"
  else
    tput lines 2>/dev/null || printf '24\n'
  fi
}

maurice_art_height() {
  awk 'END { print NR }' <<<"${1:-}"
}

maurice_art_width() {
  awk '{ if (length > max) max = length } END { print max + 0 }' <<<"${1:-}"
}

maurice_render_art() {
  local art=${1:-} color=${2:-252} layout=${3:-cli}
  local lines height top_pad left_pad line

  lines=$(maurice_tty_lines)
  height=$(maurice_art_height "$art")
  top_pad=0
  left_pad=0

  if [[ "$layout" == full ]]; then
    ((lines > height)) && top_pad=$(((lines - height) / 2))
    printf '\033[2J\033[H'
  fi

  while ((top_pad > 0)); do
    printf '\n'
    ((top_pad -= 1))
  done

  while IFS= read -r line; do
    printf '%*s\033[38;5;%sm%s\033[0m\n' "$left_pad" '' "$color" "$line"
  done <<<"$art"
}

maurice_play_intro_once() {
  local layout=${1:-full}
  local pause=${2:-0.09}
  local key art color

  printf '\033[?25l'
  for key in "${MAURICE_SET1_KEYS[@]}"; do
    art=$(maurice_art "$key")
    for color in "${MAURICE_PALETTE[@]}"; do
      maurice_render_art "$art" "$color" "$layout"
      sleep "$pause"
    done
  done
  printf '\033[0m\033[?25h'
}

maurice_print_command_banner() {
  local key art height color

  key=$(maurice_random_set2_key)
  art=$(maurice_art "$key")
  height=$(maurice_art_height "$art")

  for color in 214 252 180; do
    maurice_render_art "$art" "$color" cli
    printf '\033[%dA\r' "$height"
    sleep 0.08
  done

  maurice_render_art "$art" 252 cli
}

usage() {
  cat <<'EOF'
Usage:
  maurice
  maurice doctor [all|zsh|brew|links|ui]
  maurice init
  maurice add <file>
  maurice list
  maurice apply
  maurice cowork
  maurice claude
  maurice status | s
  maurice commit | c [-i|--interactive] [-p|--no-push] [-t|--no-test] [-f|--force]
  maurice llm <skill> <file> | <file> | list
EOF
}

should_show_maurice_intro() {
  local fd=${1:-1}
  [[ "${MAURICE_NO_ANIMATION:-0}" != "1" ]] || return 1
  [[ -t "$fd" ]] || return 1
}

clear_maurice_terminal() {
  local fd=${1:-1}
  [[ -t "$fd" ]] || return 0
  printf '\033[2J\033[H' >&"$fd"
}

show_maurice_help_screen() {
  usage
}

show_maurice_home_screen() {
  if should_show_maurice_intro; then
    maurice_play_intro_once full
    printf '\033[2J\033[H'
  fi
  show_maurice_command_banner
  show_maurice_help_screen
}

show_maurice_command_banner() {
  local fd=${1:-1}
  should_show_maurice_intro "$fd" || return 0
  if ((fd == 1)); then
    maurice_print_command_banner
  else
    maurice_print_command_banner >&"$fd"
  fi
}

canonicalize_path() {
  local input_path="$1"
  local dir base

  dir="$(cd "$(dirname "$input_path")" && pwd -P)"
  base="$(basename "$input_path")"
  printf '%s/%s\n' "$dir" "$base"
}

is_ignored_source() {
  local source_path="$1"
  local canonical_path canonical_rel

  canonical_path="$(canonicalize_path "$source_path")"
  case "$canonical_path" in
    "$HOME_ROOT/.local/bin/"*)
      [[ -x "$source_path" ]] || return 0
      ;;
  esac

  case "$canonical_path" in
    "$REPO_ROOT"/*)
      canonical_rel="${canonical_path#$REPO_ROOT/}"
      if git -C "$REPO_ROOT" check-ignore -q "$canonical_rel" 2>/dev/null; then
        return 0
      fi
      ;;
  esac

  return 1
}

iter_sources() {
  local scope="${1:-all}"
  local root

  case "$scope" in
    all) root="$HOME_ROOT" ;;
    *)
      echo "Unknown source scope: $scope" >&2
      exit 1
      ;;
  esac

  # Directories containing a .link-as-dir marker are linked whole instead of
  # having their individual files traversed and linked separately.
  local dir_links=()
  while IFS= read -r marker; do
    dir_links+=("$(dirname "$marker")")
  done < <(find "$root" ! -path '*/.git/*' ! -path '*/__pycache__/*' -name '.link-as-dir')

  local prune_args=()
  local dir_link
  for dir_link in "${dir_links[@]}"; do
    prune_args+=(-path "$dir_link" -prune -o)
  done

  (
    for dir_link in "${dir_links[@]}"; do
      is_ignored_source "$dir_link" || printf '%s\n' "$dir_link"
    done

    while IFS= read -r source_path; do
      is_ignored_source "$source_path" || printf '%s\n' "$source_path"
    done < <(
      find "$root" \
        \( -path '*/__pycache__' -o -path '*/.git' -o -path '*/.git/*' -o -name '*.pyc' \) -prune -o \
        "${prune_args[@]}" \
        \( -type f -o -type l \) ! -name '.DS_Store' ! -name '.gitignore' ! -name '.link-as-dir' -print
    )
  ) | sort -u
}

timestamp() {
  date +"%Y%m%d-%H%M%S"
}

hash_file() {
  shasum -a 256 "$1" | awk '{print $1}'
}

resolve_existing_path() {
  local input_path="$1"
  local dir base

  if [[ "$input_path" == /* ]]; then
    dir="$(cd "$(dirname "$input_path")" && pwd -P)"
  else
    dir="$(cd "$(dirname "$input_path")" && pwd -P)"
  fi
  base="$(basename "$input_path")"
  printf '%s/%s\n' "$dir" "$base"
}

confirm_explicit() {
  local prompt="$1"
  [[ -t 0 && -r /dev/tty ]] || {
    warn "Interactive confirmation required: $prompt"
    return 1
  }
  confirm "$prompt"
}

check_zsh_doctor() {
  local pnpm_home="${PNPM_HOME:-$HOME/Library/pnpm}"
  local mamba_root_prefix="${MAMBA_ROOT_PREFIX:-$HOME/mamba}"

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

  local bin
  for bin in "${bins[@]}"; do
    command -v "$bin" >/dev/null 2>&1 || _doctor_issue "missing CLI tool: $bin"
  done

  local paths=(
    "$HOME/.local/bin"
    "/opt/homebrew/bin"
    "/opt/homebrew/opt/postgresql@15/bin"
    "$pnpm_home"
    "$mamba_root_prefix"
    "$HOME/.config/shell/env.zsh"
    "$HOME/.config/shell/secrets.zsh"
  )

  local path
  for path in "${paths[@]}"; do
    [[ -e "$path" ]] || _doctor_issue "missing path: $path"
  done

  command -v zoxide >/dev/null 2>&1 || _doctor_issue "zoxide unavailable"

  command -v micromamba >/dev/null 2>&1 || _doctor_issue "micromamba unavailable"
}

check_brew_health() {
  local out
  if ! out="$(brew bundle check --global 2>&1)"; then
    _doctor_issue "brew bundle check --global failed:"$'\n'"$out"
  fi
}

iter_cli_sources() {
  find "$HOME_ROOT/.local/bin" -maxdepth 1 -type f -perm -111 -print | sort
}

cli_runtime_kind() {
  local source_path=$1
  case "$source_path" in
    *.sh) printf '%s\n' shell ;;
    *.py) printf '%s\n' python ;;
    *) printf '%s\n' other ;;
  esac
}

cli_ui_contract() {
  local source_path=$1 kind
  kind=$(cli_runtime_kind "$source_path")
  case "$kind" in
    shell)
      grep -Fq '.cli-common.sh' "$source_path" && printf '%s\n' shared-shell || printf '%s\n' custom-shell
      ;;
    python)
      grep -Eq '^(import ui|from ui import)' "$source_path" && printf '%s\n' shared-python || printf '%s\n' custom-python
      ;;
    *)
      printf '%s\n' unmanaged
      ;;
  esac
}

check_cli_ui() {
  local source_path command_name kind ui_contract

  if [[ -n "${GUM_BIN:-}" && -x "${GUM_BIN:-}" ]]; then
    :
  else
    _doctor_issue "gum not found on PATH"
  fi

  while IFS= read -r source_path; do
    kind=$(cli_runtime_kind "$source_path")
    ui_contract=$(cli_ui_contract "$source_path")
    command_name=$(basename "$source_path")
    [[ "$command_name" == *.* ]] && command_name="${command_name%.*}"
    case "$ui_contract" in
      shared-shell | shared-python) ;;
      *) _doctor_issue "$command_name ($kind) not on shared CLI theme path: $ui_contract" ;;
    esac
  done < <(iter_cli_sources)
}

_doctor_issue() {
  _doctor_issues+=("$*")
}

check_doctor_links() {
  local source_path status target_rel source_rel
  while IFS= read -r source_path; do
    status="$(link_status_for "$source_path")"
    [[ "$status" == "linked" ]] && continue
    target_rel="$(target_rel_path_for "$source_path")"
    source_rel="$(source_rel_path_for "$source_path")"
    _doctor_issue "[$status] $target_rel -> $source_rel"
  done < <(iter_sources all)
}

run_doctor() {
  local scope="${1:-all}"
  local -a _doctor_issues=()

  case "$scope" in
    all)
      check_zsh_doctor
      check_brew_health
      check_cli_ui
      check_doctor_links
      ;;
    zsh) check_zsh_doctor ;;
    brew) check_brew_health ;;
    links) check_doctor_links ;;
    ui) check_cli_ui ;;
    *)
      echo "Unknown doctor scope: $scope" >&2
      return 1
      ;;
  esac

  if ((${#_doctor_issues[@]} == 0)); then
    ok "All clear."
    return 0
  fi

  local issue
  for issue in "${_doctor_issues[@]}"; do
    warn "$issue"
  done
  return 1
}

add_tracked_file() {
  local input_path="${1:-}"
  local source_path rel_path tracked_path source_hash tracked_hash repo_hash

  [[ -n "$input_path" ]] || {
    echo "Usage: maurice add <file>" >&2
    return 1
  }

  [[ -e "$input_path" || -L "$input_path" ]] || {
    echo "Missing file: $input_path" >&2
    return 1
  }

  source_path="$(resolve_existing_path "$input_path")"

  case "$source_path" in
    "$HOME"/*) ;;
    *)
      echo "Refusing to track path outside \$HOME: $source_path" >&2
      return 1
      ;;
  esac

  rel_path="${source_path#$HOME/}"
  tracked_path="$HOME_ROOT/$rel_path"

  if [[ "$source_path" == "$tracked_path" ]]; then
    echo "Path is already inside the tracked home tree: $source_path" >&2
    return 1
  fi

  mkdir -p "$(dirname "$tracked_path")"
  cp -f "$source_path" "$tracked_path"

  source_hash="$(hash_file "$source_path")"
  tracked_hash="$(hash_file "$tracked_path")"

  if [[ "$source_hash" != "$tracked_hash" ]]; then
    echo "Hash mismatch after copy; refusing to replace source." >&2
    echo "source  $source_hash" >&2
    echo "tracked $tracked_hash" >&2
    return 1
  fi

  echo "Track file:" >&2
  echo "  source  $source_path" >&2
  echo "  tracked $tracked_path" >&2
  echo "Hashes match:" >&2
  echo "  $source_hash" >&2

  if ! confirm_explicit "Replace $source_path with symlink to tracked copy?"; then
    echo "Cancelled." >&2
    return 1
  fi

  if [[ -L "$source_path" || -e "$source_path" ]]; then
    rm -f "$source_path"
  fi
  ln -s "$tracked_path" "$source_path"

  if [[ ! -L "$source_path" ]]; then
    echo "Failed to create symlink at $source_path" >&2
    return 1
  fi

  repo_hash="$(hash_file "$tracked_path")"
  if [[ "$repo_hash" != "$source_hash" ]]; then
    echo "Tracked file changed unexpectedly after linking." >&2
    return 1
  fi

  printf 'TRACKED %s -> %s\n' "$source_path" "$tracked_path"

  if command -v git-go >/dev/null 2>&1; then
    if confirm_explicit "Run git-go in $REPO_ROOT now?"; then
      (
        cd "$REPO_ROOT"
        exec git-go
      )
    fi
  fi
}

target_path_for() {
  local source_path="$1"
  local rel_path="${source_path#$HOME_ROOT/}"
  local target_rel_path="$rel_path"

  if [[ "$rel_path" == .local/bin/* ]]; then
    local target_dir="${rel_path%/*}"
    local target_name="${rel_path##*/}"
    if [[ "$target_name" == *.* ]]; then
      target_name="${target_name%.*}"
    fi
    target_rel_path="$target_dir/$target_name"
  fi
  printf '%s\n' "$HOME/$target_rel_path"
}

source_rel_path_for() {
  local source_path="$1"
  printf '%s\n' "${source_path#$HOME_ROOT/}"
}

target_rel_path_for() {
  local source_path="$1"
  local target_path
  target_path="$(target_path_for "$source_path")"
  printf '%s\n' "${target_path#$HOME/}"
}

validate_source_link() {
  local source_path="$1"
  local link_target link_dir target_dir target_base resolved_dir resolved_target

  [[ -L "$source_path" ]] || return 0

  link_target="$(readlink "$source_path")"
  if [[ "$link_target" == /* ]]; then
    echo "absolute symlink target: $link_target" >&2
    return 1
  fi

  link_dir="$(cd "$(dirname "$source_path")" && pwd -P)"
  target_dir="$(dirname "$link_target")"
  target_base="$(basename "$link_target")"

  if ! resolved_dir="$(cd "$link_dir" && cd "$target_dir" 2>/dev/null && pwd -P)"; then
    echo "broken relative symlink target: $link_target" >&2
    return 1
  fi
  resolved_target="$resolved_dir/$target_base"

  if [[ ! -e "$resolved_target" && ! -L "$resolved_target" ]]; then
    echo "broken relative symlink target: $link_target -> $resolved_target" >&2
    return 1
  fi

  case "$resolved_target" in
    "$REPO_ROOT"/*) ;;
    *)
      echo "symlink target escapes repo: $link_target -> $resolved_target" >&2
      return 1
      ;;
  esac
}

validate_managed_sources() {
  local scope="${1:-all}"
  local source_path rel_path status=0

  while IFS= read -r source_path; do
    if [[ -L "$source_path" ]]; then
      rel_path="$(source_rel_path_for "$source_path")"
      if ! validate_source_link "$source_path"; then
        echo "Invalid managed symlink source: $rel_path" >&2
        status=1
      fi
    fi
  done < <(iter_sources "$scope")

  return "$status"
}

confirm_link() {
  local target_path="$1"
  local source_path="$2"
  confirm "Link $target_path -> $source_path?"
}

link_status_for() {
  local source_path="$1"
  local target_path current_target

  target_path="$(target_path_for "$source_path")"

  if [[ -L "$source_path" ]] && ! validate_source_link "$source_path" >/dev/null 2>&1; then
    printf '%s\n' "bad-source-link"
  elif [[ ! -e "$source_path" ]]; then
    printf '%s\n' "missing-source"
  elif [[ -L "$target_path" ]]; then
    current_target="$(readlink "$target_path")"
    if [[ "$current_target" == "$source_path" ]]; then
      printf '%s\n' "linked"
    elif [[ -e "$target_path" ]]; then
      printf '%s\n' "wrong-link"
    else
      printf '%s\n' "broken-link"
    fi
  elif [[ -e "$target_path" ]]; then
    printf '%s\n' "plain-file"
  else
    printf '%s\n' "missing-target"
  fi
}

render_link_status() {
  local status="$1"
  case "$status" in
    linked) printf '%s' "" ;;
    missing-target) printf '%s' "$(style_text warning '[missing] ')" ;;
    missing-source | bad-source-link | wrong-link | broken-link | plain-file) printf '%s' "$(style_text danger "[$status] ")" ;;
    *) printf '%s' "$(style_text danger "[$status] ")" ;;
  esac
}

render_links() {
  local scope="${1:-all}"
  local source_path target_rel source_rel status
  local prev_parts=()
  local parts=()
  local common last_index i indent

  while IFS=$'\t' read -r target_rel source_rel status; do
    IFS='/' read -r -a parts <<<"$target_rel"
    last_index=$((${#parts[@]} - 1))
    common=0

    while ((common < last_index && common < ${#prev_parts[@]})); do
      [[ "${parts[$common]}" == "${prev_parts[$common]}" ]] || break
      common=$((common + 1))
    done

    for ((i = common; i < last_index; i++)); do
      indent=$((i * 2))
      printf '%*s%s/\n' "$indent" '' "${parts[$i]}"
    done

    indent=$((last_index * 2))
    printf '%*s%s%s%s%s\n' "$indent" '' "$(render_link_status "$status")" "${parts[$last_index]}" "$(style_text faint ' -> ')" "$(style_text faint "$source_rel")"
    prev_parts=("${parts[@]:0:$last_index}")
  done < <(
    while IFS= read -r source_path; do
      printf '%s\t%s\t%s\n' "$(target_rel_path_for "$source_path")" "$(source_rel_path_for "$source_path")" "$(link_status_for "$source_path")"
    done < <(iter_sources "$scope") | sort
  )
}

backup_target() {
  local target_path="$1"
  local backup_path="$BACKUP_ROOT/$(timestamp)$target_path"

  mkdir -p "$(dirname "$backup_path")"
  mv "$target_path" "$backup_path"
  printf 'Backed up %s to %s\n' "$target_path" "$backup_path"
}

apply_links() {
  local scope="${1:-all}"
  local source_path target_path current_target

  validate_managed_sources "$scope" || {
    echo "Refusing to apply managed links until invalid source symlinks are fixed." >&2
    exit 1
  }

  while IFS= read -r source_path; do
    target_path="$(target_path_for "$source_path")"

    if [[ ! -e "$source_path" && ! -L "$source_path" ]]; then
      echo "Missing source: $source_path" >&2
      exit 1
    fi

    mkdir -p "$(dirname "$target_path")"

    if [[ -L "$target_path" ]]; then
      current_target="$(readlink "$target_path")"
      if [[ "$current_target" == "$source_path" ]]; then
        printf 'OK      %s\n' "$target_path"
        continue
      fi
    fi

    if ! confirm_link "$target_path" "$source_path"; then
      printf 'SKIPPED %s\n' "$target_path"
      continue
    fi

    if [[ -L "$target_path" ]]; then
      rm "$target_path"
    elif [[ -d "$target_path" ]]; then
      backup_target "$target_path"
    elif [[ -e "$target_path" ]]; then
      if cmp -s "$source_path" "$target_path"; then
        rm "$target_path"
      else
        backup_target "$target_path"
      fi
    fi

    ln -s "$source_path" "$target_path"
    printf 'LINKED  %s -> %s\n' "$target_path" "$source_path"
  done < <(iter_sources "$scope")
}

install_completions() {
  # The _maurice completion is symlinked into ~/.local/share/zsh/completions by
  # `apply`, and that dir is on $fpath via the tracked ~/.zshrc. Drop any cached
  # compdump so the new completion is picked up on the next shell start.
  local completion="$HOME/.local/share/zsh/completions/_maurice"

  if [[ ! -e "$completion" ]]; then
    warn "zsh completion not linked yet ($completion); run 'maurice apply'"
    return 0
  fi

  find "$HOME" -maxdepth 1 -name '.zcompdump*' -delete 2>/dev/null || true
  ok "zsh completion installed; it loads in new shells (or run 'compinit' now)"
}

init_maurice() {
  (($# == 0)) || {
    case "${1:-}" in
      -h | --help)
        printf 'Usage: maurice init\n'
        return 0
        ;;
      *)
        echo "Unknown init argument: $1" >&2
        return 1
        ;;
    esac
  }

  mkdir -p "$(dirname "$INSTALL_DIR")"

  if [[ -d "$INSTALL_DIR/.git" ]]; then
    echo "Updating existing checkout at $INSTALL_DIR"
    git -C "$INSTALL_DIR" pull --ff-only
  elif [[ -e "$INSTALL_DIR" ]]; then
    echo "$INSTALL_DIR exists but is not a git checkout" >&2
    return 1
  else
    echo "Cloning $REPO_URL into $INSTALL_DIR"
    git clone "$REPO_URL" "$INSTALL_DIR"
  fi

  echo "Linking managed files into $HOME"
  "$INSTALL_DIR/home/.local/bin/maurice.sh" apply

  install_completions

  echo
  echo "Installed into $INSTALL_DIR"
  echo "Inspect link state with:"
  echo "  $INSTALL_DIR/home/.local/bin/maurice.sh doctor links"
  echo "Repair links with:"
  echo "  $INSTALL_DIR/home/.local/bin/maurice.sh apply"
}

json_name() {
  # First top-level "name": "..." value in a JSON file.
  grep -oE '"name"[[:space:]]*:[[:space:]]*"[^"]*"' "$1" | head -1 | sed -E 's/.*"([^"]*)"$/\1/'
}

build_cowork_plugin() {
  # Stage plugin/ into a self-contained bundle (symlinks dereferenced, local-only
  # content dropped) and zip it to dist/<name>.plugin. Prints the bundle path.
  command -v rsync >/dev/null 2>&1 || {
    echo "rsync is required to build the plugin" >&2
    return 1
  }
  command -v zip >/dev/null 2>&1 || {
    echo "zip is required to build the plugin" >&2
    return 1
  }
  [[ -f "$PLUGIN_MANIFEST" ]] || {
    echo "Missing plugin manifest: $PLUGIN_MANIFEST" >&2
    return 1
  }

  local name stage out tmp_zip
  name="$(json_name "$PLUGIN_MANIFEST")"
  [[ -n "$name" ]] || {
    echo "Could not read plugin name from $PLUGIN_MANIFEST" >&2
    return 1
  }

  stage="$(mktemp -d)"
  trap 'rm -rf "$stage"' RETURN

  # -L dereferences the skills/agents symlinks into real files for a portable bundle.
  rsync -aL \
    --exclude='.system' \
    --exclude='.DS_Store' \
    --exclude='.gitignore' \
    "$PLUGIN_DIR"/ "$stage"/

  mkdir -p "$DIST_DIR"
  out="$DIST_DIR/$name.plugin"
  rm -f "$out"

  tmp_zip="$(mktemp -u).zip"
  (cd "$stage" && zip -rq "$tmp_zip" . -x '*.DS_Store')
  mv "$tmp_zip" "$out"

  printf '%s\n' "$out"
}

cmd_cowork() {
  if command -v claude >/dev/null 2>&1; then
    claude plugin validate "$PLUGIN_DIR" >/dev/null 2>&1 || warn "Plugin manifest validation reported issues"
  fi

  local out
  out="$(build_cowork_plugin)" || return 1
  ok "Built $out"
  echo "Open this file in Claude CoWork and accept the plugin."

  if [[ -t 1 ]] && command -v open >/dev/null 2>&1; then
    open -R "$out" >/dev/null 2>&1 || true
  fi
}

cmd_claude() {
  local plugin_name market_name
  plugin_name="$(json_name "$PLUGIN_MANIFEST")"
  market_name="$(json_name "$MARKETPLACE_MANIFEST")"
  [[ -n "$plugin_name" && -n "$market_name" ]] || {
    echo "Could not read plugin/marketplace names" >&2
    return 1
  }

  if ! command -v claude >/dev/null 2>&1; then
    warn "claude CLI not found. Install manually with:"
    echo "  claude plugin marketplace add $REPO_ROOT"
    echo "  claude plugin install $plugin_name@$market_name"
    return 1
  fi

  # Add the marketplace, or refresh it if it is already registered.
  claude plugin marketplace add "$REPO_ROOT" 2>/dev/null ||
    claude plugin marketplace update "$market_name" ||
    true

  claude plugin install "$plugin_name@$market_name"
  ok "Installed $plugin_name@$market_name (restart Claude Code to load it)"
}

llm_styles_dir() { printf '%s\n' "$LLM_DIR/styles"; }

# Roots searched for skills, in priority order (first match wins on name
# collisions). Each holds <name>/SKILL.md subdirectories. Override with
# MAURICE_SKILL_DIRS (colon-separated).
llm_skill_dirs() {
  if [[ -n "${MAURICE_SKILL_DIRS:-}" ]]; then
    printf '%s\n' "${MAURICE_SKILL_DIRS//:/$'\n'}"
    return 0
  fi
  printf '%s\n' \
    "${XDG_CONFIG_HOME:-$HOME/.config}/skills" \
    "$HOME/code/soilytix/claude-plugin/general/skills" \
    "$HOME/code/soilytix/claude-plugin/engineering/skills"
}

llm_skill_names() {
  # Emit each skill's name (the directory holding its SKILL.md) across all
  # roots, sorted and de-duplicated.
  local dir sub name
  {
    while IFS= read -r dir; do
      [[ -d "$dir" ]] || continue
      for sub in "$dir"/*/; do
        [[ -f "${sub}SKILL.md" ]] || continue
        name="$(basename "$sub")"
        printf '%s\n' "$name"
      done
    done < <(llm_skill_dirs)
  } | sort -u
}

llm_skill_path() {
  # Resolve a skill name to its SKILL.md, first matching root wins.
  local name="$1" dir
  while IFS= read -r dir; do
    if [[ -f "$dir/$name/SKILL.md" ]]; then
      printf '%s\n' "$dir/$name/SKILL.md"
      return 0
    fi
  done < <(llm_skill_dirs)
  return 1
}

llm_resolve_style() {
  # Resolve a style directive to a path: absolute/~ used as-is, otherwise
  # looked up (with or without .md) under the styles dir.
  local style="$1" dir cand
  [[ -n "$style" ]] || return 0
  case "$style" in
    /*) printf '%s\n' "$style"; return 0 ;;
    "~"/*) printf '%s\n' "$HOME/${style#\~/}"; return 0 ;;
  esac
  dir="$(llm_styles_dir)"
  for cand in "$dir/$style" "$dir/$style.md"; do
    [[ -f "$cand" ]] && { printf '%s\n' "$cand"; return 0; }
  done
  printf '%s\n' "$dir/$style"
}

# Parse a skill's SKILL.md into LLM_TPL_MODEL / LLM_TPL_STYLE / LLM_TPL_SUFFIX /
# LLM_TPL_BACKEND / LLM_TPL_PROMPT. The leading `---` frontmatter block may set
# key: value directives (model, style, suffix, backend); any other keys (name,
# description, group) are ignored. Everything after the frontmatter is the
# prompt body, which becomes the model's system prompt.
llm_parse_template() {
  local file="$1" template="$2"
  LLM_TPL_MODEL="$LLM_MODEL_DEFAULT"
  LLM_TPL_STYLE=""
  LLM_TPL_SUFFIX="$template"
  LLM_TPL_BACKEND=""
  LLM_TPL_PROMPT=""

  # A leading `---` opens an optional frontmatter block of key: value
  # directives; everything after it (or the whole file, if absent) is the prompt.
  local line in_fm=false first=true key val
  while IFS= read -r line || [[ -n "$line" ]]; do
    if $first; then
      first=false
      if [[ "$line" == "---" ]]; then
        in_fm=true
        continue
      fi
    fi
    if $in_fm; then
      if [[ "$line" == "---" ]]; then
        in_fm=false
        continue
      fi
      key="${line%%:*}"
      val="${line#*:}"
      key="${key// /}"
      val="${val#"${val%%[![:space:]]*}"}"
      case "$key" in
        model) [[ -n "$val" ]] && LLM_TPL_MODEL="$val" ;;
        style) LLM_TPL_STYLE="$val" ;;
        suffix) [[ -n "$val" ]] && LLM_TPL_SUFFIX="$val" ;;
        backend) [[ -n "$val" ]] && LLM_TPL_BACKEND="$val" ;;
      esac
      continue
    fi
    LLM_TPL_PROMPT+="$line"$'\n'
  done <"$file"

  # Trim trailing whitespace/newlines from the prompt.
  LLM_TPL_PROMPT="${LLM_TPL_PROMPT%"${LLM_TPL_PROMPT##*[![:space:]]}"}"
}

llm_output_path() {
  # myfile.md + suffix rephrase -> myfile.rephrase.md ; no extension -> myfile.rephrase
  local file="$1" suffix="$2" dir base stem ext out_path
  dir="$(dirname "$file")"
  base="$(basename "$file")"
  if [[ "$base" == *.* ]]; then
    stem="${base%.*}"
    ext="${base##*.}"
    out_path="$dir/$stem.$suffix.$ext"
  else
    out_path="$dir/$base.$suffix"
  fi

  if [[ -e "$out_path" ]]; then
    local i=1
    while [[ -e "$out_path" ]]; do
      if [[ "$base" == *.* ]]; then
        out_path="$dir/$stem.$suffix.$i.$ext"
      else
        out_path="$dir/$base.$suffix.$i"
      fi
      ((i++))
    done
  fi

  printf '%s\n' "$out_path"
}

llm_user_prompt() {
  # The user turn: the default instruction plus any --add additions.
  local extra="$1" prompt="$LLM_INSTRUCTION_DEFAULT"
  [[ -n "$extra" ]] && prompt+=$'\n\n'"$extra"
  printf '%s' "$prompt"
}

llm_run_claude() {
  # Run the skill through the local `claude -p`: the skill body is appended to
  # claude's system prompt; the user turn + file content are piped on stdin.
  local system="$1" user="$2" model="$3"
  shift 3
  local -a files=("$@")
  local -a args=(-p --append-system-prompt "$system")
  [[ -n "$model" ]] && args+=(--model "$model")
  {
    printf -- '%s\n\n' "$user"
    for f in "${files[@]}"; do
      printf -- '--- FILE: %s ---\n' "$(basename "$f")"
      cat "$f"
      printf '\n\n'
    done
  } | claude "${args[@]}"
}

llm_run_via_llm() {
  # Run the skill through the `llm` CLI (OpenRouter/Gemini etc.): the skill body
  # is the system prompt (-s), the file is attached as a fragment (-f), and an
  # optional style file is added as a further system fragment (--sf).
  local system="$1" user="$2" model="$3" style_path="$4"
  shift 4
  local -a files=("$@")
  local -a args=("$user" -m "$model" -s "$system")
  [[ -n "$style_path" ]] && args+=(--sf "$style_path")
  for f in "${files[@]}"; do
    args+=(-f "$f")
  done
  llm "${args[@]}"
}

LLM_LAST_OUTPUT=""

llm_execute_skill() {
  local skill="$1" flag_backend="$2" flag_model="$3" flag_style="$4" extra="$5" flag_log="$6"
  shift 6
  local -a files=("$@")

  local tpl_path
  tpl_path="$(llm_skill_path "$skill")" || die "unknown skill: $skill (try 'maurice llm list')"

  local LLM_TPL_MODEL LLM_TPL_STYLE LLM_TPL_SUFFIX LLM_TPL_BACKEND LLM_TPL_PROMPT
  llm_parse_template "$tpl_path" "$skill"
  [[ -n "$LLM_TPL_PROMPT" ]] || die "skill has no prompt body: $tpl_path"

  # Backend: built-in default -> frontmatter -> CLI flag.
  local backend="$LLM_BACKEND_DEFAULT"
  [[ -n "$LLM_TPL_BACKEND" ]] && backend="$LLM_TPL_BACKEND"
  [[ -n "$flag_backend" ]] && backend="$flag_backend"
  case "$backend" in
    claude | or) ;;
    *) die "unknown backend: $backend (use 'claude' or 'or')" ;;
  esac

  if [[ "$backend" == "or" ]]; then
    require_cmd llm
  else
    require_cmd "$backend"
  fi

  local active_style="$LLM_STYLE_DEFAULT"
  [[ -n "$LLM_TPL_STYLE" ]] && active_style="$LLM_TPL_STYLE"
  [[ -n "$flag_style" ]] && active_style="$flag_style"

  local style_path=""
  if [[ -n "$active_style" ]]; then
    style_path="$(llm_resolve_style "$active_style")"
    [[ -f "$style_path" ]] || die "style file not found: $style_path"
  fi

  local out user system
  out="$(llm_output_path "${files[0]}" "$LLM_TPL_SUFFIX")"
  user="$(llm_user_prompt "$extra")"
  system="$LLM_TPL_PROMPT"

  if [[ "$backend" == claude ]]; then
    # `claude` has no system-fragment flag, so fold any style into the system prompt.
    [[ -n "$style_path" ]] && system+=$'\n\n'"$(cat "$style_path")"

    if $flag_log; then
      local log_file="${out}.log"
      {
        printf 'Backend: claude\nModel: %s\n\n' "${flag_model:-default}"
        printf '=== SYSTEM PROMPT ===\n%s\n\n' "$system"
        printf '=== USER PROMPT ===\n%s\n\n' "$user"
        for f in "${files[@]}"; do
          printf '=== FILE: %s ===\n' "$(basename "$f")"
          cat "$f"
          printf '\n\n'
        done
      } > "$log_file"
      ok "wrote log $log_file"
    fi

    ok "$skill [claude:${flag_model:-default}] -> $out"
    llm_run_claude "$system" "$user" "$flag_model" "${files[@]}" > "$out" || {
      rm -f "$out"
      die "claude failed"
    }
  else
    local model="${flag_model:-$LLM_TPL_MODEL}"
    [[ "$model" != openrouter/* ]] && model="openrouter/$model"

    if $flag_log; then
      local log_file="${out}.log"
      {
        printf 'Backend: or (llm)\nModel: %s\n\n' "$model"
        printf '=== SYSTEM PROMPT ===\n%s\n\n' "$system"
        if [[ -n "$style_path" ]]; then
          printf '=== STYLE FRAGMENT ===\n%s\n\n' "$(cat "$style_path")"
        fi
        printf '=== USER PROMPT ===\n%s\n\n' "$user"
        for f in "${files[@]}"; do
          printf '=== FILE: %s ===\n' "$(basename "$f")"
          cat "$f"
          printf '\n\n'
        done
      } > "$log_file"
      ok "wrote log $log_file"
    fi

    ok "$skill [or:$model] -> $out"
    llm_run_via_llm "$system" "$user" "$model" "$style_path" "${files[@]}" > "$out" || {
      rm -f "$out"
      die "or (llm) failed"
    }
  fi
  LLM_LAST_OUTPUT="$out"
  ok "wrote $out"
}

llm_run_stage_args() {
  local -a args=("$@") pos=()
  local flag_backend="" flag_model="" flag_style="" extra="" flag_log=false
  while ((${#args[@]})); do
    case "${args[0]}" in
      --via|-b|--backend) flag_backend="${args[1]:-}"; args=("${args[@]:2}") ;;
      -m|--model) flag_model="${args[1]:-}"; args=("${args[@]:2}") ;;
      -s|--style) flag_style="${args[1]:-}"; args=("${args[@]:2}") ;;
      -a|--add) [[ -n "$extra" ]] && extra+=$'\n\n'; extra+="${args[1]:-}"; args=("${args[@]:2}") ;;
      -l|--log) flag_log=true; args=("${args[@]:1}") ;;
      --) pos+=("${args[@]:1}"); break ;;
      -*) die "unknown flag: ${args[0]} (see 'maurice llm -h')" ;;
      *) pos+=("${args[0]}"); args=("${args[@]:1}") ;;
    esac
  done

  ((${#pos[@]})) || die "no file given (see 'maurice llm -h')"
  local skill=""; local -a files=()
  if [[ ! -f "${pos[0]}" ]]; then
    skill="${pos[0]}"; files=("${pos[@]:1}")
  else
    files=("${pos[@]}")
  fi
  ((${#files[@]})) || die "no file given (see 'maurice llm -h')"
  for f in "${files[@]}"; do [[ -f "$f" ]] || die "file not found: $f"; done
  if [[ -z "$skill" ]]; then
    local names
    names="$(llm_skill_names)"
    [[ -n "$names" ]] || die "no skills found in any skill dir"
    [[ -t 0 ]] || die "no skill given and no interactive terminal to pick one"
    skill="$(cli_gum choose --header "skill for $(basename "${files[0]}")" <<<"$names")" || exit 0
  fi
  [[ -n "$skill" ]] || exit 0
  llm_execute_skill "$skill" "$flag_backend" "$flag_model" "$flag_style" "$extra" "$flag_log" "${files[@]}"
}

llm_plan_stage_output() {
  local -a args=("$@") pos=()
  while ((${#args[@]})); do
    case "${args[0]}" in
      --via|-b|--backend|-m|--model|-s|--style|-a|--add) args=("${args[@]:2}") ;;
      -l|--log) args=("${args[@]:1}") ;;
      --) pos+=("${args[@]:1}"); break ;;
      -*) die "unknown flag: ${args[0]} (see 'maurice llm -h')" ;;
      *) pos+=("${args[0]}"); args=("${args[@]:1}") ;;
    esac
  done
  ((${#pos[@]} >= 2)) || die "a chain LLM stage needs a named skill and input artifact"
  local skill="${pos[0]}" input="${pos[${#pos[@]} - 1]}" tpl
  [[ ! -f "$skill" ]] || die "a chain LLM stage needs a named skill"
  tpl="$(llm_skill_path "$skill")" || die "unknown skill: $skill"
  local LLM_TPL_MODEL LLM_TPL_STYLE LLM_TPL_SUFFIX LLM_TPL_BACKEND LLM_TPL_PROMPT
  llm_parse_template "$tpl" "$skill"
  llm_output_path "$input" "$LLM_TPL_SUFFIX"
}

llm_chain_confirm_delivery() {
  local artifact="$1" kind="$2"
  say "Delivery  $kind: $artifact"
  if cli_can_gum; then
    cli_gum confirm "Send this $kind to Telegram?" || die "delivery cancelled"
  elif [[ -t 0 ]]; then
    local answer
    read -r -p "Send this $kind to Telegram? [y/N] " answer
    [[ "$answer" =~ ^[Yy]([Ee][Ss])?$ ]] || die "delivery cancelled"
  else
    die "telegram delivery needs a terminal confirmation (or pass --yes)"
  fi
}

cmd_llm_chain() {
  local chain_yes=false chain_dry_run=false
  while [[ "${1:-}" == --yes || "${1:-}" == --dry-run ]]; do
    case "$1" in
      --yes) chain_yes=true ;;
      --dry-run) chain_dry_run=true ;;
    esac
    shift
  done

  local -a stage=() initial=()
  while (($#)) && [[ "$1" != --then ]]; do initial+=("$1"); shift; done
  ((${#initial[@]})) || die "chain needs an initial skill and file"
  if $chain_dry_run; then
    say "Plan      llm ${initial[*]}"
  else
    llm_run_stage_args "${initial[@]}"
  fi

  local artifact="${LLM_LAST_OUTPUT:-}" artifact_kind=text
  if $chain_dry_run; then
    artifact="$(llm_plan_stage_output "${initial[@]}")"
    say "Artifact  $artifact"
  fi

  while (($#)); do
    [[ "$1" == --then ]] || die "expected --then before the next chain stage"
    shift
    stage=()
    while (($#)) && [[ "$1" != --then ]]; do stage+=("$1"); shift; done
    ((${#stage[@]})) || die "--then needs a stage"
    case "${stage[0]}" in
      llm)
        ((${#stage[@]} >= 2)) || die "llm stage needs a skill"
        if $chain_dry_run; then
          say "Plan      ${stage[*]} $artifact"
          artifact="$(llm_plan_stage_output "${stage[@]:1}" "$artifact")"
          say "Artifact  $artifact"
        else
          llm_run_stage_args "${stage[@]:1}" "$artifact"
          artifact="$LLM_LAST_OUTPUT"
          ok "chain artifact $artifact"
        fi
        ;;
      text-to-speech)
        [[ "$artifact_kind" == text ]] || die "text-to-speech needs text input, got $artifact"
        if $chain_dry_run; then
          say "Plan      text-to-speech ${stage[*]:1} $artifact"
          artifact_kind=audio
        else
          artifact="$(text-to-speech --print-output "$artifact" "${stage[@]:1}")"
          [[ -f "$artifact" ]] || die "text-to-speech did not produce an audio file"
          artifact_kind=audio
          ok "chain artifact $artifact"
        fi
        ;;
      telegram-send)
        if $chain_dry_run; then
          say "Plan      telegram-send ${stage[*]:1} $artifact ($artifact_kind)"
          (($# == 0)) || die "telegram-send must be the final chain stage"
          continue
        fi
        local delivery_kind=text; local -a delivery_args=("${stage[@]:1}")
        if [[ "$artifact_kind" == audio ]]; then
          delivery_kind=audio
          delivery_args=(--voice "$artifact" "${delivery_args[@]}")
        else
          delivery_args=(-f "$artifact" "${delivery_args[@]}")
        fi
        (($# == 0)) || die "telegram-send must be the final chain stage"
        $chain_yes || llm_chain_confirm_delivery "$artifact" "$delivery_kind"
        telegram-send "${delivery_args[@]}"
        ;;
      *) die "unsupported chain stage: ${stage[0]} (use llm, text-to-speech, or telegram-send)" ;;
    esac
  done
}

cmd_llm() {
  case "${1:-}" in
    chain)
      shift
      cmd_llm_chain "$@"
      return 0
      ;;
    -h | --help)
      cat <<'EOF'
Usage:
  maurice llm [opts] <skill> <file>...   run a named skill on one or more files
  maurice llm [opts] <file>...           pick a skill interactively, then run it
  maurice llm list                       list available skills
  maurice llm chain [--yes] [--dry-run] <skill> <file> --then <stage>...

Options:
  --via claude|or    backend to run through (default: claude)
  -m, --model NAME   model override (claude model, or OpenRouter model)
  -s, --style PATH   style override (default: phrasing/SKILL.md)
  -a, --add TEXT     extra instruction appended to the prompt (repeatable)
  -l, --log          create a log file sidecar with the exact prompt and model

The skill's SKILL.md body is used as the system prompt; a default instruction
plus any --add text is the user prompt; the file is attached. `claude` runs the
local `claude -p`; `or` runs the `llm` CLI (OpenRouter). Skills are read
from <root>/<name>/SKILL.md across ~/.config/skills and the soilytix
claude-plugin general/engineering skill dirs (override with MAURICE_SKILL_DIRS).
Output is written next to the file as <name>.<skill>.<ext>.

Chain stages are `llm <skill>`, `text-to-speech`, and `telegram-send`.
Each stage receives the previous artifact; intermediate artifacts are retained.
Telegram delivery asks for confirmation unless `chain --yes` is given.
EOF
      return 0
      ;;
    list | "")
      local names
      names="$(llm_skill_names)"
      [[ -n "$names" ]] || die "no skills found in any skill dir"
      printf '%s\n' "$names"
      return 0
      ;;
  esac

  local flag_backend="" flag_model="" flag_style="" extra="" flag_log=false saw_end_of_options=false
  local -a pos=()
  while (($#)); do
    case "$1" in
      --via | -b | --backend) flag_backend="${2:-}"; shift 2 ;;
      -m | --model) flag_model="${2:-}"; shift 2 ;;
      -s | --style) flag_style="${2:-}"; shift 2 ;;
      -a | --add) [[ -n "$extra" ]] && extra+=$'\n\n'; extra+="${2:-}"; shift 2 ;;
      -l | --log) flag_log=true; shift ;;
      --) saw_end_of_options=true; shift; while (($#)); do pos+=("$1"); shift; done ;;
      -*) die "unknown flag: $1 (see 'maurice llm -h')" ;;
      *) pos+=("$1"); shift ;;
    esac
  done

  local -a run_args=()
  [[ -n "$flag_backend" ]] && run_args+=(--via "$flag_backend")
  [[ -n "$flag_model" ]] && run_args+=(--model "$flag_model")
  [[ -n "$flag_style" ]] && run_args+=(--style "$flag_style")
  $flag_log && run_args+=(--log)
  [[ -n "$extra" ]] && run_args+=(--add "$extra")
  $saw_end_of_options && run_args+=(--)
  if ((${#run_args[@]})); then
    llm_run_stage_args "${run_args[@]}" "${pos[@]}"
  else
    llm_run_stage_args "${pos[@]}"
  fi
}

cmd_status() {
  require_cmd git-go-status git-go

  # flush the terminal screen
  clear >&2

  # stdout carries the picked path for the caller's `cd`, so draw the banner
  # on stderr (the terminal) above the fzf picker.
  show_maurice_command_banner 2

  local repo_path
  repo_path=$(git-go-status -p "$@") || exit $?
  [[ -n "$repo_path" ]] || exit 0

  local action=enter
  if [[ -t 0 ]]; then
    action=$(cli_gum choose --header "$(basename "$repo_path") — next action" --selected enter enter commit)
  fi

  if [[ "$action" == commit ]]; then
    (cd "$repo_path" && git-go -y) || warn "commit in $repo_path failed"
    # back to the picker instead of cd-ing; the eventual `enter` prints the path
    cmd_status "$@"
    return
  fi

  git -C "$repo_path" status >&2
  printf '%s\n' "$repo_path"
}

main() {
  if (($# == 0)); then
    clear_maurice_terminal
    show_maurice_home_screen
    exit 0
  fi

  # status draws its own banner on stderr (stdout is captured for `cd`)
  case "${1:-}" in
    status | s) clear_maurice_terminal 2 ;;
    *) clear_maurice_terminal ;;
  esac

  case "${1:-}" in
    status | s) ;;
    *) show_maurice_command_banner ;;
  esac

  case "${1:-}" in
    doctor)
      shift
      run_doctor "${1:-all}"
      ;;
    init)
      shift
      init_maurice "$@"
      ;;
    add)
      shift
      add_tracked_file "$@"
      ;;
    list)
      render_links all
      ;;
    apply)
      apply_links all
      ;;
    cowork)
      cmd_cowork
      ;;
    claude)
      cmd_claude
      ;;
    status | s)
      shift
      cmd_status "$@"
      ;;
    llm)
      shift
      cmd_llm "$@"
      ;;
    commit | c)
      shift
      require_cmd git-go
      local commit_yes=true
      local commit_args=()
      while [[ $# -gt 0 ]]; do
        case "$1" in
          -i | --interactive) commit_yes=false ;;
          -p | --no-push | --skip-push) commit_args+=(--no-push) ;;
          -t | --no-test | --skip-test | --skip-tests) commit_args+=(--no-test) ;;
          -f | --force) commit_args+=(--force) ;;
          *) commit_args+=("$1") ;;
        esac
        shift
      done
      if $commit_yes; then
        exec git-go -y "${commit_args[@]+"${commit_args[@]}"}"
      else
        exec git-go "${commit_args[@]+"${commit_args[@]}"}"
      fi
      ;;
    investigate | bootstrap | links)
      usage >&2
      exit 1
      ;;
    *)
      usage >&2
      exit 1
      ;;
  esac
}

main "$@"

#!/usr/bin/env bash
# .maurice-art.sh — Internal art/animation helpers for the maurice CLI.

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

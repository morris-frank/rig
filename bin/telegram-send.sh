#!/usr/bin/env bash
# telegram-send — post a message to Telegram via the Bot API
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

_BIN="$(resolve_script_dir)"
# shellcheck source=.cli-common.sh
source "$_BIN/.cli-common.sh"

API_BASE=${TELEGRAM_API_BASE:-https://api.telegram.org}

# The API caps a message at 4096 UTF-16 code units. Bash counts characters, and
# astral-plane characters (emoji) cost two code units each, so it cannot measure
# the real limit — this leaves enough headroom that it never has to.
CHUNK_MAX=3500

# Telegram throttles a bot to roughly one message per second in a single chat,
# so a long body paced at that rate beats a burst that trips a 429 partway.
CHUNK_DELAY=1

# --setup waits this long for you to message the bot.
SETUP_POLL_TRIES=45
SETUP_POLL_DELAY=2

usage() {
  say "Usage: telegram-send [options] [text… | FILE]"
  say ""
  say "  Body comes from --file, else positional text, else stdin. A single"
  say "  readable positional audio is sent as audio; .opus/.ogg as voice."
  say ""
  say "  -f, --file FILE    send FILE's contents as the body"
  say "      --audio FILE   send FILE as an audio attachment"
  say "      --voice FILE   send FILE as a Telegram voice message"
  say "  -c, --chat ID      override TELEGRAM_CHAT_ID"
  say "      --html         render the body as HTML"
  say "      --markdown     render the body as MarkdownV2"
  say "  -s, --silent       deliver without a notification sound"
  say "  -n, --dry-run      print the plan, send nothing"
  say "      --setup        guided first-time setup"
  say "  -h, --help         this text"
  exit "${1:-1}"
}

# ---------------------------------------------------------------- api

TG_ERR_FILE=""
trap 'rm -f "${TG_ERR_FILE:-}"' EXIT

tg_init() {
  # Allocate curl's stderr sink here in the parent. tg_api runs inside a command
  # substitution, so anything it assigned would be lost with that subshell —
  # the path has to be known before the first request.
  [[ -n "$TG_ERR_FILE" ]] || TG_ERR_FILE=$(mktemp) || die "mktemp failed"
}

tg_api() {
  # tg_api METHOD [curl args…] — POST to the Bot API and print the response body.
  # The token travels in a config file on stdin rather than argv so it stays out
  # of the process table; --fail-with-body still gives us Telegram's own error.
  # curl's stderr is held back so tg_fail can pick the better of the two messages.
  local method=$1
  shift
  printf 'url = "%s/bot%s/%s"\n' "$API_BASE" "$TOKEN" "$method" |
    curl -sS --fail-with-body --config - "$@" 2>"$TG_ERR_FILE"
}

tg_fail() {
  # tg_fail CONTEXT BODY — die with Telegram's own "description" where the API
  # answered, and with curl's message where it never got that far. Every capture
  # is `|| true`: a failing one must not abort us before we reach die.
  local reason
  reason=$(printf '%s' "${2:-}" | sed -n 's/.*"description":"\([^"]*\)".*/\1/p' | head -1 || true)
  if [[ -z "$reason" && -s "$TG_ERR_FILE" ]]; then
    reason=$(sed -n '1s/^curl: ([0-9]*) //p' "$TG_ERR_FILE" || true)
    [[ -n "$reason" ]] || reason=$(head -1 "$TG_ERR_FILE" || true)
  fi
  die "$1${reason:+: $reason}"
}

# ---------------------------------------------------------------- body

split_body() {
  # split_body TEXT — fill the CHUNKS array, breaking on a newline where the
  # window allows and hard-splitting only when a single line is oversized.
  local rest=$1 chunk upto
  CHUNKS=()
  while [[ -n "$rest" ]]; do
    if ((${#rest} <= CHUNK_MAX)); then
      CHUNKS+=("$rest")
      return 0
    fi
    chunk=${rest:0:CHUNK_MAX}
    upto=${chunk%$'\n'*}
    if [[ "$chunk" == *$'\n'* && -n "$upto" ]]; then
      # +1 drops the newline we broke on
      rest=${rest:$((${#upto} + 1))}
      chunk=$upto
    else
      rest=${rest:CHUNK_MAX}
    fi
    CHUNKS+=("$chunk")
  done
}

send_chunk() {
  local text=$1 resp
  local -a args=(--data-urlencode "chat_id=$CHAT" --data-urlencode "text=$text")
  [[ -n "$parse_mode" ]] && args+=(--data-urlencode "parse_mode=$parse_mode")
  $silent && args+=(--data-urlencode "disable_notification=true")

  resp=$(tg_api sendMessage "${args[@]}") || tg_fail "send failed" "$resp"
}

send_media() {
  local field=$1 method=$2 resp
  local -a args=(-F "chat_id=$CHAT" -F "$field=@$media")
  $silent && args+=(-F "disable_notification=true")
  resp=$(tg_api "$method" "${args[@]}") || tg_fail "send failed" "$resp"
}

# ---------------------------------------------------------------- setup

prompt_secret() {
  local label=$1 value
  if cli_can_gum; then
    value=$(cli_gum input --password --prompt "$label ")
  else
    printf '%s ' "$label" >&2
    read -rs value </dev/tty
    printf '\n' >&2
  fi
  printf '%s' "$value"
}

cmd_setup() {
  require_cmd curl jq
  [[ -t 0 || -t 1 ]] || die "--setup needs a terminal"
  tg_init

  say "Create a bot first: message @BotFather in Telegram, send /newbot, give it"
  say "a display name and a username ending in 'bot'. It replies with a token."
  say ""

  TOKEN=$(prompt_secret "Paste the token:")
  [[ -n "$TOKEN" ]] || die "no token given"

  local resp username
  resp=$(tg_api getMe) || tg_fail "token rejected" "$resp"
  username=$(printf '%s' "$resp" | jq -r '.result.username // empty')
  [[ -n "$username" ]] || die "unexpected getMe response"
  ok "bot @$username reachable"

  say ""
  say "A bot cannot message you first. Open https://t.me/$username, press Start,"
  say "and send it anything — waiting…"

  # Take the most recent update that actually carries a chat, so entries with no
  # .message (edits, callbacks) cannot mask a real one, and read the id and the
  # name off that same object.
  local chat chat_id chat_name tries=0
  while ((tries < SETUP_POLL_TRIES)); do
    # A webhook makes getUpdates unusable; report that rather than spinning.
    resp=$(tg_api getUpdates --data-urlencode "limit=10") ||
      tg_fail "could not read updates" "$resp"
    chat=$(printf '%s' "$resp" | jq -c '[.result[].message.chat | values] | last // empty')
    if [[ -n "$chat" ]]; then
      chat_id=$(printf '%s' "$chat" | jq -r '.id')
      chat_name=$(printf '%s' "$chat" |
        jq -r '.title // ([.first_name, .last_name | values] | join(" "))')
      break
    fi
    tries=$((tries + 1))
    sleep "$SETUP_POLL_DELAY"
  done
  [[ -n "${chat_id:-}" ]] || die "no message arrived — run --setup again once you have messaged the bot"
  ok "found chat${chat_name:+ $chat_name} (id $chat_id)"

  CHAT=$chat_id
  parse_mode=""
  silent=false
  send_chunk "telegram-send is wired up."
  ok "test message delivered"

  say ""
  say "Add to ~/.config/shell/secrets.zsh:"
  say ""
  say "  export TELEGRAM_BOT_TOKEN=$TOKEN"
  say "  export TELEGRAM_CHAT_ID=$chat_id"
}

# ---------------------------------------------------------------- args

file=""
media=""
media_field=""
chat_override=""
parse_mode=""
silent=false
dry_run=false
setup=false
declare -a words=()

while (($#)); do
  case "$1" in
    -f | --file)
      [[ -z "$media" ]] || die "cannot combine --file with media"
      file=${2:-}
      [[ -n "$file" ]] || usage
      shift 2
      ;;
    --audio)
      [[ -z "$media" && -z "$file" ]] || die "choose one media input"
      media=${2:-}
      media_field=audio
      [[ -n "$media" ]] || usage
      shift 2
      ;;
    --voice)
      [[ -z "$media" && -z "$file" ]] || die "choose one media input"
      media=${2:-}
      media_field=voice
      [[ -n "$media" ]] || usage
      shift 2
      ;;
    -c | --chat)
      chat_override=${2:-}
      [[ -n "$chat_override" ]] || usage
      shift 2
      ;;
    --html) parse_mode=HTML; shift ;;
    --markdown) parse_mode=MarkdownV2; shift ;;
    -s | --silent) silent=true; shift ;;
    -n | --dry-run) dry_run=true; shift ;;
    --setup) setup=true; shift ;;
    -h | --help) usage 0 ;;
    --)
      shift
      while (($#)); do words+=("$1"); shift; done
      ;;
    -*) die "unknown option: $1" ;;
    *) words+=("$1"); shift ;;
  esac
done

require_cmd curl

if $setup; then
  cmd_setup
  exit 0
fi

# ---------------------------------------------------------------- run

# A bare file path is the convenient path for a generated audio artifact:
# `telegram-send recording.m4a`. Telegram processes Opus/Ogg as voice media;
# sending it through sendAudio can make clients try to handle it incorrectly.
# Explicit --audio/--voice override this inference, and we only infer when
# there is exactly one argument so ordinary text is unchanged.
if [[ -z "$media" && -z "$file" && ${#words[@]} -eq 1 && -f "${words[0]}" && -r "${words[0]}" ]]; then
  media=${words[0]}
  case "$media" in
    *.opus | *.OPUS | *.ogg | *.OGG) media_field=voice ;;
    *) media_field=audio ;;
  esac
  words=()
fi

if [[ -n "$media" ]]; then
  [[ -r "$media" ]] || die "cannot read media: $media"
  ((${#words[@]} == 0)) || die "cannot send text and media together"
elif [[ -n "$file" ]]; then
  [[ -r "$file" ]] || die "cannot read file: $file"
  body=$(cat -- "$file")
elif ((${#words[@]})); then
  body="${words[*]}"
elif [[ ! -t 0 ]]; then
  body=$(cat)
else
  usage
fi

if [[ -z "$media" ]]; then
  [[ -n "${body//[[:space:]]/}" ]] || die "refusing to send an empty message"
fi

TOKEN=$(require_secret TELEGRAM_BOT_TOKEN "run: telegram-send --setup")
if [[ -n "$chat_override" ]]; then
  CHAT=$chat_override
else
  CHAT=$(require_secret TELEGRAM_CHAT_ID "run: telegram-send --setup")
fi

if [[ -z "$media" ]]; then
  split_body "$body"
fi

if $dry_run; then
  say "chat       $CHAT"
  if [[ -n "$media" ]]; then
    say "media      $media ($media_field)"
    exit 0
  fi
  say "parse_mode ${parse_mode:-none (plain text)}"
  say "silent     $silent"
  say "chunks     ${#CHUNKS[@]} (${#body} chars)"
  for chunk in "${CHUNKS[@]}"; do
    say "  --- ${#chunk} chars ---"
    printf '%s\n' "$chunk" >&2
  done
  exit 0
fi

tg_init
if [[ -n "$media" ]]; then
  if [[ "$media_field" == voice ]]; then
    send_media voice sendVoice
  else
    send_media audio sendAudio
  fi
  ok "sent $media_field"
  exit 0
fi
first=true
for chunk in "${CHUNKS[@]}"; do
  $first || sleep "$CHUNK_DELAY"
  first=false
  send_chunk "$chunk"
done

if ((${#CHUNKS[@]} > 1)); then
  ok "sent (${#CHUNKS[@]} messages)"
else
  ok "sent"
fi

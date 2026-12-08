<img src="icons/icon.png" align="left" width="128" hspace="16" alt="tg icon">

<h3>tg</h3>

<p>
  <sub>THE SHELL'S LINE TO YOUR PHONE</sub>
  <br>
  <strong>Posts a message, a file or audio to your own Telegram chat, from a terminal, a cron job or an agent.</strong>
  <br>
  <br>
  <a href="https://github.com/morris-frank/tg/actions/workflows/ci.yml">
    <img src="https://img.shields.io/github/actions/workflow/status/morris-frank/tg/ci.yml?style=flat-square&amp;label=CI&amp;labelColor=16211B&amp;color=1AB172" alt="CI">
  </a>
  <img src="https://img.shields.io/badge/install-brew%20HEAD-8EDE3D?style=flat-square&amp;labelColor=16211B" alt="Installs with brew from HEAD">
  <img src="https://img.shields.io/badge/needs-bash%20%C2%B7%20curl%20%C2%B7%20jq-1AB172?style=flat-square&amp;labelColor=16211B" alt="Needs bash, curl and jq">
</p>

<br clear="left">

- [What it does](#what-it-does)
- [Install](#install)
- [Usage](#usage)
- [Configuration](#configuration)
- [Development](#development)

## What it does

One bash script that talks to the Telegram Bot API. It exists for the unattended cases (a
launchd job, a Claude Code hook, the tail of a long build), which is why it is a binary and not a
shell function.

- **Text from stdin, args or a file.** Plain text by default, because piped logs are full of `_`,
  `*` and `[` that MarkdownV2 would reject; `--markdown` / `--html` opt in to formatting.
- **Long bodies split** at 3500 characters on a newline, paced one message a second so Telegram
  never throttles mid-send.
- **Media inferred from the file**: `.opus`/`.ogg` as voice, other audio, images and video as
  media, anything else as a document. Audio over the 50 MB upload cap is split with ffmpeg.
- **Errors say why**: Telegram's own `description`, or curl's message, never a bare status.
- **The token stays out of the process table**: curl reads it from a config on stdin.

It never reads messages, only `getUpdates` once during `--setup` to find your chat.

## Install

```sh
brew tap morris-frank/tg https://github.com/morris-frank/tg
brew install --HEAD morris-frank/tg/tg
tg --setup
```

Or in a Brewfile:

```ruby
tap "morris-frank/tg", "https://github.com/morris-frank/tg"
brew "morris-frank/tg/tg", args: ["HEAD"]
```

Upgrade with `brew upgrade --fetch-HEAD tg`. `ffmpeg` is needed only to split long
audio, `perl` only for `--markdown`.

## Usage

```sh
echo "deploy finished" | tg     # stdin, the main path
tg "build failed on main"       # positional
tg -f report.md --markdown      # file body, formatted
tg brief.pdf                    # a document
tg --voice brief.opus           # a voice message
tg -n "test"                    # dry run: target, mode and chunks, no API call
```

`-c`/`--chat` overrides the target, `-s`/`--silent` sends without a notification sound.
`--help` lists the rest.

## Configuration

| Variable | Default | Consumed by |
|---|---|---|
| `TELEGRAM_BOT_TOKEN` 🔑 | — | every send |
| `TELEGRAM_CHAT_ID` | — | every send, unless `--chat` |
| `TG_ENV` | `~/.config/shell/secrets.zsh` | the file read when the two above are not in the environment |
| `TELEGRAM_API_BASE` | `https://api.telegram.org` | a self-hosted Bot API server |

`tg --setup` makes the bot with you: paste the token from `@BotFather`, message the
bot once, and it finds the chat id, sends a test message and prints the two `export` lines for
that file. The file is read directly because cron and launchd never run your shell profile.

## Development

Needs mise; `mise install` brings shellcheck, shfmt, prek and gitleaks and installs the hook.
`mise run check` is the definition of done and what CI runs. [`AGENTS.md`](AGENTS.md) is the
working agreement.

<img src="icons/icon.png" align="left" width="128" hspace="16" alt="nblm icon">

<h3>nblm</h3>

<p>
  <sub>SOURCES IN, AUDIO OVERVIEW OUT</sub>
  <br>
  <strong>Every NotebookLM notebook from every signed-in account in one terminal list, and a new notebook with its audio overview from a folder, files or Zotero links.</strong>
  <br>
  <br>
  <img src="https://img.shields.io/badge/install-brew%20HEAD-8EDE3D?style=flat-square&amp;labelColor=16211B" alt="Installs with brew from HEAD">
  <a href="src/main.ts">
    <img src="https://img.shields.io/badge/TypeScript-Bun%20%2B%20OpenTUI-1AB172?style=flat-square&amp;labelColor=16211B" alt="TypeScript on Bun and OpenTUI">
  </a>
  <img src="https://img.shields.io/badge/runs%20on-macOS-8EDE3D?style=flat-square&amp;labelColor=16211B" alt="Runs on macOS">
</p>

<br clear="left">

- [What it does](#what-it-does)
- [Install](#install)
- [Usage](#usage)
- [Configuration](#configuration)
- [Development](#development)

## What it does

TypeScript on Bun, with the screen drawn by the repo's shared OpenTUI kit (`tools/tui-kit`).

- **One list of every notebook.** Consumer NotebookLM accounts are read with the cookies of a
  Chrome profile; NotebookLM Enterprise accounts through its API with `gcloud`. Notebooks and
  their audio land in one folder with an `index.json`.
- **A full-screen list**, newest first, with the notebook's sources, summary and transcript in a
  preview: play its audio, open it on the web, open its paper, create one from a pasted link.
  Sync, revoice, create and publish run in the background behind a footer spinner.
- **New notebooks from files**: a folder, files, or a Zotero collection or item link (its PDFs).
  It uploads them, waits for processing, starts the audio overview with your focus and opens it.
- **A Zotero queue**: items tagged `nblm` get a notebook; a later run files the audio back as an
  Audio Recording, with its transcript, related to every paper it used. It works the group, and
  your own library too with `personal = true` under `[zotero]`.
- **A Zotero backfill** (`nblm -b`): notebooks whose every source is a paper already in one Zotero
  library get their audio filed the same way, and those papers are tagged `nblm:done`.
- **An unlisted podcast** of the notebooks you mark, published to a bucket with rclone.

It never deletes or edits a remote notebook, except one it just created whose audio hit the daily limit.

## Install

```sh
brew tap morris-frank/rig https://github.com/morris-frank/rig
brew install --HEAD morris-frank/rig/nblm
nblm --setup
```

Or in a Brewfile:

```ruby
tap "morris-frank/rig", "https://github.com/morris-frank/rig"
brew "morris-frank/rig/nblm", args: ["HEAD"]
```

Upgrade with `brew upgrade --fetch-HEAD nblm`. Brew brings Bun. Needs macOS with Google Chrome for consumer
accounts (cookies are read from Chrome's profile and decrypted with the Keychain key); `gcloud` for Enterprise accounts; `rclone` only to publish; `cappy` and `typst` only to file
transcripts into Zotero; `mise` in the podcast site only to publish and edit show notes. The first run may raise the Keychain prompt for "Chrome Safe Storage".

## Usage

```sh
nblm                                  # the TUI; ^r syncs (as nblm -s)
nblm ~/papers/amp -t "Antimicrobial peptides" -f "for agronomists: modes of action, field evidence"
nblm "https://www.zotero.org/groups/…/collections/…"   # a Zotero collection's PDFs
nblm -s                               # sync every account and the Zotero `nblm` tag queue, no TUI
nblm -p                               # publish the marked notebooks
```

`-a EMAIL` picks the account that creates the notebook, `-l` the audio language. Piped, `nblm`
prints the list as a tab-separated table (date, sources, audio, title, URL) instead.

Keys in the list (each ctrl key also works as its bare letter once you leave the filter with esc):

| Key | Action |
|---|---|
| enter, `p` | play the audio overview (a choice when there are several) |
| `^o` `o` | open the notebook on the web |
| `^z` `z` | open its Zotero paper |
| `^s` `s` | mark or unmark it for the podcast, then publish in the background |
| `^e` `e` | edit the episode's show notes (`mise run podcast:note`) |
| `^v` `v` | revoice: a fresh audio overview, in the background |
| `^n` `n` | new notebook from a Zotero link, file or folder |
| `^r` `r` | sync every account, in the background |
| `^y` `y` | copy the notebook's URL |
| `?` | every key |

## Configuration

`nblm --setup` writes `~/.local/share/nblm/config.toml` step by step, and is offered whenever the
file is missing or broken. Its tables: `[[chrome]]` (a Chrome profile; every account in its
switcher is synced), `[[enterprise]]` (a gcloud account, project number and location),
`[zotero]` and `[publish]`.

| Variable | Default | Consumed by |
|---|---|---|
| `NBLM_HOME` | `~/.local/share/nblm` | config, `notebooks/`, `index.json` and `nblm.log` |
| `ZOTERO_API_KEY` 🔑 | — | Zotero links and the queue, when `[zotero]` has no `key` |

## Development

Part of the repo's Bun workspace (run `bun install` at the root). Needs mise; `mise install`
brings bun, prek and gitleaks and installs the hooks; commit typechecks, push runs `bun test`.
The code is `src/` (`main.ts` the CLI and screen, `nblm.ts` sync/create/publish, `google.ts` and
`zotero.ts` the remote APIs, `cookies.ts` Chrome's cookie store, `lib.ts` pure logic, `py.ts` the
Python-compatible JSON and time formatting that keeps files written by the former Python version
byte-identical); tests are in `test/`.
`mise run check` is the definition of done and what CI runs. [`AGENTS.md`](AGENTS.md) is the
working agreement.

# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## What this repo is

Personal dotfiles and tooling for Maurice Frank. `home/` mirrors `$HOME` — every file in it is symlinked into the real home directory by `maurice apply`. The repo also contains a Claude Code plugin that bundles the skills and agents from `home/.config/skills/` and `home/.config/agents/`.

## Core commands

```bash
# Manage dotfiles
maurice list              # show symlink status for all tracked files
maurice apply             # create / repair symlinks in $HOME
maurice add <file>        # track a new dotfile (copies into home/, replaces with symlink)
maurice doctor            # full system health check (zsh, brew, links, ui)
maurice doctor links      # link status only

# Build and install the Claude plugin
maurice cowork            # build dist/morris-frank.plugin for Claude CoWork
maurice claude            # register marketplace + install via claude CLI

# Bootstrap (fresh machine)
maurice init              # clone repo and apply all symlinks

# Daily git workflow (also via the `m` shell function)
maurice commit            # auto-stage, generate a Conventional Commit message via `llm`, commit, push — `m c`
maurice status            # fzf-pick a repo under ~/code/<owner>/ and cd into it — `m s`
```

## Linting / pre-commit

```bash
pre-commit run --all-files          # run all hooks
pre-commit run shellcheck           # shellcheck only
pre-commit run betterleaks          # secrets scanner only
```

Hooks:
- **betterleaks** — secrets scanner on every commit
- **shellcheck** — error-level only, runs on `home/.local/bin/*.sh`

## Architecture

### Dotfile management

`home/` is the single source of truth. `maurice apply` walks every file under `home/` and creates an absolute symlink from `$HOME/<rel-path>` → `<repo>/home/<rel-path>`. Files ignored by git are not linked.

**Naming rule for `home/.local/bin/`**: extensions are stripped on link (e.g. `git-go.sh` → `~/.local/bin/git-go`, `stt.py` → `~/.local/bin/stt`). Non-executable files in that directory are skipped.

### CLI scripts

All shell scripts in `home/.local/bin/` source `.cli-common.sh` for shared UI (themed output via `gum`, `ok`/`warn`/`die`/`skip` helpers, progress logging). Python CLIs import `_cli_ui`. `.cli-theme.env` sets the color palette. The `doctor ui` subcommand verifies that every managed CLI is on this shared path.

### git-go suite

`git-go` is the main entry point: it detects whether the cwd is a git repo and dispatches to either `git-go-init` (first-time setup) or `git-go-commit` (conventional commit via `llm` CLI). `git-go-commit` auto-stages, sends the diff to `llm`, proposes a Conventional Commit message, and offers Commit / Edit / Cancel. Before generating the message it runs two gates: pre-commit hooks on staged files, then a pre-push + `mise run test` gate. `--no-test` skips the second gate but keeps the pre-commit hooks; `-f`/`--force` skips both. These flags flow through `maurice commit` (`-t`/`--no-test`, `-f`/`--force`) and `git-go`. `git-go-status` gives a global, recency-filtered overview of all repos under `~/code/<owner>/` and can fuzzy-pick one with fzf (`-p`).

The suite is reached through `maurice`, not invoked directly: `maurice commit`/`m c` runs `git-go -y` (skip all prompts), and `maurice status`/`m s` runs `git-go-status -p` and `cd`s into the picked repo. `m` is a `.zshrc` shell function (`home/.zshrc`) that special-cases `s`/`status` to do the `cd` — a subprocess can't change its parent shell's directory — and forwards every other subcommand straight through to `maurice`.

### Claude plugin

`plugin/skills` and `plugin/agents` are symlinks to `home/.config/skills` and `home/.config/agents`. The `.system/` directory inside skills is local-only and excluded from the published bundle. `maurice cowork` uses `rsync -L` to dereference symlinks into a self-contained zip as `dist/morris-frank.plugin`.

### Skills

Each skill lives in `home/.config/skills/<name>/SKILL.md`. To add a skill, create that directory and file; `maurice cowork` / `maurice claude` will pick it up automatically.

## Imported Claude Cowork project instructions

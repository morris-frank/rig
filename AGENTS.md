# AGENTS.md

This repository is a managed home tree. Treat `home/` as the source of truth for files that will be linked into the real home directory, and treat `home/.local/bin/maurice.sh` as the primary entrypoint for bootstrap, link management, and repo health checks.

## Scope

- This root file applies to the whole checkout.
- If a deeper `AGENTS.md` is added later, the nearest one takes precedence for that subtree.
- Keep root guidance thin. Put tool- or subtree-specific rules next to the code that needs them.

## Repo Shape

- `home/` contains the managed files and scripts that get linked into the user environment.
- `home/.local/bin/` is the main automation area. Shared shell and UI helpers already live there; reuse them instead of adding parallel plumbing.
- `backups/` contains generated snapshots and recovery artifacts. Do not edit these in place unless the task is explicitly about backups.
- `assets/` is for repo-owned static assets.

## Working Rules

- Prefer changing the real runtime path under `home/` rather than adding detached helper copies elsewhere.
- Preserve the single-script bootstrap model. `maurice` is both the bootstrap entrypoint and the installed tool.
- Keep repo-only skills, agents, and related workflow assets local to this checkout. Do not promote them into unrelated global locations unless the task explicitly requires that.
- When updating shell tooling, validate from the actual shell path that users run, not only with static syntax checks.
- Avoid editing generated caches such as `__pycache__/` contents. They are not source.

## Commands

- Bootstrap or refresh an install:
  - `bash home/.local/bin/maurice.sh bootstrap`
- Check managed links:
  - `bash home/.local/bin/maurice.sh doctor links`
- Apply managed links:
  - `bash home/.local/bin/maurice.sh apply`
- Run repo checks for shell scripts:
  - `pre-commit run --files <paths>`
  - `shellcheck --external-sources --severity=error home/.local/bin/*.sh`
  - `shfmt -w -i 2 -ci home/.local/bin/*.sh`

## Editing Guidance

- For shell changes, prefer existing helpers such as `home/.local/bin/.cli-common.sh` and `home/.local/bin/.cli_ui.py`.
- Keep staged-file and CLI output compact and readable; this repo prefers wrapped relative-path lists over noisy one-path-per-line dumps.
- Be careful with path resolution in bootstrapping code. This repo expects symlink-safe behavior so installed tools can still locate the repo root.
- If you touch README or bootstrap flows, keep the documented install path aligned with the actual `maurice` script behavior.

## Validation

- For bootstrap or linking changes, verify the real command path, not just individual helper functions.
- For sourced shell helpers, test from `zsh` when behavior depends on shell integration.
- When changing managed files under `home/`, sanity-check the resulting link/apply flow before closing the task.

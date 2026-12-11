<img src="icons/icon.png" align="left" width="128" hspace="16" alt="git-auto-commit icon">

<h3>git-auto-commit</h3>

<p>
  <sub>ONE NOTE PER COMMIT</sub>
  <br>
  <strong>Runs your hooks, has an LLM write a Conventional Commit message from the diff, and commits and pushes once you say so.</strong>
  <br>
  <br>
  <img src="https://img.shields.io/badge/install-brew%20HEAD-8EDE3D?style=flat-square&amp;labelColor=16211B" alt="Installs with brew from HEAD">
  <img src="https://img.shields.io/badge/needs-bun%20%C2%B7%20git%20%C2%B7%20llm-1AB172?style=flat-square&amp;labelColor=16211B" alt="Needs bun, git and llm">
</p>

<br clear="left">

- [What it does](#what-it-does)
- [Install](#install)
- [Usage](#usage)
- [Configuration](#configuration)
- [Development](#development)

## What it does

A TypeScript tool on Bun around [`llm`](https://llm.datasette.io/), built on the repo's
[tui-kit](../tui-kit/README.md) so its prompts look like every other tool's.

- **Splits the work when it is mixed.** With staged, unstaged and new files present it offers one
  commit, two, or three; each later group re-runs the tool, and the last one pushes.
- **Gates before it asks the model.** pre-commit hooks on the staged files, then the
  repo's `pre-push` hooks, or `mise run test` when no pre-push hook ran. A failing gate stops
  before anything is committed; the real push then skips the hooks it already ran.
- **Proposes, you decide**: Commit, Edit in `$VISUAL` (else `$EDITOR`), or Cancel; esc cancels too.
- **Commits where you are.** `-b` cuts a branch named from the message
  (`feat(scope): do a thing` → `feat/scope-do-a-thing`), `-pr` also opens the pull request.
- **Night commits get daytime timestamps**: a commit made between 00:30 and 07:00 is stamped onto
  a plausible earlier or next-morning time, always after its parent; one that lands in the future
  is kept local instead of pushed.

## Install

```sh
brew tap morris-frank/rig https://github.com/morris-frank/rig
brew install --HEAD morris-frank/rig/git-auto-commit
llm keys set openai          # or any llm plugin and key
```

Or in a Brewfile:

```ruby
tap "morris-frank/rig", "https://github.com/morris-frank/rig"
brew "morris-frank/rig/git-auto-commit", args: ["HEAD"]
```

Upgrade with `brew upgrade --fetch-HEAD git-auto-commit`. `llm` needs a working default model
(`llm models default`) and its key before the first run. `gh` is needed only for `-pr`.

## Usage

```sh
git-auto-commit           # gate, propose, commit, push
git-auto-commit -y        # commit the proposal without asking
git-auto-commit -n        # print the message only
git-auto-commit -b        # onto a new branch named from the message
git-auto-commit -pr       # the same, and open a pull request
git-auto-commit --no-test # keep the pre-commit hooks, skip the pre-push/test gate
git-auto-commit -f        # skip every hook and test
```

`--no-push` commits without pushing. Without a terminal nothing prompts: use `-y` or `-n`.
Menus take ↑ ↓ or a digit and enter; questions take y / n (enter is yes); esc cancels.

## Configuration

| Variable | Default | Consumed by |
|---|---|---|
| `GIT_AUTO_COMMIT_MODEL` | `llm`'s default model | the message, as `llm -m` |
| `GIT_AUTO_COMMIT_MAX_FILE_LINES` | 300 | per-file diff lines sent to `llm` |
| `GIT_AUTO_COMMIT_MAX_FILE_BYTES` | 50000 | per-file diff bytes |
| `GIT_AUTO_COMMIT_MAX_TOTAL_BYTES` | 150000 | total diff bytes |
| `GIT_AUTO_COMMIT_PUSH_BRANCH` | | the branch to push from a detached HEAD |

The repo root's `.env` is sourced (as shell, exported) before anything runs. `GIT_AUTO_COMMIT_PLAN`,
`GIT_AUTO_COMMIT_ON_BRANCH` and `GIT_AUTO_COMMIT_RUNTIME_READY` are the split chain's internal
hand-off between runs.

## Development

Needs mise; `mise install` brings bun, prek and gitleaks and installs the hook. The code is
`src/main.ts` (the flow), `src/plan.ts` (the commit split), `src/smooth.ts` (the timestamp
smoother) and `src/text.ts`; `bun test` runs `test/`, whose fixtures were recorded from the old bash
version. `mise run check` is the definition of done and what CI runs. [`AGENTS.md`](AGENTS.md) is the
working agreement.

<img src="icons/icon.png" align="left" width="128" hspace="16" alt="git-prune icon">

<h3>git-prune</h3>

<p>
  <sub>BRANCHES OUT, ONLY WHAT'S DONE</sub>
  <br>
  <strong>Cross-checks every local branch and worktree against its GitHub pull request, then prunes the merged and closed ones and asks about the rest.</strong>
  <br>
  <br>
  <a href="https://github.com/morris-frank/git-prune/actions/workflows/ci.yml">
    <img src="https://img.shields.io/github/actions/workflow/status/morris-frank/git-prune/ci.yml?style=flat-square&amp;label=CI&amp;labelColor=16211B&amp;color=1AB172" alt="CI">
  </a>
  <img src="https://img.shields.io/badge/install-brew%20HEAD-8EDE3D?style=flat-square&amp;labelColor=16211B" alt="Installs with brew from HEAD">
  <img src="https://img.shields.io/badge/needs-bash%20%C2%B7%20git%20%C2%B7%20gh%20%C2%B7%20jq-1AB172?style=flat-square&amp;labelColor=16211B" alt="Needs bash, git, gh and jq">
</p>

<br clear="left">

- [What it does](#what-it-does)
- [Install](#install)
- [Usage](#usage)
- [Development](#development)

## What it does

One bash script for the pile of branches and worktrees that agents and feature work leave behind.

- **Back to the primary branch first.** It finds the main worktree and, if it is clean, switches it
  to `origin/HEAD` (else `main`/`master`); a dirty tree gets a warning and is left alone.
- **Fetches and prunes**: `git fetch --prune`, then `git worktree prune` for stale entries.
- **Each branch is resolved against GitHub** with `gh pr list --head`. MERGED and CLOSED ones are
  deleted (worktree, then branch) without asking; OPEN ones are confirmed.
- **No pull request** falls back to "upstream gone" (deleted, the remote ref is already gone), then
  to a best guess shown with the branch's age, dirty state and a guess at which coding agent made
  it, confirmed one at a time.
- **Detached worktrees** (agent sessions left mid-flight) are removed when clean and already in the
  primary branch, asked about otherwise.
- **Locked worktrees are never removed silently**: it asks to unlock first, or leaves them.

Without `gh` it still runs, treating every branch as a best guess. It targets macOS's stock bash
3.2.

## Install

```sh
brew tap morris-frank/git-prune https://github.com/morris-frank/git-prune
brew install --HEAD morris-frank/git-prune/git-prune
```

Or in a Brewfile:

```ruby
tap "morris-frank/git-prune", "https://github.com/morris-frank/git-prune"
brew "morris-frank/git-prune/git-prune", args: ["HEAD"]
```

Upgrade with `brew upgrade --fetch-HEAD git-prune`. Run `gh auth login` once.

## Usage

```sh
git-prune              # triage and prune, asking where it is not sure
git-prune -n           # dry run: every action it would take, nothing changed
git-prune -y           # no questions: the safe cleanup, plus clean no-PR work idle 2+ days
git-prune --no-fetch   # skip the fetch
```

Without a tty it never asks and keeps anything it would have asked about.

## Development

Needs mise; `mise install` brings shellcheck, shfmt, prek and gitleaks and installs the hook.
`mise run check` is the definition of done and what CI runs. [`AGENTS.md`](AGENTS.md) is the
working agreement.

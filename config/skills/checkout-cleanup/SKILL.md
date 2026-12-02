---
name: checkout-cleanup
description: Sweep every local git checkout (~/code/**, ~/vault/team, ~/vault/private) for orphaned work, bring each primary checkout back to origin's default-branch head, prune merged branches, finished worktrees and redundant stashes, commit and push what clearly belongs, and report findings. Use for "clean up the checkouts", "look for orphaned work", "get everything back to main", "local cleanup", "prune branches and worktrees across repos". Not for refactoring code (use refactor) or a single repo's interactive prune (run `git-prune`).
---

# Checkout cleanup

Goal: every primary checkout on its default branch at origin's head, no leftover branches, worktrees or stashes, and nothing lost. Other agent sessions are usually running at the same time, so **never disturb live work**.

## 1. Survey (read-only)

Find repos with `find ~/code -maxdepth 3 -name .git \( -type d -o -type f \)` plus `~/vault/team`, `~/vault/private`. For each: `git fetch -q --prune`, then record current branch, default branch (`origin/HEAD`), dirty count, ahead/behind origin, worktrees, local branches, stashes, and `git log --branches --not --remotes`. Most repos come back clean; deep-dive only the rest.

Also check: `ps aux | grep claude` (live sessions and `--agent-id …@session-<id>` subagents), empty dirs under `~/.codex/worktrees/*`, and non-git directories sitting in `~/code/*/` (unversioned work).

## 2. Classify each leftover

**Branch** — delete only when one of these holds:
- `gh pr list --head <b> --state all` says MERGED/CLOSED **and** the local head equals the PR's `headRefOid` (or is an ancestor of it). Squash merges make `git cherry` show `+` lines, so compare to the PR head, not to main.
- No PR, but `git merge-base --is-ancestor <b> origin/main` (e.g. `worktree-agent-*`, `prNNN` checkouts).
Keep OPEN PR branches whose worktree is live; branches with open PRs but no live worktree can lose the local copy (it's on GitHub).

**Worktree** — remove when clean and its branch qualifies above. Leave it when:
- it is dirty, or committed to within the last hour or so;
- it sits in another session's scratchpad (`/private/tmp/claude-501/*/<session>/scratchpad/…`) and that session or one of its agents is alive;
- it is locked and the pid in `.git/worktrees/<name>/locked` is alive (`ps -p <pid>`). Dead pid + clean + on main → unlock and remove.

**Stash** — test against origin/main without touching the tree:
```sh
idx=$(mktemp); GIT_INDEX_FILE=$idx git read-tree origin/main
git diff s^1 s | GIT_INDEX_FILE=$idx git apply --cached -R --check   # succeeds → already on main
```
Drop when already on main, a duplicate of current dirty state, superseded (check the content landed under another commit), regenerated output, or a git-lfs autostash swapping files for pointers. Keep and report anything else.

**Dirty primary checkout** — read the diff. Own, small, obviously finished (e.g. a private vault's link fixes) → commit and push straight to main in that repo's message style. Anything else → leave and report. Never commit in third-party repos.

## 3. Act

- Clean primary checkout on a merged branch → `git switch main`. Then `git pull --ff-only` everywhere it's behind.
- `git worktree remove` before `git branch -D`. Never `--force` a dirty worktree. `git worktree remove` also deletes gitignored files silently (this is why the old `prune-worktrees.sh` hook was deleted), so first check `git status --ignored --porcelain` for anything not regenerable (`.env`, notes, data) and copy it out or leave the worktree.
- Remove empty leftover dirs (codex worktree shells, empty `*-feature` dirs). Don't delete non-git directories with content; report them.

## Known repo quirks

- **terraform `AGENTS.md` dirty** = the untracked `.claude/auto-mode.sh` switch (auto-mode on). If a pull is blocked by it: `bash .claude/auto-mode.sh off && git pull --ff-only && bash .claude/auto-mode.sh on`. Agents have historically stashed this file repeatedly, so terraform piles up identical AGENTS.md stashes; drop them once confirmed identical to the current diff.
- **mario** often has a live session in it; if the user says so, skip it entirely.
- Vault mp3/pdf stashes are usually LFS pointer autostashes.

## 4. Report

Under a dozen lines: what was fast-forwarded, counts of branches/worktrees/stashes removed, what was committed and pushed, what was deliberately left (and why: live session, open PR, owner decision), and any interesting findings — unversioned work, customer data outside its home, recurring causes of litter.

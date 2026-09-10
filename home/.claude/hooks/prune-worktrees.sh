#!/usr/bin/env bash
# Remove local worktrees whose work is safely captured upstream.
# A worktree is disposable when it is clean, unlocked, not the one we're
# standing in, and its branch is either merged into origin/main or has a PR
# on GitHub. Anything else is left alone.
set -uo pipefail

repo_root=$(git rev-parse --path-format=absolute --git-common-dir 2>/dev/null) || exit 0
repo_root=${repo_root%/.git}
cd "$repo_root" || exit 0

log="$repo_root/.claude/worktree-prune.log"
here=$(pwd -P)
export GIT_TERMINAL_PROMPT=0
git fetch -q origin main >/dev/null 2>&1

git worktree list --porcelain | awk '/^worktree /{p=$2; l=0} /^locked/{l=1} /^$/{if(p && !l) print p; p=""}' | while read -r wt; do
  [ "$wt" = "$repo_root" ] && continue
  [ "$wt" = "$here" ] && continue
  [ -d "$wt" ] || continue

  # Uncommitted work is never disposable.
  [ -n "$(git -C "$wt" status --porcelain 2>/dev/null)" ] && continue

  branch=$(git -C "$wt" symbolic-ref --quiet --short HEAD 2>/dev/null) || continue

  reason=""
  if git merge-base --is-ancestor "$branch" origin/main 2>/dev/null; then
    reason="merged into origin/main"
  elif [ -n "$(gh pr list --head "$branch" --state all --limit 1 --json number -q '.[].number' 2>/dev/null)" ]; then
    # A PR existing is not proof the work is on the server: commits made
    # after the last push would go with `git branch -D`, and status
    # --porcelain above only sees uncommitted changes, not unpushed ones.
    # Require the tip to be reachable from the pushed branch. A missing or
    # stale origin ref just fails the check, which errs toward keeping.
    git fetch -q origin "refs/heads/$branch:refs/remotes/origin/$branch" 2>/dev/null
    if git merge-base --is-ancestor "$branch" "origin/$branch" 2>/dev/null; then
      reason="has a PR on GitHub, nothing unpushed"
    fi
  fi
  [ -z "$reason" ] && continue

  if git worktree remove "$wt" >>"$log" 2>&1; then
    git branch -D "$branch" >>"$log" 2>&1
    echo "pruned $wt ($branch) — $reason" >>"$log"
  fi
done

git worktree prune >/dev/null 2>&1
exit 0

# Working agreement

1. **Linear, on the kit.** `src/main.ts` (flow) and `src/lib.ts` (pure helpers) are TypeScript on
   Bun, built on `tools/tui-kit`: output through `say.*`/`paint`, questions through `ask.*`, flags
   through `cli()`. No full screen; stdout stays empty.
2. **Never lose work silently.** Only merged/closed PRs, gone upstreams and clean, already-merged
   detached worktrees go without asking; locked worktrees always ask; worktrees in use (a mario
   fence, a process's cwd) are never removed; without a tty nothing that would be asked about is
   touched; `-n` changes nothing.
3. **Output lines are an interface.** The wording of every line is what the bash version printed;
   change it on purpose, not in passing.
4. **The formula is HEAD-only.** Don't add release tarballs or a version bump workflow unless asked.

Done means `mise run check` is green (typecheck, `bun test`, hooks, gitleaks). Tests run the tool
on throwaway repos only, with a fake `gh` first on PATH; never run it for real against a repo you
care about while developing. Commit straight to `main` with Conventional Commits.

## Shipping

A change is done when it is installed, not when the files are edited. Unless the user says
otherwise, carry every change through without asking again: `mise run check`, commit to
`main`, push (the formula is HEAD-only, so the push is the release), then update the local
install with `brew upgrade --fetch-HEAD git-prune`. Force-pushes and history rewrites still need
explicit confirmation.

# Working agreement

1. **One file is the tool.** `git-auto-commit.sh` stays a single standalone bash script with no
   sourced helpers; the formula installs it as `git-auto-commit`.
2. **Gates run before the model.** Hooks and tests fail before any diff is sent to `llm`.
3. **No model or provider in the code.** `llm`'s default, or `GIT_AUTO_COMMIT_MODEL`.
4. **The formula is HEAD-only.** Don't add release tarballs or a version bump workflow unless asked.

Done means `mise run check` is green (shfmt, shellcheck, gitleaks) and `./git-auto-commit.sh -n`
prints a message for a staged change. Commit straight to `main` with Conventional Commits.

## Shipping

A change is done when it is installed, not when the files are edited. Unless the user says
otherwise, carry every change through without asking again: `mise run check`, commit to
`main`, push (the formula is HEAD-only, so the push is the release), then update the local
install with `brew upgrade --fetch-HEAD git-auto-commit`. Force-pushes and history rewrites still need
explicit confirmation.

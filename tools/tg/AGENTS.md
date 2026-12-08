# Working agreement

1. **One file is the tool.** `tg` stays a single standalone bash script with no
   sourced helpers, so the formula installs exactly one file.
2. **Plain text unless asked.** Formatting is opt-in; never make a parse mode the default.
3. **Never print or pass the token on argv.** It reaches curl through a config on stdin.
4. **The formula is HEAD-only.** Don't add release tarballs or a version bump workflow unless asked.

Done means `mise run check` is green (shfmt, shellcheck, gitleaks) and `./tg -n test`
prints a dry run. Commit straight to `main` with Conventional Commits.

## Shipping

A change is done when it is installed, not when the files are edited. Unless the user says
otherwise, carry every change through without asking again: `mise run check`, commit to
`main`, push (the formula is HEAD-only, so the push is the release), then update the local
install with `brew upgrade --fetch-HEAD tg`. Force-pushes and history rewrites still need
explicit confirmation.

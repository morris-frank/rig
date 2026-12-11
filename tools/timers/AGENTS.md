# Working agreement

1. **The kit is the look.** `src/` is TypeScript on Bun on `tools/tui-kit` (read its README: CLI
   contract, key table, `PickerApp`); no UI of its own beyond what the kit lacks. `--rows` and
   `--preview` keep the old script's bytes (`src/py.ts` ports the Python behaviour they relied on).
2. **Only the user's own jobs.** Never list, edit or unload vendor agents or system daemons.
3. **Nothing personal in the code.** Paths and label prefixes come from the environment
   (`TIMERS_AGENTS_DIR`, `TIMERS_LABEL_PREFIX`).
4. **The formula is HEAD-only.** Don't add release tarballs or a version bump workflow unless asked.

Done means `mise run check` is green (tsc, `bun test`, gitleaks, `--help` runs) and new pure
logic has a test. Tests and manual runs never touch real jobs: point `HOME` (and
`TIMERS_AGENTS_DIR`) at a temp dir and put fake `launchctl`/`crontab`/`llm` first on `PATH`. Commit straight to `main` with Conventional Commits.

## Shipping

A change is done when it is installed, not when the files are edited. Unless the user says
otherwise, carry every change through without asking again: `mise run check`, commit to
`main`, push (the formula is HEAD-only, so the push is the release), then update the local
install with `brew upgrade --fetch-HEAD timers`. Force-pushes and history rewrites still need
explicit confirmation.

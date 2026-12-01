# Working agreement

1. **One file is the tool.** `timers.py` stays a single PEP 723 script on the standard library;
   the formula installs it as `timers`.
2. **Only the user's own jobs.** Never list, edit or unload vendor agents or system daemons.
3. **Nothing personal in the code.** Paths and label prefixes come from the environment
   (`TIMERS_AGENTS_DIR`, `TIMERS_LABEL_PREFIX`).
4. **The formula is HEAD-only.** Don't add release tarballs or a version bump workflow unless asked.

Done means `mise run check` is green (ruff, the `tests/` unittests, gitleaks, `--help` runs) and
new pure logic has a test. Commit straight to `main` with Conventional Commits.

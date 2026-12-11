# Working agreement

1. **TypeScript on Bun, on the repo's tui-kit.** `src/main.ts` is the entry point; prompts are
   `ask.*`, output `say.*`, per the kit's CLI contract (`../tui-kit/README.md`). The formula installs
   the kit and this package and wraps `bun --no-env-file src/main.ts` as `git-auto-commit`.
2. **Gates run before the model.** Hooks and tests fail before any diff is sent to `llm`.
3. **No model or provider in the code.** `llm`'s default, or `GIT_AUTO_COMMIT_MODEL`.
4. **Pure parts stay pure and tested.** The plan builder (`src/plan.ts`) and the timestamp smoother
   (`src/smooth.ts`) take everything as arguments; `test/fixtures` hold the bash version's answers.
5. **The formula is HEAD-only.** Don't add release tarballs or a version bump workflow unless asked.

Done means `mise run check` is green (typecheck, `bun test`, gitleaks) and
`bun src/main.ts -n` prints a message for a staged change. Commit straight to `main` with
Conventional Commits.

## Shipping

A change is done when it is installed, not when the files are edited. Unless the user says
otherwise, carry every change through without asking again: `mise run check`, commit to
`main`, push (the formula is HEAD-only, so the push is the release), then update the local
install with `brew upgrade --fetch-HEAD git-auto-commit`. Force-pushes and history rewrites still need
explicit confirmation.

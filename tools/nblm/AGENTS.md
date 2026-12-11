# Working agreement

1. **TypeScript on Bun, on the shared kit.** The screen is a `tui-kit` `PickerApp`; anything the
   kit lacks is proposed to the kit, not grown here. No runtime dependency beyond `tui-kit`. Files
   on disk (`index.json`, `notebook.json`, `limits.json`, `publish.json`) keep the byte format of the
   former Python version, through `src/py.ts`.
2. **Read-only on remote notebooks.** Create, sync and download; never delete or edit one, except the notebook a create just made
   when its audio hits the daily limit (the retry on the next account would duplicate it).
3. **Accounts are per person.** No email, project number, bucket or Zotero group in the code;
   they live in the config `--setup` writes.
4. **The formula is HEAD-only.** Don't add release tarballs or a version bump workflow unless asked.

Done means `mise run check` is green (hooks, `tsc`, `bun test`, gitleaks, `--help` runs) and new pure logic has a test. Commit straight to `main`
with Conventional Commits.

## Shipping

A change is done when it is installed, not when the files are edited. Unless the user says
otherwise, carry every change through without asking again: `mise run check`, commit to
`main`, push (the formula is HEAD-only, so the push is the release), then update the local
install with `brew upgrade --fetch-HEAD nblm`. Force-pushes and history rewrites still need
explicit confirmation.

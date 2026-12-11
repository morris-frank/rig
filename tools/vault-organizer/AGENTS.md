# vault-organizer

1. The agent receives only the catalog the user shares. Use synthetic data for development and tests.
2. Keep the plan declarative. Bulk edits cover names and personal folders. Username and URL changes require individual local approval.
3. Edit existing personal items by ID through the Bitwarden CLI. Preserve every field outside the approved change.

`src/main.ts` is the CLI (TypeScript on Bun, built on `tools/tui-kit`; read its README for the
shared conventions). `src/organizer.ts` holds the catalog, plan and apply logic behind one `io`
seam (bw, questions, stdout) that `test/` swaps for a fake bw and scripted answers. `test/` covers
the privacy and edit boundaries; never point a test or a manual run at a real vault: put a stub
`bw` first on `PATH` instead.

It is a linear tool on purpose, not a full-screen one: the comparison tables are printed into the
scrollback and every question (`ask.*`, plus the local `checklist` for duplicate copies) is drawn
under them, so what you decide on stays visible and each answer stays in the transcript.

Printed output is byte-identical to the Python version it replaced: `pyjson.ts` reproduces
`json.dumps(ensure_ascii=True)` and a duplicate-key-refusing reader, `text.ts` reproduces
`textwrap.wrap` and the table layout, `url.ts` the parts of `urllib.parse.urlsplit` in use. Keep
them that way; the catalog and labels depend on it.

Install development tools with `mise install` and run the CI gate with `mise run check`.

The formula is HEAD-only. Don't add release tarballs or a version bump workflow unless asked.

## Shipping

A change is done when it is installed, not when the files are edited. Unless the user says
otherwise, carry every change through without asking again: `mise run check`, commit to
`main`, push (the formula is HEAD-only, so the push is the release), then update the local
install with `brew upgrade --fetch-HEAD vault-organizer`. Force-pushes and history rewrites still need
explicit confirmation.

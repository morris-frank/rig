# Working agreement

1. **`ReadItem` stays the only permission.** No Graph, no sign-in, no backend: the add-in's
   promise is that the mail never leaves the client. A feature that needs more is a new decision.
2. **Conversion is pure.** `src/markdown.js` takes plain fields and returns a string, with no Office
   globals, so it is tested under `node --test`. Office calls live only in `src/taskpane.js`.
3. **The manifest is a template.** URLs in `src/manifest.xml` are `__BASE__`; `scripts/build.mjs`
   stamps `ADDIN_BASE_URL`. Keep the `<Id>` fixed: a new one installs as a different add-in.
4. **Icons come from the maurice-design `icons.py`** (`outlook-markdown`); the sized PNGs the
   manifest needs are resized from `icons/icon.png`.

Done means `mise run check` is green and a changed conversion has its case in
`test/markdown.test.js`. Commit straight to `main` with Conventional Commits, then
`mise run publish` so the hosted add-in matches `main`. Outlook caches the manifest: bump
`<Version>` when the manifest itself changes.

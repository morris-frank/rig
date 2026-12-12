# Working agreement

1. **The script is the tool; the screen is its front.** `sync`, `tag` and `report` stay one standalone
   bash script (curl, jq, and `llm` for `tag`). A bare `asn` on a terminal execs the screen in `tui/`
   (Bun + OpenTUI, built on the rig workspace's `tui-kit`, compiled into `libexec` by the formula),
   which reads the same files, mirrors `report`'s numbers in `tui/src/model.ts`, and syncs by
   calling the script back (`ASN_BIN`). A change to the report's arithmetic is made in both.
6. **One writer at a time.** `sync`, `tag` and the screen's retag take the `$DATA/.lock` directory
   (holder's pid inside; a dead holder is taken over; busy exits 75). Rewrites go through a temp
   file and a rename, since the screen may be reading.
2. **Never print or pass the API key on argv.** It reaches curl through a config on stdin.
3. **Stored transactions are merged, never rewritten from scratch.** Banks only serve limited
   history, so a transaction the API no longer returns must be kept.
4. **Nothing identifying leaves the machine.** `tag` sends only the scrubbed per-counterparty
   rows: no IBANs, references, ids, private names or exact amounts and dates. Any new field
   in the payload must go through `scrub` or be coarsened first; check with `asn tag -n`.
5. **No data in the repo.** Synced files, overrides and the name map live in
   `~/.local/share/asn`, mode 700. Never put real names or numbers in code, docs or tests.

Done means `mise run check` is green (shfmt, shellcheck, gitleaks), `bun run check` at the rig root
and `bun test` in `tui/` pass (synthetic data only), and `asn tag -n` shows no names or numbers. Commit straight to `main` with Conventional Commits.

# Working agreement

1. **One file is the tool.** `asn` stays a single standalone bash script (curl, jq, and `llm` for `tag`).
2. **Never print or pass the API key on argv.** It reaches curl through a config on stdin.
3. **Stored transactions are merged, never rewritten from scratch.** Banks only serve limited
   history, so a transaction the API no longer returns must be kept.
4. **Nothing identifying leaves the machine.** `tag` sends only the scrubbed per-counterparty
   rows: no IBANs, references, ids, private names or exact amounts and dates. Any new field
   in the payload must go through `scrub` or be coarsened first; check with `asn tag -n`.
5. **No data in the repo.** Synced files, overrides and the name map live in
   `~/.local/share/asn`, mode 700. Never put real names or numbers in code, docs or tests.

Done means `mise run check` is green (shfmt, shellcheck, gitleaks) and `asn tag -n` shows no
names or numbers. Commit straight to `main` with Conventional Commits.

# Lens: duplication

Find logic implemented more than once. Look especially at:

- parsing and formatting (time, durations, IDs, markdown, frontmatter, JSON
  shapes), rendering of the same data in several surfaces;
- HTTP and API client wrappers, retry and auth handling;
- file and object-store access, locking, atomic writes;
- configuration and environment loading;
- several entry points (binaries, apps, services): wiring, flags, startup,
  error mapping repeated rather than shared;
- test setup and fixtures copied between packages;
- main-language code that duplicates behaviour in `scripts/` (or another
  language in the repo), or the reverse.

For each cluster, list every copy with `path:line`, say how they differ, and
name the one canonical home. Distinguish true duplication (same intent, would
change together) from coincidental similarity (would diverge): only the first
is a finding. Estimate lines removed by consolidating.

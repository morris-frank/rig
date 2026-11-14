# Lens: reach (access to capabilities and functions)

For each capability module (bounded context, feature package or app; not the
shared technical layer, UI surfaces or generated code), establish from the import graph in `inventory.md` and from code:

- which entry points and surfaces reach it, and through which API;
- exported functions, types and ports with no caller outside their own
  package (and outside tests). Test-only callers count as no callers;
- capabilities reached by no surface at all;
- surfaces or roots reaching around a context's `app` API into its
  `domain` or `adapter`;
- ports (interfaces) with exactly one implementation and no test double that
  needs them, i.e. hypothetical seams;
- contexts that are mostly re-exports or pass-throughs of another.

Use the language's listing tools, `git grep -n` and the deadcode section of `inventory.md`.
For every "unreachable" claim, show the grep you ran. Rank by lines freed.

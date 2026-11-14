# Lens: dead and speculative code

Start from the deadcode section and the git activity columns of
`inventory.md`, then go beyond them:

- unreachable functions (verify each: deadcode misses reflection,
  `go:linkname`, templates and code reached only from tests);
- whole packages with low activity and few importers;
- configuration keys, flags, env vars and feature switches that nothing
  sets, or that only ever take one value;
- code paths for states the system cannot reach, and recovery paths for
  failures that cannot happen in this deployment;
- compatibility shims, migrations and fallbacks for formats or versions that
  are no longer produced;
- extension points, registries and plugin mechanisms with one entry;
- TODO-shaped scaffolding: types and stubs for features never finished.

For each item: the evidence that it is dead, what you checked to rule out
external callers (schedules, deploy scripts, other repos it might serve), and
the lines freed. Package-level deletions first.

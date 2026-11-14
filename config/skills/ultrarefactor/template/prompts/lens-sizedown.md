# Lens: the size-down map

Take the whole repository. Suppose it must shrink to about half its current
production and test code within a few weeks, while keeping everything
`usage.md` lists as used or must-keep.

1. **Core.** Name the few capabilities that are the reason the repository
   exists, with the packages that implement them. Justify each from code and
   `usage.md`, not from names.
2. **Keep / simplify / defer / delete.** Classify every top-level package
   (entry points, capability modules, shared layer, surfaces, scripts)
   into one of the four. Use the line counts in `inventory.md` to
   show the total freed per class.
3. **Shape after.** Sketch the repository after the cut: which binaries,
   contexts and surfaces remain, and what each owns. Say whether every
   entry point is still justified.
4. **Order.** Sequence the cuts safest first: pure deletions, then local
   simplifications, then merges, then feature removals. Mark the cuts that
   need the operator's decision.

Be aggressive and explicit about uncertainty. A package you could not judge
goes in "defer" with what you would need to know.

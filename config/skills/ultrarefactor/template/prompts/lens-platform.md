# Lens: platform sprawl

Find the shared technical layer (utility, platform, common, lib, shared
packages or modules; `repo.md` may name it). Judge each package:

- **importers**: how many, from which contexts and roots (use the import
  graph in `inventory.md`);
- **depth**: does its interface hide much, or is it a thin wrapper over the
  standard library or one dependency? A package of under ~100 lines with one
  or two importers is a candidate to inline;
- **overlap**: packages that do neighbouring jobs and could be one (for
  example several small file, path, hash or ID helpers);
- **canonical replacement**: where the standard library or an existing
  dependency already does the job;
- **UI kits and design systems**: how much of the rendering layer (terminal
  theme, component library, styles) is used by surfaces that still exist;
  which components and layouts have no caller.

Give each package a verdict: keep, merge into X, inline into its callers,
replace with Y, or delete. Rank by lines freed and by how many concepts a new
reader no longer has to learn.

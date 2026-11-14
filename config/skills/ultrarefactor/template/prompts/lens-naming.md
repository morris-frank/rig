# Lens: naming and vocabulary

Map the vocabulary of the codebase: package names, command names, core type
names, flag names, file and directory names, user-facing strings.

Report:

- one concept under several names (for example a "task", "job", "run",
  "lane" or "launch" that mean the same thing), with every location;
- one name used for different concepts;
- names that no longer match what the code does (renamed behaviour, stale
  terms from removed features);
- package names that describe a mechanism instead of a capability, or that
  are miscellany in disguise;
- themed names (characters, places) where a reader cannot tell the role
  without opening the code, and whether the theme costs or helps.

Do not propose cosmetic renames. Propose a rename only when it would merge
duplicates, remove confusion that has already caused divergent code, or
reveal that two packages are one. For each, give the target name and the
blast radius (files, exported identifiers, commands, persisted formats).
Persisted formats and command names visible to users are expensive: say so.

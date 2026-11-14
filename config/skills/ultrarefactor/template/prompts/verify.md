# Verify one cut candidate

Below is one candidate from a refactor review of this repository. Other
reviewers proposed it; your job is to try to prove it wrong. Assume it is
wrong until the code says otherwise.

Check, and show the commands you ran:

- every caller of the code it would remove: `git grep` for each exported
  identifier, command name, route, flag, env var and file path, including
  tests, `scripts/`, task runners, deploy scripts, service units, CI and docs;
- reflection, templates, embeds, dynamic imports, generated code and string-built names
  that a grep for the identifier would miss;
- persisted formats or external contracts that would break (files on disk,
  object-store keys, HTTP clients in other repos, users typing a command);
- whether `usage.md` lists it as used or must-keep;
- whether the line estimate holds (`wc -l` on the real paths).

Ignore the brief's report sections; your final message is a short account of
what you checked, then a fenced block tagged `json` with exactly one object:

```json
{"id": "<candidate id>",
 "verdict": "confirmed | partial | refuted",
 "evidence": ["..."],
 "breaks": ["what would break, or empty"],
 "safe_loc_removed": 0,
 "note": "one sentence"}
```

Candidate:

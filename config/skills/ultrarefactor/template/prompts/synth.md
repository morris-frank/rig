# Synthesis

Attached are independent lens reports on the same repository, from different
models, plus `repo.md`, `inventory.md` and `usage.md`. Their file names are
`<lens>--<model>.md`. You may read the repository to settle disagreements.

Ignore the output contract's "Findings/Keep" shape for your own report;
produce this instead:

1. `## Agreement`: findings that several reports reached independently,
   especially across different models or lenses. Independent agreement is
   the strongest signal you have; say how many reports and which.
2. `## Conflicts`: where reports contradict each other (one deletes what
   another keeps). Settle each from the code if you can, citing it; otherwise
   leave it for the operator.
3. `## Single-source claims`: plausible findings only one report made.
   Spot-check the highest-value ones in the code.
4. `## Rejected`: findings you checked and found wrong, with why. Watch for
   "unused" claims that ignored test, reflection, schedule or deploy callers,
   and for proposals that delete `usage.md` must-keep items.
5. `## Cut plan`: merged, de-duplicated candidates in order, safest first
   (deletions, simplifications, merges, feature removals), with lines freed
   per step and a running total against the inventory's size.
6. `## Decisions for the operator`: the questions only a person can answer.

End with a fenced block tagged `jsonl`: one JSON object per line per cut-plan
candidate, using the finding schema from the brief plus
`"sources": ["<lens>--<model>", ...]` and `"agreement": <count>`. Give each a
unique `id` (kebab-case, filename-safe). Do not include rejected findings.

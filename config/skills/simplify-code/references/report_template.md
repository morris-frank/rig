# Report template

Use these section headings verbatim. Drop sections that have nothing to say (note their omission in the executive summary). Order tables most-impactful first within each section.

## Executive summary

- Estimated removable complexity (rough: lines, files, features, or %)
- Highest-leverage simplifications (3–5 bullets)
- Main risks (what could break, what is unclear)
- Coverage caveat (what you read vs. did not read), if partial

## Recommended deletions

| file/path | code/feature | why removable | confidence | expected impact |
|---|---|---|---|---|

## Consolidation opportunities

| duplicated concern | current locations | proposed canonical home | expected reduction |
|---|---|---|---|

## Features to simplify or drop

| feature | apparent value | complexity cost | recommendation | rationale |
|---|---|---|---|---|

Recommendation is one of: **keep / simplify / defer / delete**.

## Test suite tightening

| test file | issue | recommendation | risk of removal |
|---|---|---|---|

## Replace bespoke with canonical

| local implementation | canonical alternative | migration effort | risk |
|---|---|---|---|

## Proposed change plan

Numbered, ordered safest to riskiest:

1. Pure deletions
2. Local simplifications
3. Consolidation
4. Dependency / framework replacements
5. Feature removals

For each step: what changes, in what order, and what verifies it didn't break anything.

## Concrete patches

For high-confidence items, exact diffs or patches. Group by file. Keep them small and reviewable.

For medium/low-confidence items, state the evidence needed before changing — e.g. "confirm no external callers via `rg 'parseLegacyDate'`", "ask whether the `--export-xml` flag is still used by ops", "check trial DB for any rows produced by this code path in the last 90 days".

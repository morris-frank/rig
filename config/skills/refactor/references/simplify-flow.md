# Simplify flow

A reviewer's rubric for reducing code volume, repetition, incidental complexity, and maintenance burden. The output is a structured report with concrete deletions, consolidations, and replacements — not vague advice. Grounded in the lens in `SKILL.md`; the **deletion test** is the workhorse here.

## What this flow optimises for

Smaller, clearer, more canonical code. Not feature completeness. Not theoretical generality. Not maximal defensiveness.

Bias toward deletion, consolidation, and replacement with canonical patterns. Local cleverness loses to standard library / framework convention nearly every time.

Treat the repo's operating context as load-bearing: internal tooling earns fail-fast simplicity; public/high-risk systems earn the edge-case handling they actually need. Do not preserve expensive defensive code on the off chance.

## Full report vs. lighter pass

**Full structured report** (see [simplify-report-template.md](simplify-report-template.md)) — when the user asks for a review of a repo, a package, a directory, or a large chunk of code. This is the default.

**Lighter pass** — when the user scopes it narrowly ("just look at `auth/`", "review this file", "what to delete in the test suite"). Same rubric and dimensions, but skip sections with nothing to say. A narrow ask still benefits from the deletions / consolidations / patches tables; it usually does not need the full change plan. (For a single file where the ask is "find every structural problem" rather than "what can we cut", prefer the **Inspect** flow instead.)

Either way: be specific about confidence and uncertainty.

## How to run it

### 1. Get oriented

Before recommending anything, build a model of the repo:

- Read the top-level structure, package manifests, entry points, and any `README` / `ARCHITECTURE` / `ADR` / `CONTEXT.md` docs.
- Identify the core product surface: what does this codebase actually do for its users? Everything else is a candidate for scrutiny.
- Identify the runtime context: internal tool, library, public service, agent, CLI, batch job. This sets the bar for defensive code.
- Note language, framework, and major dependencies — replacements should target *their* canonical patterns, not generic ones.

If the repo is too large to read fully, sample: entry points + the largest files + anything the user flagged. Be explicit in the report about what you read and what you did not.

### 2. Walk the seven review dimensions

For each dimension, look for specific instances, not impressions.

1. **Dead or unused code.** Unused functions, modules, components, routes, scripts, config, types, fixtures, mocks, tests. Code reachable only through obsolete or speculative flows. Prefer deletion unless there is evidence of active use.

2. **Repetition and overlap.** Duplicated validation, parsing, formatting, API wrappers, state handling, schemas, test setup, domain mapping. Propose one canonical home per concern. Do not introduce a broad abstraction unless at least three concrete call sites justify it — two is a coincidence, one is noise.

3. **Complexity vs. value.** Features that cost substantial code, state, config, tests, or ops complexity but appear marginal to the repo's core purpose. Classify each as **keep / simplify / defer / delete** based on apparent usage, product centrality, risk, and maintenance cost.

4. **Over-engineering.** Excessive interfaces, generic abstractions, adapters, factories, registries, DI containers, configuration layers, type gymnastics. Prefer direct code where the variability is hypothetical. Remove speculative extension points. (Lens check: an adapter with only one implementation is a *hypothetical seam* — collapse it.)

5. **Non-canonical implementation.** Local reimplementations of behaviour normally handled by the language, runtime, framework, or a stable major dependency. Common offenders: validation, date parsing, env loading, logging, retries, schema parsing, auth guards, CLI parsing, test utilities.

6. **Tests.** Flag tests that assert trivial implementation details, duplicate framework/library guarantees, are mostly fixture/setup noise, test mocks rather than behaviour, or cover deleted/low-value features. Keep tests that protect domain invariants, critical regressions, data transformations, permissions, persistence boundaries, or externally visible behaviour.

7. **Defensive edge cases.** Edge-case handling that materially inflates complexity. Keep only if the edge case is realistic for this repo's actual operating context. For internal tooling, prefer fail-fast errors over elaborate recovery paths unless recovery is product-critical.

Cross-cutting: **verbosity.** Wherever code can be made idiomatic, framework-native, or declarative, prefer that. Reduce boilerplate, wrapper layers, manual plumbing, redundant comments, noisy types. Clarity beats terseness — but most "verbose for clarity" code is verbose for habit.

### 3. Apply the constraints (hard)

- Do not remove core functionality.
- Do not change public APIs unless the simplification benefit is high and clearly explained.
- Do not propose large architectural rewrites unless local simplification cannot solve the problem. (When a shallow-module problem *does* need restructuring rather than deletion, hand off to the **Deepen** flow.)
- Do not optimise for theoretical completeness.
- Do not preserve functionality merely because it exists.

When in doubt about whether something is core, say so and let the user decide.

### 4. Produce the output

Use [simplify-report-template.md](simplify-report-template.md) for full reviews. Order the change plan safest → riskiest:

1. Pure deletions
2. Local simplifications
3. Consolidation
4. Dependency / framework replacements
5. Feature removals

For high-confidence items, propose concrete patches or diffs. For medium/low-confidence items, state what evidence is needed before changing — usage data, a question for the team, a grep of internal call sites, etc.

## Confidence and tone

Be aggressive about simplification, explicit about uncertainty. Every recommendation gets a confidence level (high / medium / low) and a one-line rationale. A long report full of "consider possibly investigating" is not useful; neither is a short report full of false certainty.

Favour maintainability, domain clarity, and operational fit over maximal generality.

## Environment notes

**Claude Code (repo on disk).** Read files directly. Use `grep` / `rg` to verify usage before recommending deletion. For high-confidence patches, write the diff. Do not apply changes unless the user asks — the deliverable is the review.

**Claude.ai / Cowork (uploaded zip, pasted files, or paths under `/mnt/user-data/uploads/`).** Read what's available; if the upload is a zip, extract it to a working directory. State explicitly what you could and could not see — a partial upload limits the dead-code analysis in particular, since you cannot grep for callers you don't have.

In either environment, if the codebase is too large to read fully, sample deliberately (entry points, largest files, anything flagged) and be transparent about coverage in the executive summary.

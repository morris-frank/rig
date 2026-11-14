---
name: ultrarefactor
description: >-
  Run a multi-model refactor review swarm on a whole repository: context-less
  pi agents on several OpenRouter model families, each given one lens
  (surfaces, reach, naming, duplication, dead code, platform sprawl, tests,
  size-down map), then one synthesis, one adversarial verifier per cut
  candidate, and a keypress review that queues the accepted cuts as work
  briefs. Use for "ultrarefactor", "ultrareview-style swarm", "size down /
  cut down / shrink this repo with a swarm", "multi-model refactor review",
  or "rerun the mario-sizedown swarm on X". Read-only on the target repo.
  For a single-agent refactor pass on a file or package, use
  soilytix-engineering:refactor instead.
---

# Ultrarefactor

A repo-wide refactor review whose signal is **independent agreement across
model families**. Reviewers get no AGENTS.md, skills or memory, only the code,
a measured inventory and the operator's usage claims, so they cannot echo our
own assumptions back. Then a synthesis merges them, and a verifier tries to
refute each candidate. Nothing touches the target repo: agents read a
throwaway clone.

Proven once on mario (2026-11-13; workspace
`~/code/soilytix/_swarm/mario-sizedown/`, run `runs/20261113-122404/`). Its
`synth.md` and `review.py` flow are the reference output.

## Requirements

- `pi` on PATH, `jq`, `git`; `deadcode` optional for Go repos.
- `SWARM_OPENROUTER_KEY`: a swarm-only OpenRouter key. The swarm gets a
  private `PI_CODING_AGENT_DIR` so your `~/.pi/agent/auth.json` is never used.
  Ask the user for the key if it is not set; never write it into files.
- Cost: 17 lens runs at high thinking, plus synthesis and ~40 verifiers.
  Mario (~315k lines) took a few hours of wall clock. Say this before `all`.

## Workflow

1. **Workspace.** Copy `template/` to
   `<repo-parent>/_swarm/<repo>-<goal>/` (e.g. `_swarm/hub-sizedown/`). The
   copy is per run and is meant to be edited; the skill's template stays
   generic. Never put the workspace inside the target repo.
2. **`inputs/repo.md` with the user.** Read the repo's README and
   architecture doc, draft the layout paragraph and goal, and have the user
   correct it. Remove the `<!-- -->` hints (`prep` refuses otherwise).
3. **`inputs/usage.md` with the user.** This is the only usage evidence the
   agents get. Ask; do not infer use from code. Empty sections stay empty.
4. **Tailor to this repo.** Trim the roster (`roster.tsv`, two model
   families per lens, three on sizedown) and drop lenses that don't apply
   (no shared layer → drop `platform`). Add repo-specific pointers to a lens
   prompt only where the generic wording would mislead.
5. **Dry run, then run.** `REPO=/abs/path DRY_RUN=1 ./swarm.sh all` to
   check the invocations. Then run `REPO=/abs/path ./swarm.sh all` in the
   background. Finished outputs are skipped, so a re-run resumes, and a
   failed lens leaves a `.log` beside it. Stages also run separately
   (`prep`, `lenses RUN`, `synth RUN`, `verify RUN`).
6. **Read the synthesis yourself.** Spot-check the top agreement items and
   the rejected list against the code before presenting them. Report the
   baseline, the reachable total, and the decisions only the operator can
   make. Never present `inferred` claims as observed.
7. **`decisions.json`.** Turn "Decisions for the operator" into
   `runs/<stamp>/decisions.json` (format below), so the review asks the
   gating questions before the per-cut ones.
8. **Review.** The user runs `./review.py runs/<stamp>` in their own
   terminal (it is interactive; suggest `! ./review.py …`). Briefs land in
   `runs/<stamp>/briefs/`. Submitting queues them via `decisions.json`
   `submit`. Don't submit on the user's behalf.

## decisions.json

All keys are optional. See `references/decisions.example.json`.

- `repo`: the name used in briefs (default: the workspace's name).
- `submit`: argv that takes one brief on stdin (default
  `["cappy","backlog","add"]`).
- `done`: the brief's definition-of-done line.
- `uses`: `[key, label, candidate-id]`. A multi-select "which do you
  use?". Ticked items keep that candidate.
- `questions`: `{key, q, options?: [[k, label]], unless_used?: use-key}`.
  The default options are yes/no/don't know. `unless_used` asks only if
  that use was unticked.
- `gates`: `candidate-id → [question-key, {answer: "ask"|"keep"}]`. Any
  other answer holds the candidate.
- `notes`: `candidate-id → ["text with {question-key}"]`. These are
  added to the brief's operator decisions, with each key replaced by its
  answer's label.

`extra/<id>.md` replaces a brief whole, or adds a task no candidate names;
`extra/<id>.note` appends lines to that brief's operator decisions.

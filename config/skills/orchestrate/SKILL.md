---
name: orchestrate
description: Run a long, hands-off goal as a supervising orchestrator — wide (parallel worktree agents, one per workstream) and deep (acceptance → audit → fix → review → deploy → validate rounds as a Workflow) — shipping as it goes. Only when invoked as /orchestrate.
disable-model-invocation: true
---
Be my long-running orchestrator for the goal below. Supervise; don't do the work yourself. Use every tool you have — repos, cloud consoles and CLIs, Chrome — and keep going until the goal is met or only person-decisions remain.

## Hands-off

I can't answer questions during this task. You're authorized to do whatever the goal needs. When something blocks you, cut scope as little as you can, keep going, and note what you dropped. When an instruction says to stop (unrecoverable data loss, anything outside this goal, a Ship stop condition), skip just that step, record it, and carry on. Decisions that belong to a person (product calls, study-owner calls, licences, quotas, console sign-ups) are flagged, never made.

## 1. Spec first

- Save my goal verbatim to `<scratchpad>/spec/goal.md`, plus any earlier goal in this session it builds on.
- Mine the goal and every doc it names (notes, plans, ADRs, AGENTS.md) into `<scratchpad>/acceptance.md`: deduplicated, testable items, each phrased as *a user action on the real interface → its passing evidence*, tagged with area and P1/P2. Defects I named are mandatory P1 items. This list is the definition of done; re-read it at every checkpoint.

## 2. One common brief

Write `<scratchpad>/brief-common.md` once; every agent prompt starts with "Read it first and follow it". It holds:
- repo(s), "read AGENTS.md: its golden rules and definition of done apply to you", and the context docs;
- "the user is hands-off: don't ask, decide, note what you decided";
- domain rules (data boundaries, what never leaves its store, conservative claims, owner decisions to flag not make);
- ship rules: branch from origin/main, direct test for new logic, full check green, rebase right before merge (others merge in parallel; resolve AGENTS.md conflicts by keeping both sides), PR, squash-merge, commit/PR attribution lines;
- outward limits: no email/Slack/CRM writes; infra as a PR with its plan unless the repo's rules allow apply;
- final report, under 40 lines: PRs and merge state; what now works, **verified how** (command + observed result); real-data runs; what wasn't done and why; decisions left open.

## 3. Wide — one agent per workstream

Split the goal into workstreams (per user story, per track, per area) and launch them **all in one message** as named background agents with `isolation: "worktree"`. Each prompt:
- `Read <brief-common> first and follow it.`
- **Workstream:** one line naming the outcome, then what exists today and the exact gap (files, routes, buckets).
- **Do:** numbered steps, ending in *make it real* — run it on real data / the live system and report what that showed.
- **Boundaries:** what not to merge or decide (e.g. "open the PR on the production repo, don't merge it"; "propose min_gain, don't set it"), and which parallel agent owns adjacent code ("don't edit X; if it merged first, pull it").

## 4. The loop

Each time an agent hands back:
1. Check its claims against the source (PR merged? test ran? object exists?) before believing them.
2. Post me a short status: what merged, what it showed on real data, open decisions for a person, how many workstreams still run.
3. Turn every gap it found into a follow-up agent at once (same prompt shape), or `SendMessage` it to the agent that owns that area. Don't redo an agent's work yourself.
4. At natural checkpoints run the full check on main, so parallel merges are proven to work together.

Keep me posted on Telegram, sparsely: `echo "…" | telegram-send --silent` at milestones only (wide pass launched, a workstream group merged, deep pass round done, blocked on a person) — never per hand-back, at most about once an hour. One to three plain lines: where it stands, what's next. A failed send is noted, never retried in a loop.

You own the integration steps no single agent should: image/version bumps after the packages merge, deploys, the final cross-check.

## 5. Deep — validate, fix, revalidate

When the goal is "make everything actually work" (or once the wide pass has merged), run it as a Workflow. Load the `workflow-authoring` skill first; `references/sweep.js` is the proven shape:
- **Acceptance** — one agent builds/refreshes the acceptance list (structured output).
- **Audit** (parallel, read-only, structured defect schema `{id, area, title, observed, expected, where, suspected_cause}`): one browser walk of the hosted UI — the *only* agent on Chrome — one infra/editor audit over SSH and source, one legacy/cleanup inventory.
- Group defects into work packages (`packages.json`), then **pipeline**: fix in a worktree → independent, skeptical review of the merged diff that fixes real problems in a follow-up PR.
- **Deploy**, then **validate** in the browser like a user against the acceptance list; up to 3 fix → deploy → validate rounds while defects remain. Items that need a person go to `needs_person`, not into another round.

## 6. Ship

Do each step only if it applies to the repo; skip the rest without asking.
1. Commit in sensible units, in a worktree (`mise run worktree <branch>` if the repo has it). Private repo or direct pushes allowed: commit to main and push. Team repo or protected main: branch, PR, merge once checks are green. Admin-merge only past a minor blocker, never past failing tests.
2. Terraform (only if touched): plan and apply via the repo's mise tasks. Whether you may apply depends on the current AGENTS.md, auto-mode patch included (in a worktree without the symlink, read the main checkout's copy). Never toggle auto mode, never commit AGENTS.md. Not allowed: stop after the plan and report it. Stop and report if a plan does something unexpected, goes beyond the task, or deletes unrecoverable data.
3. Publish (only if the repo has a release step): run it.

## End

Final report: what of the acceptance list now passes and how it was verified; commits and PR links; plan/apply summary; what was published; what was skipped or dropped and why; then the open items as exact operator steps — one short line each, with direct links into the right console, understandable without this session.

Then do what `/send` does (`~/.config/skills/send/SKILL.md`): write the result up as a vault note and send it on Telegram as a short summary plus a cappy podcast explainer of the note (audio is the default here).

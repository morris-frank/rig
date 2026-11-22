// Shape of the validate → fix → review → deploy → revalidate sweep that ran the
// gxe workbench overnight (session ce9c9ad9, 2026-11-16). Fill CTX, SHIP and the
// briefs for the goal at hand; keep the structure.
export const meta = {
  name: 'orchestrate-sweep',
  description: 'Acceptance list, read-only audit, fix packages with independent review, deploy, browser validation rounds',
  phases: [
    { title: 'Acceptance' }, { title: 'Audit' }, { title: 'Fix' }, { title: 'Review' },
    { title: 'Deploy' }, { title: 'Validate' }, { title: 'Fix round' },
  ],
}

const S = args.scratch
const CTX = `Context: <repos, hosted URLs, how to reach VMs/containers, stores>. Read AGENTS.md. Goal: ${S}/spec/goal.md. Acceptance list: ${S}/acceptance.md.`
const SHIP = `Ship: own worktree, branch from origin/main, direct test for new logic, full check green, PR, wait for checks, rebase onto origin/main (keep both sides in AGENTS.md conflicts), squash-merge. Never bump deploy digests: the orchestrator does that.`
const READONLY = `This stage is READ-ONLY: no edits, commits, publishes, deletes or writes. Never paste private data values, only paths and counts.`

const DEFECTS = { type: 'object', required: ['passed', 'defects'], properties: {
  passed: { type: 'array', items: { type: 'string' } },
  defects: { type: 'array', items: { type: 'object', required: ['id', 'area', 'title', 'observed', 'expected', 'where'], properties: {
    id: { type: 'string' }, area: { type: 'string' }, title: { type: 'string' }, observed: { type: 'string' },
    expected: { type: 'string' }, where: { type: 'string' }, suspected_cause: { type: 'string' } } } },
  needs_person: { type: 'array', items: { type: 'string' } } } }

phase('Acceptance')
const acc = await agent(`${CTX}\n${READONLY}\nMine the goal and every doc it names into deduplicated, testable items: a user action on the real interface and its passing evidence; area and P1/P2 on each; defects the user named are P1. Write ${S}/acceptance.md and return it.`,
  { label: 'acceptance', phase: 'Acceptance', schema: { type: 'object', required: ['items'], properties: { items: { type: 'array', items: { type: 'object' } } } } })
const items = JSON.stringify(acc.items)

phase('Audit')
const audits = await parallel([
  () => agent(`${CTX}\n${READONLY}\nWalk the hosted UI in Chrome (load claude-in-chrome tools in one ToolSearch; new tab; no alerts). You are the only agent on the browser. Check every reachable item; reproduce user-named defects with exact URLs; read console and network errors; name the suspected cause with file:line.\nItems: ${items}`, { label: 'audit:browser', phase: 'Audit', schema: DEFECTS }),
  () => agent(`${CTX}\n${READONLY}\nAudit infra, editors and deployed versions over SSH and source against the items. Do not use the browser.\nItems: ${items}`, { label: 'audit:infra', phase: 'Audit', schema: DEFECTS }),
  () => agent(`${CTX}\n${READONLY}\nInventory legacy content the goal wants gone (repo, buckets, editor views, old runs). grep for references before calling anything dead. Keep/remove/archive per item with exact paths.`, { label: 'audit:legacy', phase: 'Audit', schema: DEFECTS }),
])

// The orchestrator groups the defects into packages between workflows, or here:
// [{ key, ids, brief }] written to ${S}/packages.json with full defect detail.
const PKGS = args.packages

const fixed = await pipeline(PKGS,
  (p) => agent(`${CTX}\nWork package ${p.key}: ${p.brief}\nDefects ${p.ids.join(', ')}, full detail under "${p.key}" in ${S}/packages.json. Fix root causes for real; a product call nobody can make now gets the conservative option, said in the PR.\n${SHIP}\nReturn PRs merged, verified how, not done and why, which images need a bump.`,
    { label: `fix:${p.key}`, phase: 'Fix', isolation: 'worktree' }),
  (r, p) => agent(`${CTX}\nReview, independently and skeptically, package ${p.key} another agent just merged. Its report: ${JSON.stringify(r)}. Read the merged diffs: each defect actually fixed, not papered over; no regressions; rules held; tests meaningful. Fix real problems in a follow-up PR.\n${SHIP}`,
    { label: `review:${p.key}`, phase: 'Review', isolation: 'worktree' }).then(rv => ({ key: p.key, fix: r, review: rv })),
)

const DEPLOY = (tag) => agent(`Deploy current main (${tag}): wait for image builds, bump the pinned versions in the infra repo per its AGENTS.md, plan, PR, merge, apply the saved plan if its rules allow. Stop and report if a plan does more than the bump. Confirm the new version is live.`, { label: `deploy:${tag}`, phase: 'Deploy' })
const VALIDATE = (round) => agent(`${CTX}\nValidation round ${round}: you are the only agent on Chrome. Walk the hosted system like a user through every acceptance item (P1 and P2), each user story and track entry point. At most one test object per create action. Record console and network errors; exact URL and suspected cause per defect; things only a person can do go to needs_person.`, { label: `validate:${round}`, phase: 'Validate', schema: DEFECTS })

phase('Deploy')
const rounds = [{ deploy: await DEPLOY('after fixes') }]
phase('Validate')
let val = await VALIDATE(1)
rounds[0].validation = val
for (let r = 2; r <= 3 && val.defects.length; r++) {
  phase('Fix round')
  const fix = await agent(`${CTX}\nFix these validated defects: ${JSON.stringify(val.defects)}. Small PRs, root causes; skip and list what needs a person.\n${SHIP}`, { label: `fix:round${r - 1}`, phase: 'Fix round', isolation: 'worktree' })
  const deploy = await DEPLOY(`round ${r}`)
  val = await VALIDATE(r)
  rounds.push({ fix, deploy, validation: val })
}
return { acceptance: acc.items, audits, fixed, rounds }

---
name: vendor-evaluation
description: "Evaluate, select, and contract with vendors and SaaS tools for Soilytix. Use when comparing alternatives, running an RFP, scoring vendors against criteria, deciding build vs buy, planning a switch, negotiating a contract, or assessing a vendor's risk — and to apply the Soilytix EU-residency / GDPR gate and sub-processor (RoPA) requirements before a vendor is engaged. Triggers on vendor evaluation, RFP, vendor selection, build vs buy, SaaS evaluation, vendor scorecard, vendor comparison, contract negotiation, vendor switch, procurement, sub-processor, data residency, renewal, or a tool not meeting expectations."
group: vendor-management
---

# Vendor Evaluation (Soilytix)

Pick the right tool or service, keep customer and personal data in the EU by default, negotiate fair terms, and avoid lock-in. Stack-agnostic on the framework; Soilytix-specific on the data-protection gate and the sub-processor register.

## Status and authority of this skill

Read this before treating anything below as a rule.

- The **Soilytix Vendor Management Policy is DRAFT v0.1 (target-state, pending review and approval)** — it is *not ratified*. Treat its residency filter, RoPA, and DPA requirements as the intended direction to design toward and to flag against, not as a settled control you can cite as already in force. Where a requirement is unresolved (e.g. the formal DPO appointment is still an open item), say so rather than implying maturity.
- The **5-phase framework and the scoring rubric are adapted from an external, non-binding template.** They are decision aids, not commitments. Adjust dimensions and weights per decision.
- Truth hierarchy when these disagree: a real Soilytix decision or GDPR/BDSG obligation outranks this draft policy, which outranks the generic framework, which outranks rubric wording. Do not fabricate certainty, certifications, or vendor maturity. Verify the current stack and any transfer basis rather than asserting from memory.

## When to use

Selecting a tool/vendor for a new need; evaluating alternatives to an incumbent; build vs buy; a renewal decision (stay or switch); running an RFP/RFI; comparing finalists; negotiating a contract; assessing vendor risk (financial, security, dependency); onboarding any vendor that will process Soilytix personal or customer data.

## When NOT to use

General cost reduction; drafting specific contract legal terms (route to legal); first-attempt at fixing performance issues with an existing vendor (try fixing before switching); a one-off agency engagement (use a lighter framework).

## Required inputs

The need and what success looks like; constraints (budget range, timeline, integration requirements); stakeholders (users, the owning function head, security/privacy, finance); existing context (what's used, what's been tried); and the compliance profile — **does this vendor touch personal data, customer data, or scientific IP?** That answer decides whether the Phase 0 gate is mandatory.

---

## Phase 0 — Data-protection & residency gate (Soilytix, mandatory when personal/customer data is involved)

This gate runs **before** scoring and can hard-stop a vendor no matter how well it scores. It reflects the draft Vendor Management Policy §4.1. A vendor that fails the gate is not engaged for personal-data processing.

Assess, in order:

1. **EU headquarter preference.** EU-headquartered vendors are preferred, all else equal.
2. **EU data residency is required by default.** Personal and customer data is held in the EU (Frankfurt / `europe-west3`). A vendor that cannot keep the data in the EU does not pass on the default path.
3. **US-based / US-controlled vendor exception.** Permitted *only* where the transfer is covered by **Standard Contractual Clauses (SCC)**, a documented **Transfer Impact Assessment (TIA)**, and reliance on the **EU–US Data Privacy Framework (DPF)** where applicable — consistent with Schrems II. The basis is recorded in the **RoPA**.
4. **No safeguards, no engagement.** If residency cannot be met and transfer safeguards cannot be established, the vendor is not engaged for personal-data processing. Score no further; document the rejection.

Reference points for calibration (verify current before relying on them): the stack was described as Clerk (EU Enterprise), Microsoft 365, Slack, Notion (EU tier), Neon Postgres (Frankfurt), Google Cloud Storage (`europe-west3`) on the EU path, with Attio (CRM) retained as a US vendor under SCC + TIA + DPF. Use these as examples of the bar, not as an approved-list you may extend without assessment.

Gate output: **PASS (EU default)**, **PASS (US, under SCC+TIA+DPF)**, or **FAIL** — plus the transfer mechanism to be recorded in the RoPA.

---

## The framework: 5 phases

Skip phases at your peril. Phase 0 above is a Soilytix precondition on top of these.

### Phase 1 — Define the need

Write a one-page brief before looking at vendors: the problem, the user/use case, what success looks like at 6 months and 2 years, the budget *range* (not just a ceiling), the timeline, and any must-have integrations or constraints. The temptation is to skip this and start demoing — then you choose what looks shiny rather than what fits.

### Phase 2 — Build vs buy

**Build when** it's core/differentiating, no vendor matches a very specific need, the economics work at your scale, you have the team to maintain it, or lock-in would be unacceptable. **Buy when** it's table stakes, the need is well served, economics favour it, the team should focus elsewhere, or the vendor's specialisation beats your generalism. Most teams over-build: buy unless there's a strong reason to build, then question even that reason. Document the rationale.

### Phase 3 — Generate the shortlist

Cast wider than feels comfortable (5–8 candidates) via internal knowledge, analyst reports, peer recommendations, reviews (G2/Capterra, with caveats), adjacent vendors already in the stack, and open-source alternatives. Narrow to **2–4 finalists** by desk research — and drop anything that clearly fails the Phase 0 gate early, so you don't invest a trial in a vendor you can't legally engage.

### Phase 4 — Score the finalists

Use the scorecard (see `references/evaluation-rubric.md`). Score each finalist 1–5 per dimension, multiply by weight, sum. Do it collaboratively; if two stakeholders score the same dimension 5 and 2, the conversation about *why* matters more than the total. The number surfaces tradeoffs — it does not make the decision.

### Phase 5 — Negotiate

Most enterprise contracts are negotiable and most aren't negotiated. Negotiable: price (multi-year, volume, prepayment, end-of-quarter timing), payment/renewal terms, onboarding and support commitments, SLAs (uptime, response, credits), termination clauses (auto-renewal, notice, data export), liability caps/indemnity (legal cares), and subprocessor/data-handling terms (security/privacy cares). Avoid: multi-year lock with no material-breach escape; auto-renewal with a short notice window (want ≥60 days); "no further negotiation" from the start; signing without legal review.

---

## Soilytix contract & compliance requirements (draft policy §4.2–§4.3)

For any vendor that passes Phase 0, the following are the target-state requirements to secure during Phase 5 and before go-live:

- **DPA under GDPR Art. 28** in place where personal data is processed, incorporating **SCC** where the vendor sits outside the EU.
- **Sub-processor register / RoPA (Notion, EU tier) updated** with: vendor, purpose, categories of data and data subjects, location of processing, transfer mechanism (if leaving the EU), DPA/SCC reference, certifications held, and review date. Kept current, reviewed at least annually.
- **Security & resilience terms documented in the contract**: information-security requirements for the vendor's access to Soilytix assets; resilience/recovery/contingency arrangements; agreed security controls and service levels the vendor maintains; NDA/confidentiality; and third-party personnel acknowledging current Soilytix security policies.
- The privacy lead **approves the transfer mechanism** (currently carried by Operations pending a formal DPO appointment — an open item; note it rather than treating the DPO role as filled).

## Ownership (draft policy §7)

- **Accountable owner of the policy:** Maurice Frank (CTO).
- **Administers onboarding, contracts, and the vendor list:** Christopher Spearpoint (Head of Strategic Ops).
- **Function heads own the vendors in their area:** Maurice Frank (engineering/infrastructure), Franziska Boewer (lab suppliers), Tim Rajakumar (scientific tooling), Julien Winkel (commercial tooling).
- **RoPA and transfer-mechanism approval:** privacy lead (Operations / Chris Spearpoint, pending formal DPO).
- **Ultimate accountability / informed:** Bruno Steinkraus (CEO).

Identify the relevant function head and the administering owner at the start of an evaluation, not after a verbal commitment.

---

## Workflow

1. **Define the need** — one-page brief (problem, success criteria, constraints, stakeholders, compliance profile).
2. **Phase 0 gate** — if the vendor will touch personal/customer data, run the residency & transfer assessment; record PASS/FAIL and the transfer basis.
3. **Build vs buy** — decide and document the rationale.
4. **Generate shortlist** — wide net, then 2–4 finalists via desk research; drop gate failures early.
5. **Demos & trials** — bring *your* use case and real (or representative) data, not the vendor's default demo. Reference calls with similar customers, ideally ones the vendor didn't hand-pick.
6. **Security & compliance review** — request SOC 2 / ISO 27001, complete the security questionnaire, verify data handling and subprocessors, and confirm DPA/SCC/TIA/DPF as needed. Start early; enterprise vendors take weeks.
7. **Score** — apply the scorecard collaboratively.
8. **Negotiate** — open on terms (not just price), be willing to walk, keep #2 warm for leverage.
9. **Plan the rollout** — onboarding owner, training, migration plan if replacing an incumbent, success criteria at 30/90/180 days, renewal calendar with the notice deadline.
10. **Document & register** — write the decision memo and **update the vendor list and RoPA**; store the scorecard, weights, and qualitative notes with the contract.

## Output filing (Soilytix vault — required)

Every deliverable this skill produces — vendor evaluation, market overview,
recommendation, or lighter service note — is written as a **Markdown note in
`eng/vendors/`**. Not chat-only, not `.docx`, not `.typ`. `eng/vendors/` is a
deliberately flat `scheme: none` folder (see [[eng/vendors/index]]): files sit at
the root and orientation comes from tags, not subfolders.

**Filename:** `YYYY-MM-DD Title.md` — date-prefixed with the *meaningful* date
(per normalize-note, not today's date), human-readable title, `.md` extension.
E.g. `2026-07-18 Datadog — observability vendor eval.md`,
`2026-07-19 Workforce IAM and IGA — market overview.md`.

**Frontmatter** must satisfy the normalize-note contract *and* the `eng/vendors`
folder card. Emit YAML in a `---` block (never inline body text):

```yaml
---
type: reference          # normalize-note: vendor research files as `reference`
tags:
  - soilytix             # base (folder card)
  - vendors              # base (folder card)
  - <kind>               # exactly ONE: vendor-eval | market-overview | recommendation | service-note
  - <area>               # one OR MORE: observability | identity | meeting-notes | cloud |
                         #   ai-research | doc-ingestion | agent-memory | coding-tools | tts
                         #   (+ data-stack layer sub-tags where relevant)
date: YYYY-MM-DD         # meaningful date; partial precision OK; leave empty if unknown — never today's date
description: "..."       # optional one-line orientation
---
```

- **Kind (exactly one):** `vendor-eval` = deep dive on one named product ·
  `market-overview` = landscape survey across players · `recommendation` =
  cross-vendor comparison that lands a pick · `service-note` = lighter single-tool screen.
- **Area (one or more):** reuse an existing area tag when one fits. **Adding a new
  area tag is a confirmed act** — surface it and get confirmation, don't invent it
  (same discipline as growing the taxonomy). In unattended/batch mode, do not invent
  a new area; use the closest existing one and flag it in the run summary.
- **Body starts at H2** (normalize-note): the title lives in the filename +
  frontmatter, not a body H1. Match the house pattern — open with a `> [!question]`
  callout carrying the vendor/scope line, the Phase 0 gate note, and the weighted
  dimensions.
- Do **not** hand-write `notion_*` sync keys — those are added by KB sync, not by
  this skill.

After writing, the note flows through the normal `file-note`/`normalize-note`
workflow; run `normalize-note` if any contract key fell back to a sentinel.

## Output format

A Soilytix vendor evaluation is delivered as a Markdown note in `eng/vendors/`
(see Output filing above) whose body includes:

- **Need brief** — problem, success criteria, constraints, compliance profile.
- **Phase 0 gate result** — PASS (EU) / PASS (US, SCC+TIA+DPF) / FAIL, with the transfer mechanism.
- **Build vs buy decision** — with rationale.
- **Shortlist** — 2–4 finalists.
- **Scorecard** — filled per finalist (from the rubric).
- **Demo/trial & reference notes** — what was learned on real data.
- **Security & compliance summary** — certifications, subprocessors, DPA/SCC status.
- **Recommendation** — which vendor and why (the number narrows; the qualitative read picks).
- **Negotiated terms** — price, SLAs, termination/notice, data-export confirmation.
- **Rollout plan** — onboarding, training, migration.
- **RoPA / vendor-list update** — the register entry to be added or amended.
- **Renewal calendar** — with the notice deadline.

A short decision memo pattern:

```
Vendor: <name>
Phase 0 gate: PASS (EU default) | PASS (US: SCC + TIA + DPF) | FAIL
Data touched: <personal / customer / scientific IP / none>
Transfer mechanism (RoPA): <EU-only | SCC+TIA+DPF ref>
Reasoning:
- <functional fit / the actual job>
- <why cost/reliability/integrations tipped it>
- <runner-up and the condition under which we'd revisit>
Owner (function head): <name>
Administering owner: Chris Spearpoint
Decision date: <date>
Next review: <date + 12 months>
Contract terms: <term length, termination notice (≥60d), data export confirmed>
RoPA updated: <yes/date>
```

---

## Failure patterns

Skipping needs definition and demoing first. Single-source decisions with no comparison. Charisma-driven decisions (the rep won't be there in year two; the product will). Vendor-curated reference calls. Glossing over security under timeline pressure. Demos on the vendor's use case, not yours. Trials on synthetic instead of real data. Negotiating only on price while ignoring SLAs and exit clauses. Auto-renewal with no notice tracking. Lock-in with no exit plan. Multi-year contracts for unproven vendors. No internal champion, so the tool sits unused. Negotiating after a verbal "yes". Comparing apples to oranges on pricing models (build a comparable cost model at your scale). **Soilytix-specific:** running a full trial before the Phase 0 gate; engaging a US vendor for personal data without SCC + TIA + DPF; and closing without updating the RoPA / vendor list.

## Reference files

- [`references/evaluation-rubric.md`](references/evaluation-rubric.md) — the weighted scoring template (1–5 criteria per dimension) with a Soilytix data-protection dimension and a worked comparison example.

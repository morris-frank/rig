# Evaluation rubric (Soilytix)

A scoring template for vendor evaluations. Adapt the dimensions, weights, and scale to fit the decision — adjust weights *before* scoring, not after (adjusting after is rationalising).

**Precondition:** run the Phase 0 data-protection & residency gate first (see `SKILL.md`). A vendor that fails the gate is not scored — residency is a hard pass/fail, not a dimension you can average away. This rubric scores only vendors that have passed the gate.

## How to score

Score each candidate 1–5 per dimension, multiply by the dimension weight, sum for a total. Numbers do not make the decision; they make differences visible. Use the totals to challenge your gut, not replace it.

The weights below are a default. The generic template omits data protection because it is stack-agnostic; for Soilytix it is a scored dimension on top of the Phase 0 gate, because a passing vendor can still be stronger or weaker on certifications, DPA readiness, subprocessors, and audit posture.

| Dimension | Default weight |
| --- | --- |
| Functional fit | 25% |
| Data protection & security | 15% |
| Total cost | 15% |
| Reliability | 15% |
| Integrations & exit | 10% |
| Operational fit | 10% |
| Vendor durability | 5% |
| Support quality | 5% |

Adjust per decision, e.g.: hosting → reliability and operational fit up; analytics/data warehouse → durability and integrations up (data lives there for years); anything touching customer or personal data → data protection & security up. Weights must sum to 100%.

### Functional fit

How well does the product do the specific job?

| Score | Meaning |
| --- | --- |
| 5 | Does the job exactly. Built for this use case. |
| 4 | Does the job with minor configuration. |
| 3 | Does the job with workarounds or extensions. |
| 2 | Partial fit. Significant gaps. |
| 1 | Wrong tool for the job. |

Method: trial the product on real (or representative) data with *your* workflow.

### Data protection & security (Soilytix)

For a vendor that already passed the Phase 0 gate, how strong is its security and data-protection posture?

| Score | Meaning |
| --- | --- |
| 5 | EU-headquartered or EU-region by default; SOC 2 *and* ISO 27001; GDPR Art. 28 DPA ready; short, disclosed subprocessor list; strong encryption and audit logs. |
| 4 | EU residency met cleanly; at least one of SOC 2 / ISO 27001; DPA available; subprocessors disclosed. |
| 3 | Residency met (EU default, or US under SCC + TIA + DPF); certifications partial or in progress; DPA available on request. |
| 2 | Residency met only via the US exception with gaps to close; thin certifications; evasive or incomplete security answers. |
| 1 | Would fail or barely passes the gate; no meaningful certifications; opaque subprocessing. *(A 1 here is usually a signal to re-check the gate.)* |

Method: request SOC 2 / ISO 27001, complete the security questionnaire, confirm the DPA / SCC / TIA / DPF basis, and list subprocessors. Evasive answers are a no.

### Total cost

Three-year total cost of ownership, including hidden fees and scaling.

| Score | Meaning |
| --- | --- |
| 5 | Cost well below alternatives. Predictable pricing. No hidden fees. |
| 4 | Competitive cost. Scales gracefully. |
| 3 | Fair cost. Some scaling concerns. |
| 2 | High cost or punitive scaling. |
| 1 | Prohibitive or opaque pricing. |

Method: project cost at 1×, 5×, and 10× current usage; read the pricing page line by line; get a custom quote at projected scale; build a comparable model when vendors price differently (per user vs per usage vs flat).

### Reliability

How often does it work?

| Score | Meaning |
| --- | --- |
| 5 | Strong SLA, public status page, low historical incidents. |
| 4 | Reasonable SLA, transparent status, infrequent incidents. |
| 3 | Standard SLA, some visibility, occasional issues. |
| 2 | Weak SLA, limited visibility, frequent issues. |
| 1 | No SLA, no status page, reports of unreliability. |

Method: read the SLA, browse 90 days of status history, search for outage reports.

### Integrations & exit

How well does it fit the stack, and what is the exit story?

| Score | Meaning |
| --- | --- |
| 5 | Native integrations to the stack, comprehensive API, easy data export in standard formats. |
| 4 | Most integrations exist or are easy to build. Clean export path. |
| 3 | Some integrations, partial API, exportable with effort. |
| 2 | Limited integrations, weak API, hard to export. |
| 1 | Closed ecosystem, no API, proprietary lock-in. |

Method: list the integrations you need and check each; test the export before signing.

### Operational fit

How easy is it to run?

| Score | Meaning |
| --- | --- |
| 5 | Self-service, well-documented, low ongoing burden. |
| 4 | Mostly self-service. Support responds when needed. |
| 3 | Requires some hand-holding from the vendor. |
| 2 | Requires significant ops effort or vendor intervention. |
| 1 | Black box that needs constant management. |

Method: read the docs, send a test support question, ask "who owns this internally" and gauge the answer against the function-head model.

### Vendor durability

Will they be around in 3 years?

| Score | Meaning |
| --- | --- |
| 5 | Profitable, established, deep customer base, growing. |
| 4 | Well-funded, growing, healthy customer base. |
| 3 | Stable but uncertain. Some risk signals. |
| 2 | Layoffs, leadership turnover, churn signals. |
| 1 | Likely to be acquired, shut down, or pivot. |

Method: company-news search, headcount trends, sentiment on review sites.

### Support quality

What happens when something goes wrong?

| Score | Meaning |
| --- | --- |
| 5 | Fast, technical, available 24/7 if needed. |
| 4 | Reliable, knowledgeable, business-hours coverage. |
| 3 | Adequate. Sometimes slow. |
| 2 | Slow, scripted, escalation needed for real issues. |
| 1 | Unreachable or unhelpful. |

Method: send a real technical question during the trial; time the response; read the answer.

## Worked example: picking a transactional email provider

Job statement: "Send 200K transactional + 50K marketing emails/month, deliverability above 98%, webhook delivery confirmation, CRM integration, and EU data residency for recipient personal data."

Phase 0 gate first: all three finalists must keep recipient data in the EU or clear the US exception. Assume A and C are EU-region; B is US-headquartered and clears the gate under SCC + TIA + DPF (so its data-protection dimension is capped lower for the residual TIA work).

| Dimension | Weight | Vendor A | Vendor B | Vendor C |
| --- | --- | --- | --- | --- |
| Functional fit | 25% | 5 (1.25) | 4 (1.00) | 5 (1.25) |
| Data protection & security | 15% | 5 (0.75) | 3 (0.45) | 4 (0.60) |
| Total cost | 15% | 3 (0.45) | 4 (0.60) | 2 (0.30) |
| Reliability | 15% | 5 (0.75) | 4 (0.60) | 5 (0.75) |
| Integrations & exit | 10% | 4 (0.40) | 3 (0.30) | 5 (0.50) |
| Operational fit | 10% | 4 (0.40) | 5 (0.50) | 3 (0.30) |
| Vendor durability | 5% | 5 (0.25) | 3 (0.15) | 5 (0.25) |
| Support quality | 5% | 4 (0.20) | 4 (0.20) | 5 (0.25) |
| **Total** | **100%** | **4.45** | **3.80** | **4.20** |

**What the numbers say:** A and C lead; B trails, dragged down by the residual transfer-compliance work and weaker durability signals despite good cost and ops.

**What the numbers do not say:**
- A's pricing has a cliff at 500K monthly emails, which we project crossing within 18 months.
- C has best-in-class deliverability for our industry — and deliverability *is* the actual job.
- B is rumoured to be in acquisition talks.

The math narrows the field to A and C; the qualitative read picks one. Here the tension is A's clean EU posture and current score vs C's deliverability edge and cleaner exit story. Either is defensible — the point of the rubric is to make that the real conversation, on the record.

## Using the rubric without lying to yourself

- Score independently first when multiple stakeholders evaluate, then compare and discuss the differences.
- Sleep on the scores before deciding.
- If the math points to a vendor your gut hates, find out why — either the rubric is missing a dimension or your gut is wrong. Both happen.
- Document the score, the weights, the qualitative notes, **and the Phase 0 gate result**, and store them with the contract and the RoPA entry.

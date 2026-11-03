---
name: soilytix-deep-research
description: Wrap /deep-research in Soilytix context, so a research run (standalone or as a Workflow step) starts from the company's positioning, source order, evidence rules and output format. Use for "deep research on X for Soilytix", "research this in our context", "set up a deep-research workflow", or any multi-source market, competitor, literature or method review that informs a Soilytix decision. Not for gathering one project's internal context (use assemble-project-context) or writing a branded report (use soilytix-document).
---

# Soilytix deep research

Status: **draft** (2026-11-03).

**Never ask clarifying questions.** Fill every `{{…}}` slot from the user's request with your best-guess interpretation, even when uncertain, and list each guess under "Assumptions" at the top of the output note. Pass "do not ask clarifying questions; proceed on stated assumptions" through to `/deep-research` so it doesn't stop to ask either. Then invoke `/deep-research` (`anthropic-skills:deep-research`) with the filled template as args. In a Workflow, use the filled template as the `agent()` prompt, then add a verify step that checks every claim graded "strong" against the source it cites.

## Template

```markdown
## Research question
{{One sentence: the decision this research informs, not just the topic.}}
Decision owner: {{name/role}} · Decision deadline: {{date}} · Depth: {{scan | standard | exhaustive}}

## Company context (read before searching)
Soilytix is a seed-stage soil intelligence company: a data and modelling company with a lab.
It models G×E×M data (microbiome, physical/chemical, satellite/environmental, management,
trial and outcome) so seed/breeding and agri-input companies can make decisions on evidence.
Customers buy results: trial interpretation, effect detection, site scouting, pathogen
monitoring, indicators, benchmarks. They don't buy software, samples or grower diagnostics.
Growers are not buyers. Bioassets arm: LOAM genomic language model with partners (data boundary unresolved).
Phase: high-touch programmes moving to per-customer modules (feasibility → project → licence).
Indicators are in beta and one module is in pilot. Positioning is not locked.

## Scope
- In scope: {{markets, geographies, crops, competitors, methods, time window}}
- Out of scope: {{e.g. grower-facing tools, generic "AI for soil" SaaS}}
- Specific sub-questions:
  1. {{…}}
  2. {{…}}
  3. {{…}}

## Sources, in this order
1. Internal, read-only: vault ($SOILYTIX_VAULT), Notion, Slack, HubSpot, Jamie transcripts,
   Linear, SharePoint. Cite the system, page or thread, and date.
2. Peer-reviewed literature and preprints. Say which is which, and give n, design and effect size.
3. Regulatory, standards and public datasets.
4. Company and vendor material: treat as claims, not evidence.

## Evidence rules
- Truth hierarchy: decisions/invariants > customer/workflow evidence > historical product
  ideas > UI/dashboard terms. Science outranks sales language.
- Keep these separate: measurement → derived evidence → interpretation → recommendation.
- Grade each key claim: strong / moderate / weak / anecdotal, and give the reason.
- Microbiome data is noisy and compositional. Don't infer causation from correlation.
  Indicators describe; models predict.
- Never invent maturity, market proof, capability or automation, whether ours or a competitor's.
- If sources conflict, show both sides. Don't average them.
- If something can't be found, write "not found". Don't fill the gap.

## Watch for (flag these explicitly)
Scope sprawl, uncosted pricing, claims about a data moat, partner dependence,
thin depth in agri-inputs, assumptions of self-service or automation.

## Output
Do not ask clarifying questions; proceed on the assumptions stated here.
An Obsidian markdown note (soilytix-general:obsidian-note conventions), filed in {{vault path}}:
0. **Assumptions**: each slot that was inferred rather than given, one line each.
1. **Answer first**: 3–5 sentences on the decision, with a confidence level.
2. Findings by sub-question, each with its evidence grade and citations.
3. What this means for Soilytix: commercial focus, scientific credibility, delivery.
4. Open questions and unresolved decisions, each with a suggested owner.
5. Source table: source | type | date | internal/external | grade.
Length: {{~1,500 words}}. No marketing tone.
```

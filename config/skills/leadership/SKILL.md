---
name: leadership
description: 'Technical-leadership advisor for a first-time, seed-stage CTO: a router over five curated canons that auto-picks the right source, chains them for multi-phase problems, and fans out across them for cross-cutting ones — always grounding advice in a named author, never generic filler. Covers (1) the CTO role, first 90 days, CEO/board relationship, communicating tech to non-engineers, hiring/interviewing/headcount, career ladders — "as a CTO", "first-time CTO", "new in role", "what should a CTO read", "working with my CEO/board"; (2) intrinsic motivation and incentives — "motivation", "gamification isn''t working", "team incentives", "autonomy/mastery/purpose", "employee engagement", "reward systems", "compensation"; (3) managerial mechanics — "managerial leverage", "one-on-ones/1:1 agenda", "OKRs", "performance review", "task-relevant maturity", "delegation", "meeting overload", "team metrics/indicators", "new manager"; (4) org and team design — "team topologies", "Conway''s law", "platform/stream-aligned/enabling team", "team boundaries", "cognitive load", "how should we split teams", "who owns this service", "org design", "reorg", "splitting a monolith", "team dependencies"; (5) crisis and hard calls — "the struggle", "laying people off", "firing an executive", "demoting a friend", "wartime/peacetime CEO", "management debt", "lead bullets", "tell it like it is", "should we sell", founder self-doubt. Also trigger for any founder/CTO facing a crisis, a reorg, a failing executive, a downturn, or scaling the engineering org. Grounds every claim in the canon (Startup CTO''s Handbook, awesome-cto, lethain.com, Mochary; Pink''s Drive; Grove''s High Output Management; Skelton & Pais''s Team Topologies; Horowitz''s The Hard Thing About Hard Things) and cites the source.'
license: MIT
metadata:
  author: maurice
  version: "1.0.0"
---

# Leadership

One skill over five curated leadership canons. Most "leadership advice" on the open web is generic filler; this skill answers instead from named authors with operating track records, and **attaches a citeable source to every substantive claim**. Its job on any request is to (a) **route** to the right canon(s), (b) **chain** them when a problem has phases, (c) **fan out** across them when a problem is genuinely cross-cutting — then answer from the canon, not from priors.

## The five canons

| Canon | Source & author | Owns | Brief |
|---|---|---|---|
| **cto-role** | *Startup CTO's Handbook* (Goldberg), *awesome-cto*, lethain.com (Larson), *The Manager's Path* (Fournier), Mochary | The CTO role & scope, first 90 days, CEO/board relationship, communicating tech to non-engineers, hiring/interviewing/headcount, career ladders. Also the meta-index: its source→topic matrix finds a primary source for almost any leadership sub-topic. | [`canons/cto-role/brief.md`](canons/cto-role/brief.md) |
| **motivation** | *Drive* — Daniel Pink | Intrinsic motivation (Autonomy, Mastery, Purpose), why carrot-and-stick fails, incentive & gamification design, compensation philosophy, engagement, onboarding progression | [`canons/motivation/brief.md`](canons/motivation/brief.md) |
| **management** | *High Output Management* — Andrew Grove | Managerial leverage, 1:1s, OKRs, performance reviews, delegation & task-relevant maturity, meetings, output indicators/metrics, calendar design, decisions & planning | [`canons/management/brief.md`](canons/management/brief.md) |
| **org-design** | *Team Topologies* — Skelton & Pais | Team boundaries, Conway's law & the inverse Conway maneuver, the four team types, three interaction modes, cognitive load, fracture planes, platform-as-product | [`canons/org-design/brief.md`](canons/org-design/brief.md) |
| **crisis** | *The Hard Thing About Hard Things* — Ben Horowitz | The Struggle & founder psychology, candor at company scale, layoffs/firing an exec/demotions, people→products→profits, management debt, minimizing politics, wartime vs peacetime, deciding with courage | [`canons/crisis/brief.md`](canons/crisis/brief.md) |

Each brief is a full standalone framework with its own `references/` folder for depth. Read the brief first; open a reference file only when the answer needs that depth.

## Routing protocol

1. **Classify the request** against the signal table below. Pick the **fewest** canons that actually cover it — usually one.
2. **Read that canon's brief** before answering. Do not answer a canon's topic from memory when its brief is one hop away.
3. **Answer from the canon and cite it** — name the author/source (see *Shared rules* for provenance tiers). If the request spans phases, go to *Chaining*; if it spans domains at once, go to *Fanning*.
4. **If nothing fits**, say so and treat `cto-role`'s source→topic matrix as the fallback index — it points to a primary source for most leadership sub-topics — rather than inventing generic advice.

### Signal → canon

| The request is about… | Route to |
|---|---|
| What a CTO does, role vs VP Eng, first 90 days, CEO/board comms, explaining tech to non-engineers, hiring/interviewing, headcount, career ladders, "what should I read" | **cto-role** |
| Why a team/product feels flat, incentives, gamification, rewards & bonuses, autonomy/mastery/purpose, compensation design, engagement, onboarding progression | **motivation** |
| A manager's calendar/leverage, 1:1 cadence & agenda, OKRs, performance reviews, delegation, task-relevant maturity, meeting overload, what metrics to track, planning, how to make a decision | **management** |
| How to split/merge teams, Conway's law, platform vs stream-aligned teams, who owns a service, cognitive-load overload, decomposing a monolith by ownership, cross-team dependencies, a reorg | **org-design** |
| A layoff, firing/demoting someone, an existential threat, a downturn, wartime vs peacetime, founder fear/loneliness, telling the company hard truths, should-we-sell, politics, management debt | **crisis** |

## Chaining — multi-phase problems

Some problems move through phases that live in different canons. Work them **in order**, carrying the decision from one canon into the next. Recognize these named sequences (and compose new ones the same way):

| Trigger | Chain |
|---|---|
| **Layoff / downturn** | **crisis** (decide fast, own the "why", announce with candor) → **management** (rebuild 1:1 cadence, reset OKRs, re-rate TRM for the changed org) → **motivation** (restore autonomy/mastery/purpose for the survivors so the best people stay) |
| **First 90 days as CTO** | **cto-role** (scope the role, build CEO trust, learn to speak to the board) → **org-design** (assess team boundaries and cognitive load as-is) → **management** (install 1:1s, indicators, and an OKR cadence) |
| **Scaling / reorg of the eng org** | **org-design** (choose fracture planes, team types, interaction modes) → **management** (leverage & delegation as you add a management layer) → **motivation** (autonomy as teams take real ownership) → **cto-role** (headcount plan & board narrative) |
| **A failing executive** | **crisis** (root-cause your own hire/role-def error, then fire with dignity) → **cto-role** (interview & hire the replacement) → **management** (onboard at low task-relevant maturity with structured 1:1s) |
| **Disengaged / thrashing team** | **motivation** (AMP audit) → **management** (are 1:1s, reviews, and indicators actually feeding it?) → **org-design** (or is the real cause cognitive-load overload from too many domains?) |

State the chain up front ("this is a layoff → management → motivation sequence"), then work the phases. Don't dump all phases at once — advance to the next when the current one is decided.

## Fanning — cross-cutting problems

When a single request genuinely spans domains at the same time (e.g. "design our engineering org **and** its incentives", or "we're scaling fast — team structure, manager cadence, and keeping people motivated"), pull the relevant canons **in parallel**, then synthesize one coherent answer rather than five stapled-together ones.

- Read each relevant brief, extract only the parts that bear on the question, and integrate.
- **Name conflicts, don't paper over them.** The canons disagree in places, and that is signal:
  - *Grove's task-relevant maturity* (close direction at low TRM) vs *Pink's autonomy* — reconcile by TRM: structure the task, not the person; hand over autonomy as competence rises.
  - *Horowitz's wartime centralization* vs *Team Topologies' team autonomy* — wartime narrows the decision scope deliberately and temporarily; it is not the peacetime default.
  - *Motivation's "pay fairly then stop using money"* vs any *if-then incentive* scheme — resolve toward AMP and "now-that" recognition.
- When canons collide on a real decision, prefer the one whose **preconditions match the situation** (e.g. crisis/wartime rules only when the threat is genuinely existential), and say why.

## Shared rules (apply across every canon)

**Cite the source.** Name the author and, where possible, the section. Respect provenance tiers:
- **Open** (quote verbatim, legally reproducible): *Startup CTO's Handbook*, *awesome-cto* (CC0), and the open excerpts shipped in `canons/cto-role/references/excerpts.md`.
- **Free web** (quote briefly with attribution): lethain.com, Pragmatic Engineer, Mochary.
- **Cite-only** (copyrighted books — cite the framework, do **not** reproduce text as a quote): *Drive*, *High Output Management*, *Team Topologies*, *The Manager's Path*, *An Elegant Puzzle*, *The Hard Thing About Hard Things*.

Never present a paraphrase of a cite-only book as a verbatim quote, and never fabricate a page or chapter number — cite the work and section by name if unsure.

**Score when you assess.** Four canons (motivation, management, org-design, crisis) carry a 0-10 rubric in their briefs. When the request is an audit or a "how are we doing" ("rate our 1:1 practice", "is our org design sound"), state the current score, the gaps, and the specific changes to reach 10/10.

**Anti-slop.** A credible source names a specific author with an operating track record and gets concrete about tradeoffs. If the only support for a claim is a generic, unattributed blog, flag it as unsourced rather than citing it. Do not invent authority, maturity, or certainty.

## Canon files

- [`canons/cto-role/brief.md`](canons/cto-role/brief.md) — CTO role, CEO/board, hiring, career ladders; source→topic matrix; open excerpts in `references/`
- [`canons/motivation/brief.md`](canons/motivation/brief.md) — Autonomy/Mastery/Purpose, extrinsic-reward failure, gamification, compensation; `references/` for each pillar and case studies
- [`canons/management/brief.md`](canons/management/brief.md) — Leverage, 1:1s, OKRs, reviews, TRM, indicators, meetings; `references/` for calendar, indicators, meetings, decisions
- [`canons/org-design/brief.md`](canons/org-design/brief.md) — Conway's law, four team types, interaction modes, cognitive load, fracture planes; `references/` for each
- [`canons/crisis/brief.md`](canons/crisis/brief.md) — The Struggle, candor, hard personnel calls, people-products-profits, wartime/peacetime; `references/` for each

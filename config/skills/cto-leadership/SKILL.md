---
name: cto-leadership
description: 'Ground first-time-CTO and technical-leadership advice in a curated canon and cite the source. Use when the user asks about the CTO role, first 90 days, CEO/CTO relationship, board or executive communication, engineering org design, hiring and interviewing engineers, headcount planning, 1:1s and skip-levels, performance and career ladders, tech debt vs feature tradeoffs, or "what should a new CTO read / how do I grow into this role". Triggers on "as a CTO", "first-time CTO", "new in role", "tech leadership", "eng org design", "working with my CEO/board". Pulls from open-license sources (Startup CTO''s Handbook, awesome-cto, lethain.com, Mochary/Great CEO Within) with real quotable excerpts, and cites copyrighted books (Manager''s Path, An Elegant Puzzle, Hard Thing About Hard Things) as claims about the source. For managerial leverage/1:1/OKR mechanics see high-output-management; for team boundaries and Conway''s law see team-topologies.'
license: MIT
metadata:
  author: maurice
  version: "1.0.0"
---

# CTO Leadership

Ground technical-leadership guidance — especially for a first-time, seed-stage CTO — in a curated canon rather than generic advice, and attach a citeable source to every substantive claim. This skill exists because most "CTO advice" on the open web is AI-generated filler; the sources here are named authors with operating track records.

## How to use this skill

When advising on any topic in the trigger set:

1. **Answer from the canon, not from priors.** Map the question to a source in the matrix below and ground the recommendation in it.
2. **Attach a citation.** Name the source and, where possible, the section (e.g. "per the *Startup CTO's Handbook*, *Working With The CEO*").
3. **Respect provenance tiers** (below). Quote verbatim only from open / free-web sources; for copyrighted books, phrase as a claim *about* the argument, not a quotation.
4. **Prefer the openly-licensed sources** when the user wants quotable evidence — they can be reproduced legally.
5. When the topic is squarely managerial mechanics (leverage, 1:1 cadence, OKRs, task-relevant maturity) defer to `high-output-management`; for team boundaries and org fracture planes defer to `team-topologies`.

The full browsable catalog with excerpts lives in the vault at `reference/cto-leadership-sources.md`; the portable excerpt set ships in `references/excerpts.md` next to this file.

## Provenance tiers

- **Open** — freely and legally reproducible. Quote verbatim: *Startup CTO's Handbook* (GitHub full text), *awesome-cto* (CC0).
- **Free web** — author-published articles; quote briefly with attribution: lethain.com, Pragmatic Engineer, Mochary curriculum.
- **Cite-only** — copyrighted books; cite the framework, do not reproduce text: *The Manager's Path*, *An Elegant Puzzle*, *The Hard Thing About Hard Things*.

**Never** present a paraphrase of a cite-only book as a verbatim quote, and never fabricate a page or chapter number. If unsure of the exact location, cite the work and section by name only.

## Source → topic matrix

| Topic | Primary source(s) | Tier |
|---|---|---|
| What a CTO actually does; role vs VP Eng | Vogels *Different CTO Roles*; Brockman *#define CTO*; Fred Wilson *VP Eng vs CTO* (via awesome-cto) | Free web |
| First 90 days in role | Larson *Your first 90 days as CTO/VPE*; Lara Hogan *first 30 days* | Free web |
| CEO/CTO relationship; delivering bad news | *Startup CTO's Handbook* — *Working With The CEO*, *Delivering Bad News* | Open |
| Communicating tech to non-engineers / board | *Startup CTO's Handbook* — *Speaking the Language of Your Audience* | Open |
| Hiring, interviewing, headcount planning | *Startup CTO's Handbook* — *Hiring and Interviewing* | Open |
| Manager transition, career ladders | Fournier *The Manager's Path* | Cite-only |
| Eng org design, team sizing, migrations | Larson *An Elegant Puzzle* + lethain.com | Cite-only / free web |
| Team boundaries, Conway's law, cognitive load | → `team-topologies` skill | — |
| Managerial leverage, 1:1s, OKRs, TRM | → `high-output-management` skill | — |
| Executive judgment under hard tradeoffs | Horowitz *The Hard Thing About Hard Things* | Cite-only |
| Founder-exec operating habits (goals, meetings, feedback) | Mochary *Great CEO Within* / Mochary Method | Free web |
| Tech debt, due diligence, equity, specifics | *awesome-cto* index → specific primary source | Open (index) |
| Finding any sub-topic source | *awesome-cto* | Open |

## Citeable excerpts (open sources)

Reproduce these verbatim when a claim needs quotable backing. Full set in `references/excerpts.md`.

**On CEO trust** — *Startup CTO's Handbook*, *Working With The CEO*:
> "The CEO must have complete trust in your ability to lead the technical team to meet business objectives. Building that trust means you need to be able to communicate well with the CEO, both through proactive communication and making sure the CEO always has enough context to ask good questions."

**On bad news** — *Startup CTO's Handbook*, *Delivering Bad News*:
> "Since you are accountable for the performance of the team, you may be tempted to sugarcoat reality, to advertise that everything is fine."

**On speaking to the room** — *Startup CTO's Handbook*, *Speaking the Language of Your Audience*:
> "If you enter that conversation discussing latencies, RPC calls, dependency injection, and acronyms from your cloud service provider, chances are your CEO and CFO will tune you out almost immediately."

## Anti-slop rule

If the only support for a claim is a generic, unattributed "CTO blog," do not cite it as evidence — flag that it is unsourced. A credible source names a specific author with an operating track record and gets concrete about tradeoffs. Do not invent authority.

## Sources

- The Startup CTO's Handbook — Zach Goldberg — https://github.com/ZachGoldberg/Startup-CTO-Handbook
- awesome-cto (CC0) — Sergey Kuchin — https://github.com/kuchin/awesome-cto
- lethain.com — Will Larson — https://lethain.com
- The Pragmatic Engineer — Gergely Orosz — https://newsletter.pragmaticengineer.com
- The Manager's Path — Camille Fournier (O'Reilly)
- An Elegant Puzzle — Will Larson (Stripe Press)
- The Hard Thing About Hard Things — Ben Horowitz (Harper Business)

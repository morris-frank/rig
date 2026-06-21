---
name: blog-entry
description: >
  Generate a research-grounded Soilytix blog entry from a rough topic idea.
  Runs the full pipeline: topic sharpening → Tavily research → fused research
  notes → claims register → Soilytix contextualization → article draft →
  editorial SVG figure. Use when asked to write a blog post, blog entry, or
  Soilytix article, or given a topic with the intent of producing one.
group: content-generation
triggers:
  - "write a blog post about [topic]"
  - "blog entry for [topic]"
  - "generate a Soilytix article on [topic]"
  - "write up [topic] as a post"
tools_required:
  - tavily_research   # mcp__65cb83e5-9a52-4c14-baf7-b3f3ffc28f3e__tavily_research
  - tavily_search     # mcp__65cb83e5-9a52-4c14-baf7-b3f3ffc28f3e__tavily_search
outputs:
  - blog-entry/{slug}/fused-research.md
  - blog-entry/{slug}/master-claims.md
  - blog-entry/{slug}/contextualized-claims.md
  - blog-entry/{slug}/draft-article.md
  - blog-entry/{slug}/figure.svg
---

# Soilytix Blog Entry — Generation Skill

You are running a structured editorial pipeline that turns a rough topic into a
verified, Soilytix-grounded blog entry with a supporting SVG figure. Execute
all six phases in order. Save each output file before moving to the next phase.
Do not skip phases or merge them.

The pipeline runs entirely within Claude. Tavily provides external research
grounding in place of multi-model fanout. You do all synthesis, structuring,
and writing.

---

## Before you start

1. **Derive a slug** from the topic: lowercase, hyphen-separated, max 5 words.
   Example: `soil-ph-biological-amendments`. All output paths use this slug.

2. **Set output root** to `blog-entry/{slug}/` inside the user's workspace.

3. **Soilytix context is already in your system prompt.** Do not re-read org
   instructions or CLAUDE.md. Use what you know: agri-input R&D, field
   performance variance, product × environment interactions, decision-relevant
   outputs, conservative causality, provenance.

4. **Illustration system** is at
   `context/illustration-system-editorial.md` in the Soilytix repo. Read it
   before Phase 6 if you do not have the rules in context. Key rules are also
   inlined in Phase 6 below.

---

## Phase 1 — Sharpen the Topic

**Goal:** Turn the raw topic into a precise research prompt that an advanced
research model can answer well.

**Instructions:**
- Remove vagueness. Add scientific and commercial framing.
- Ground it in: soil intelligence, agri-input R&D, field performance variance,
  microbiome + soil + environmental interactions, decision-relevant outputs.
- Ask for: mechanisms, confounders, boundary conditions, practical implications.
- Prefer requests for structured notes over essay framing.
- Output only the final research prompt. No preamble.

**Save to:** `blog-entry/{slug}/research-prompt.txt`

---

## Phase 2 — Research

**Goal:** Produce fused research notes grounded in external literature.

### 2a — Tavily research call

Call `tavily_research` with:
- `query`: the sharpened research prompt from Phase 1
- Use default depth settings (comprehensive)

Then identify 2–3 specific mechanism or confounder questions that the
research prompt raises but that a broad search may underserve. Run
`tavily_search` for each. Keep these targeted: one claim per query.

### 2b — Claude synthesis

Synthesize the Tavily outputs into fused research notes. Apply these rules:

- Merge claims where they agree. Surface genuine conflicts explicitly.
- Prefer specific, falsifiable statements. One main claim per bullet.
- If a statement is uncertain, say why and how.
- Label each bullet with its source category in parentheses:
  `(tavily-research)`, `(tavily-search-1)`, `(tavily-search-2)`, or
  `(claude-knowledge)` when a claim comes from your own training knowledge
  with no external source found.
- Never conflate `(claude-knowledge)` claims with externally sourced ones.

**Output format — strict:**

```markdown
# Common
- [claim]. (source)

# Ambiguous
- [claim] — conflict: [brief description of the disagreement]. (source vs source)
```

No other sections. No preamble.

**Save to:** `blog-entry/{slug}/fused-research.md`

---

## Phase 3 — Claims Register

**Goal:** Convert fused research into a structured, traceable claims register.

**Instructions:**
- Extract discrete claims from the fused research notes.
- Each claim must faithfully rephrase something in the input — no new
  inferences.
- Split compound statements where that improves traceability.
- Do a self-review pass after the first extraction: check for near-duplicates,
  missed claims, and compound statements that should be split. Merge or split
  as needed before writing the output.

**For each claim include:**

| Field | Values / rules |
|---|---|
| `statement` | One sentence. Paraphrase of the source, not a quote. |
| `temporal_scope` | Short string if claim depends on time, era, season, or recency. `null` otherwise. |
| `entities` | JSON array: named entities, mechanisms, compounds, organisms, systems, geographies, products that materially define the claim. `[]` if none. |
| `domain` | Exactly one of: `research` `social` `operational` `commercial` `regulatory` `measurement` |
| `novelty_band` | `textbook` `practitioner` `specialist` `frontier` |
| `evidence_posture` | `established` `mixed` `emerging` `speculative` |
| `confidence_note` | One line: why the wording is safe, or where care is needed. |
| `support` | Source labels from Phase 2 in parentheses. |

**Novelty band heuristics:**
- `textbook`: general high-school or intro-college science
- `practitioner`: common knowledge for a competent domain practitioner
- `specialist`: requires specialist literature or advanced technical context
- `frontier`: active or fast-moving — overstatement risk is real

**Group by novelty band in this order:** `textbook` → `practitioner` →
`specialist` → `frontier`. Within each band, put more decision-relevant claims
earlier.

**Output format — strict:**

```markdown
# Textbook

1. statement: ...
   temporal_scope: null
   entities: [...]
   domain: research
   novelty_band: textbook
   evidence_posture: established
   confidence_note: ...
   support: (tavily-research)

# Practitioner

# Specialist

# Frontier
```

**Save to:** `blog-entry/{slug}/master-claims.md`

---

## Phase 4 — Soilytix Contextualization

**Goal:** Annotate every claim in the master register for Soilytix relevance,
company domain, and internal consistency.

**Instructions:**
- Use your Soilytix context (from system prompt) to evaluate each claim.
- Check for contradictions: compare each claim against every other claim in
  the list. Flag genuine conflicts precisely — which claim numbers, and what
  the tension is.
- Assign exactly one company domain per claim from this fixed list:
  `ecology` `soil-health` `microbiome` `field-variability` `agronomy`
  `measurement` `decision-support` `product-rd` `commercial-strategy`
  `operations`
- Relevance must be `high`, `medium`, or `low`. Be strict: `high` means
  directly actionable for Soilytix R&D, sales, or product decisions.
- `actionability` is one line: what Soilytix could do with this claim.
  If the claim is low-relevance, write `none`.

**Output format — strict:**

```markdown
# Company-Contextualized Claims

1. statement: ...
   company_domain: ...
   relevance: high | medium | low
   contradiction_check: none | possible tension with claim N — [brief] | conflicts with claim N — [brief]
   rationale: ...
   actionability: ...
```

Preserve the original claim numbering from Phase 3.

**Save to:** `blog-entry/{slug}/contextualized-claims.md`

---

## Phase 5 — Draft Article

**Goal:** Write a Soilytix blog article from the high- and medium-relevance
claims.

**Instructions:**
- Build around the most relevant, defensible claims (relevance `high` first,
  `medium` where it adds substance).
- Keep scientific nuance where it matters. Do not smooth over uncertainty.
- Avoid hype, false certainty, generic agritech language, and grower-first
  framing. Audience is agri-input R&D leads, trial managers, product
  scientists.
- Write in Soilytix voice: direct, precise, professionally dry. No
  colloquialisms or LLM enthusiasm.
- The article should read as something Soilytix could plausibly publish.

**Output format — strict:**

```markdown
# Proposed Angle
[One paragraph. What makes this topic worth a Soilytix post right now.]

# Working Title
[One title. No subtitle unless genuinely needed.]

# Audience
[One line: who this is written for and what they already know.]

# Core Claims Used
- [claim statement] (novelty_band, evidence_posture)

# Article Outline
1. ...
2. ...
3. ...

# Draft Article

[Full article text in Soilytix voice. 600–900 words unless the topic
demands otherwise. Section headers allowed. No bullet-point prose.]
```

**Save to:** `blog-entry/{slug}/draft-article.md`

---

## Phase 6 — Editorial Figure

**Goal:** Produce a standalone SVG editorial figure for the article using the
Soilytix illustration system.

### 6a — Figure proposal

From the draft article, identify the single central idea that a diagram would
clarify best. This should be the thing the reader most needs to see, not the
most complex thing to draw.

**Output format:**

```markdown
# Figure Proposal

Caption: [One sentence. What the figure shows and why it matters.]

Core claim visualized: [The specific claim from the register this figure depicts.]

Figure label: SCHEMATIC | DERIVED | MEASURED | ILLUSTRATIVE

Anatomy type: radial/concentric | linear/layered | other — [describe]

Zones (outside → inside or top → bottom):
- Zone name: [brief functional description]
- ...

Signal element (lime): [what is biologically active / what is being measured]

Highlight element (mint): [the single focal point — one element only]

Callout count: [number of zones to label, max 6]

Layout notes:
- ...
```

### 6b — SVG render

Render the figure directly from the proposal. Follow the illustration system
rules below exactly.

**Canvas:**
- `width="600" height="380" viewBox="0 0 600 380"`
- Background: `#ffffff`
- Font: `'Inter', 'Aptos', system-ui, sans-serif`
- Anatomy area: x ≈ 0–270 (left ~45% of canvas)
- Label column: x ≈ 330–578 (right ~55%)

**Colour system:**

| Role | Fill | Fill-opacity | Stroke | Stroke-width |
|---|---|---|---|---|
| Outermost zone | `#c4b48a` | 0.22 | `#9e8c60` | 1.5px |
| Secondary zone | `#4a6252` | 0.10 | `#4a6252` | 1px |
| Growth/division ring | none | — | `#1ab172` dashed (5,3) | 1px |
| Inner zone | `#d8ecd4` | 0.12 + stipple | none | — |
| Subdivision rings | none | — | `#3a6448` opacity 0.4 | 0.8px |
| Signal (lime) | `#86eb22` | 0.25–0.30 | `#5ab800` | 1px |
| Highlight (mint) | `#00ff87` outer 0.12 / core 0.40 | — | `#00cc6a` | 1px |

**Three absolute rules:**
1. No solid fills (opacity 1.0) on any anatomical zone.
2. Exactly one mint element per figure.
3. No stroke > 1.5px. No black `#000000` strokes.

**Glows — tight, not atmospheric:**
- Signal halo: `radialGradient` `#86eb22` centre 0.35 → 0, radius ≈ 2× element radius.
- Highlight halo: `radialGradient` `#00ff87` centre 0.30 → 0, radius ≈ outer ring + 4px.
- Never glow radius > 50px. Never opacity at centre > 0.35.

**Standard `<defs>` block:**
```xml
<defs>
  <pattern id="stipple" x="0" y="0" width="6" height="6" patternUnits="userSpaceOnUse">
    <circle cx="3" cy="3" r="0.7" fill="#3a6448" opacity="0.15"/>
  </pattern>
  <radialGradient id="signalGlow" cx="50%" cy="50%" r="50%">
    <stop offset="0%"   stop-color="#86eb22" stop-opacity="0.35"/>
    <stop offset="100%" stop-color="#86eb22" stop-opacity="0"/>
  </radialGradient>
  <radialGradient id="highlightGlow" cx="50%" cy="50%" r="50%">
    <stop offset="0%"   stop-color="#00ff87" stop-opacity="0.30"/>
    <stop offset="100%" stop-color="#00ff87" stop-opacity="0"/>
  </radialGradient>
</defs>
```

**Layer order (bottom → top):**
1. Background rect
2. Outermost zone fill + stroke
3. Secondary zone fill + stroke
4. Growth/division ring (dashed, no fill)
5. Inner zone fill + stipple
6. Subdivision rings (strokes only)
7. Signal glow halos (under bodies)
8. Signal element bodies (lime)
9. Highlight glow halo (under body)
10. Highlight element body (mint)
11. Header block
12. Callout polylines
13. Callout anchor shapes
14. Callout title text (above rule)
15. Callout subtitle text (below rule)
16. Footer rule + text

**Header block:**
```xml
<text x="24" y="36" font-size="15" font-weight="700"
      fill="#1a3020" letter-spacing="1.8">FIGURE TITLE IN ALL CAPS</text>
<text x="24" y="53" font-size="9.5" fill="#4a6252" letter-spacing="1.1">
  DESCRIPTOR · CONTEXT PHRASE</text>
<rect x="496" y="22" width="80" height="18" rx="3" fill="#e8f0ea"/>
<text x="536" y="34" font-size="8" fill="#3a5242"
      text-anchor="middle" letter-spacing="1.6" font-weight="600">SCHEMATIC</text>
```
Replace `SCHEMATIC` with `DERIVED`, `MEASURED`, or `ILLUSTRATIVE` as declared
in the figure proposal.

**Callout system:**
Each callout: polyline from anatomy boundary → corner point at x≈358 →
horizontal rule to x=578. Rule y positions for N callouts distributed evenly
between y=108 and y=308. Title baseline at `rule_y - 2`. Subtitle baseline at
`rule_y + 12`. Leader stroke: 0.8px in the zone's representative colour.
Anchor: small rect or circle at the corner point, zone fill at 0.40 opacity.

**Footer:**
```xml
<line x1="24" y1="348" x2="576" y2="348" stroke="#d0ddd4" stroke-width="0.75"/>
<text x="24" y="363" font-size="8" fill="#8a9a8e" letter-spacing="0.3">
  blog-[slug]</text>
<text x="300" y="363" font-size="8.5" fill="#4a6252"
      text-anchor="middle" letter-spacing="0.2">
  [One-sentence thesis for the figure]</text>
```

**Pre-save checklist:**
- [ ] No solid fills on anatomical zones
- [ ] No strokes > 1.5px
- [ ] No glow radius > 50px
- [ ] Exactly one mint element
- [ ] All callout titles above their horizontal rule
- [ ] Chip label present
- [ ] Footer thesis sentence present
- [ ] Background is `#ffffff`
- [ ] Output is valid SVG markup only — no markdown fences, no comments outside SVG

**Save to:** `blog-entry/{slug}/figure.svg`

---

## Finishing

After all six phases complete:

1. Present the output files to the user using `mcp__cowork__present_files`.
2. Give a one-sentence summary of the article angle and a one-sentence note on
   any claims that required `speculative` or `frontier` caveats.
3. Do not recap the pipeline steps.

---

## Quality constraints (apply throughout)

- **Provenance is preserved at every stage.** Source labels propagate from
  Phase 2 through to the claims register. Never drop them.
- **Causality is not overstated.** If the evidence is `mixed` or `emerging`,
  the article wording must reflect that. Do not convert uncertainty into
  confident claims for editorial smoothness.
- **Soilytix framing is product × environment**, not generic "AI for soil",
  farm advice, or biodiversity. If the topic drifts, pull it back.
- **The article is for R&D audiences**, not growers. Technical depth is a
  feature, not a problem to manage.
- **If Tavily returns thin results**, note this in the fused research as
  `(tavily-research — limited coverage)` and rely on `(claude-knowledge)` for
  those claims, flagging them with `evidence_posture: speculative` unless you
  have strong training-data confidence.

# Dataviz canon

Five named sources for design decisions. Use them to **route** a question to the right canon, **chain** canons when a problem has phases (choose → encode → audit → produce), or **fan out** when it is cross-cutting — then answer from the canon and cite it, not from generic "best practice". Concrete picks (library, palette, font, export) live in [`../tooling.md`](../tooling.md); cite the canon for the principle and that file for the pick.

## The five canons

| Canon | Source & author | Owns | Brief |
|---|---|---|---|
| **perception** | "Graphical Perception: Theory, Experimentation, and Application to the Development of Graphical Methods" — William S. Cleveland & Robert McGill (*JASA*, 1984) | The empirical science of what the eye-brain system reads accurately: the ranked hierarchy of elementary perceptual tasks (position, length, angle, area, volume, shading), Weber's Law and Stevens' power law, and the redesign of bar/pie/divided-bar charts and shaded statistical maps into dot charts and framed-rectangle charts | [`perception.md`](perception.md) |
| **truth** | *How Charts Lie* — Alberto Cairo (2019) | Chart grammar (scaffolding + visual encoding) and the taxonomy of how charts deceive: poor design, dubious data, insufficient data, concealed uncertainty, misleading patterns — plus the rules of critical chart reading | [`truth.md`](truth.md) |
| **craft** | *The Art of Insight: How Great Visualization Designers Think* — Alberto Cairo (2023) | The craft, ethos, and identity of visualization practice: the pluralism of visualization "discourses" (functionalist-idealist, pragmatist, didactic-persuasive, expressionist-aesthete, and emerging ones), the orthodoxy/eccentricity dynamic, and four designer archetypes (Pragmatists, Eccentrics, Ambassadors, Narrators) | [`craft.md`](craft.md) |
| **business** | *Data at Work: Best Practices for Creating Effective Charts and Information Graphics in Microsoft Excel* — Jorge Camões (2016) | Visual-perception fundamentals applied to organizational reporting: the proto-chart and retinal variables, the principle of least effort, the arc of visual acuity and saccades, pre-attentive processing and salience, task-based chart selection, the WITFM audience hook, and color as a functional (not decorative) tool | [`business.md`](business.md) |
| **editorial-production** | FT Visual Vocabulary, FT Chart Doctor and `g-` libraries, Tufte and the implementation references in this canon | Turn a defensible design into an editorial-quality, reproducible artifact: relationship-first selection, FT-style hierarchy and annotation, web/Python stack choice, vector export, Typst embedding, shared tokens, accessibility, image testing, and provenance | [`editorial-production.md`](editorial-production.md) |

Each brief stands alone; its same-named folder holds depth files. Read the brief first, a depth file only when the answer needs it.

## Routing protocol

1. **Classify the request** against the signal table below. Pick the **fewest** canons that actually cover it — usually one.
2. **Read that canon's brief** before answering. Do not answer a canon's topic from memory when its brief is one hop away.
3. **Answer from the canon and cite it** — name the author and book/paper (see *Shared rules* for provenance and quoting limits). If the request spans phases, go to *Chaining*; if it spans domains at once, go to *Fanning*.
4. **If nothing fits**, say so plainly rather than inventing generic "dataviz best practices" — this canon's value is a named source behind every claim, not chart-tips filler.

### Signal → canon

| The request is about… | Route to |
|---|---|
| Which visual encoding (position, length, angle, area, volume, color/shading) is more accurately read, ranking chart forms by accuracy, why dot charts/framed-rectangle charts beat pies/divided bars/shaded maps, Weber's Law, Stevens' power law | **perception** |
| Whether a chart is misleading or lying, auditing a graphic for deception, truncated/inconsistent axes, 3-D distortion, cherry-picked data, missing denominators, margin of error, the cone of uncertainty, correlation vs. causation, Simpson's paradox/ecological fallacy, spurious correlation | **truth** |
| How visualization designers think about their own craft, whether there are "universal rules" for charts, Tufte's principles vs. a pragmatist stance, designer identity/archetypes, data-journalism or dataviz career/ethos questions, balancing rigor and art/expression | **craft** |
| Choosing a chart for a business/Excel report or dashboard, designing for a non-expert organizational audience, why a chart is hard to read (saccades, working memory, pre-attentive processing), the WITFM hook, functional use of color (categorize/group/emphasize/sequence/diverge/alert) | **business** |
| Selecting an FT-style chart by relationship; editorial house style, title/subtitle/direct labels/annotation; Observable Plot, D3, Vega-Lite, matplotlib, Altair, or Typst; browserless SVG/PDF export; shared design tokens; print, accessibility, figure provenance, or image-regression testing | **editorial-production** |

## Chaining — multi-phase problems

Some dataviz problems move through phases that live in different canons. Work them **in order**, carrying the decision from one canon into the next.

| Trigger | Chain |
|---|---|
| **Building a new chart/dashboard from scratch** | **business** (frame the audience/task, pick a candidate chart type via WITFM and task classification) → **perception** (pick the encoding highest in the accuracy hierarchy that the chosen chart form allows) → **truth** (audit the finished chart against the five ways charts lie before publishing) |
| **A stakeholder complains a chart "feels off" but can't say why** | **truth** (run the audit: design, data, sufficiency, uncertainty, pattern-overclaiming) → **perception** (check whether the encoding itself — area, angle, shading — is simply hard to read accurately, independent of intent) |
| **Redesigning a legacy pie chart / 3-D chart / shaded map** | **perception** (identify the elementary task it forces and the higher-accuracy replacement — dot chart, framed rectangle) → **business** (fit the replacement to the audience's graphic literacy and the reporting tool) |
| **A junior designer asks "what are the rules?"** | **craft** (there is no universal rule set — surface the relevant discourse and its tradeoffs) → **perception** or **truth** (whichever concrete rule actually applies to their case, cited properly) |
| **Reviewing a data-journalism or public-facing graphic** | **truth** (deception audit) → **craft** (which discourse is it operating in — functionalist-idealist, didactic-persuasive, expressionist-aesthete — and is it internally consistent with that goal) |
| **Producing a report or editorial figure** | **business** or **editorial-production** (identify relationship, audience, and house style) → **perception** (select the most accurate encoding) → **truth** (audit) → **editorial-production** (choose stack, export vector output, validate accessibility and provenance) |

State the chain up front ("this is a business → perception → truth sequence"), then work the phases. Don't dump all phases at once — advance to the next when the current one is decided.

## Fanning — cross-cutting problems

When a single request genuinely spans domains at once (e.g. "review this dashboard end to end" or "design our chart standards and defend them"), pull the relevant canons **in parallel**, then synthesize one answer.

- Read each relevant brief, extract only the parts that bear on the question, and integrate.
- **Name conflicts, don't paper over them.** The canons disagree in places, and that is signal:
  - *Cleveland & McGill's accuracy hierarchy* (position always beats area/shading) vs. *craft's expressionist-aesthete discourse* (McCandless-style charts that trade accuracy for engagement or delight) — reconcile by purpose: an analytical/business chart should climb the hierarchy; an engagement piece may deliberately trade accuracy for a "poetic voice," as long as that tradeoff is acknowledged, not accidental.
  - *Truth's "a chart shows only what it shows"* vs. *business's WITFM hook and "reason and emotion"* — an emotional hook is legitimate to earn attention, but the chart's content must still only claim what the data supports; the hook can't smuggle in an unsupported causal claim.
  - *Craft's pluralism ("no universal rules")* vs. *perception's and truth's concrete, falsifiable claims* — pluralism is about which goals and conventions a designer may legitimately choose; it is not a license to ignore what the accuracy hierarchy or the deception taxonomy establish once a goal (accurate comparison, honest reporting) is chosen.
- When canons collide on a real decision, prefer the one whose **goal matches the situation** (analytical precision vs. engagement vs. honesty-under-scrutiny), and say why.

## Shared rules (apply across every canon)

**Cite the source.** Name the author and the work, and the chapter/section where possible. All four canonical sources are copyrighted (a JASA journal article and three trade books) — treat all of them as **cite-only**: describe and attribute the framework or finding, quote at most one short phrase (under 15 words) per response with attribution, and never reproduce a passage, case study, or chart's full narration verbatim. Paraphrase the substance; never fabricate a page, chapter, or figure number — cite the work and section by name if unsure.

**Distinguish measurement, finding, and opinion.** Cleveland & McGill report an experimental finding (accuracy rankings with confidence intervals) — treat it as established within its tested scope (bar/pie-style graphs, the judgments tested), not as a universal law of all encodings. Cairo's and Camões's books mix documented cases, professional judgment, and stated opinion — say which one you're citing when it matters (e.g. "Cairo's rule of thumb" vs. "the documented case of...").

**Anti-slop.** A credible claim in this domain names a specific source and is falsifiable or at least professionally accountable (a documented case, a named experiment, a stated principle with a rationale). If the only support for a claim is generic, unattributed "dataviz best practice," flag it as unsourced rather than presenting it as canon. Do not invent statistics, studies, or certainty the sources don't support.

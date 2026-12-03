
# Canon: Craft (The Art of Insight)

> Part of the dataviz canon in the **data-visualization** skill. Router and shared rules: [`../../README.md`](../../README.md). For the falsifiable claims about which encodings are read accurately, see the **perception** canon; for auditing a specific chart's honesty, see the **truth** canon.

Source: Alberto Cairo, *The Art of Insight: How Great Visualization Designers Think* (Wiley, 2023). Structured as a series of conversations with 22+ visualization designers across journalism, art, science, and business, organized into four parts by professional archetype. Where *How Charts Lie* is a taxonomy of failure modes, *The Art of Insight* is a study of professional identity and ethos — how practitioners think about *why* they make the choices they make, especially where reasonable practitioners disagree.

## Core Principle

**There is no single, universal set of rules for data visualization — there is a pluralistic craft made of multiple "discourses," each with its own goals, and the question "what are the rules of visualization?" is as unanswerable in general as "what are the rules of writing?"** A chart's quality is not a property of the chart alone but of the *fit* between the chart, its designer's goal, and its audience — the same graphic can be excellent by one discourse's standard and a failure by another's.

## The Discourses (Murray Dick's framework, extended by Cairo)

Cairo builds his argument on journalism scholar Murray Dick's *The Infographic: A History of Data Graphics in News and Communications* (2020), which identifies several coexisting "discourses" — ways of talking and thinking about what visualization is *for*:

| Discourse | Exemplar | Core claim |
|---|---|---|
| **Functionalist-idealist** | Edward Tufte (*The Visual Display of Quantitative Information*), Jacques Bertin (*Semiology of Graphics*) | Visualization is "first and foremost a scientific methodology" — a monosemic system of a priori rules (grid lines, legends, conventions) meant to state "the truth" about data as clearly and efficiently as possible. Tufte's "Principles of Graphical Excellence" are this discourse's canonical rule-set. |
| **Pragmatist** | Cairo's own stated discourse | Visualization is ad hoc reasoning informed by aims, constraints, conventions, trade-offs, culture, taste, and evolving evidence — not top-down universal rules but bottom-up norms that emerge from practice and remain open to revision. Also pluralistic (many dialects) and "hedonistic" (a chart may exist to give pleasure, not only to transmit information efficiently). |
| **Didactic-persuasive** | Otto Neurath, Marie Reidemeister, Gerd Arntz (the Isotype picture-language) | Visualization as an instrument of education and social change — designed to persuade and mobilize, not merely to inform. |
| **Expressionist-aesthete** | David McCandless | "Expressive experimentalism," with a premium on aesthetics, play, and fun over strict analytical efficiency. |
| **Critical/intersectional-feminist** *(emerging)* | Catherine D'Ignazio & Lauren Klein (*Data Feminism*, 2020) | Analyzes hierarchies of power, privilege, and access in visualization practice itself (who gets to design, whose data gets collected) — commits to "co-liberation," not just clearer charts. |
| **Disability-accessibility** *(emerging)* | Frank Elavsky, Cynthia Bennett, Dominik Moritz (Chartability); Niklas Elmqvist ("Visualization for the Blind") | Visualization is fundamentally spatial/cognitive reasoning, not inherently visual — "visual reasoning does not require vision." Argues for sensory-substitution channels (tactile, auditory) as first-class, not accommodations. |

**Cairo's key discipline, worth stating whenever this canon is invoked:** these discourses are not mutually exclusive (a single designer can use different ones for different projects), and none should claim hegemony. He explicitly warns against his own worst instinct — judging a business dashboard by journalistic conventions, or vice versa — calling this **"using the peculiarities of one dialect to evaluate another,"** which is "misguided." Political theorist Michael Oakeshott's essay "The Voice of Poetry in the Conversation of Mankind" (1959) is Cairo's borrowed metaphor for this: visualization discourses are **voices in a conversation** (practical, scientific, poetic, and more), and a voice that forgets it is "a voice among voices" degenerates into a "monistic and tyrannical" claim to define what's universally right.

## The Four Designer Archetypes (the book's own organizing structure)

Cairo profiles working designers in four parts, each naming a professional posture rather than a fixed personality type — a single designer can move between them across a career:

| Part | Archetype | Central theme |
|---|---|---|
| I | **Pragmatists** | Designers whose primary discourse mirrors Cairo's own — ad hoc reasoning, purpose-driven choices, comfortable breaking "rules" when the goal warrants it (e.g. Ed Hawkins's "Warming Stripes," a legend-free, label-free heatmap built to spark a single visceral reaction, not to support detailed analysis) |
| II | **Eccentrics** | Designers who deliberately orbit outside prevailing convention. Cairo frames this via Jaime Serra's diagram "Eccentrics": most practitioners orbit a shared norm, but a small number of outliers exert enough "gravitational pull" to bend the norm itself, or become new centers of gravity. **Orthodoxy and eccentricity are complementary, not opposed** — periods of orthodoxy favor stability; periods of eccentricity favor invention, at the cost of chaos. A discipline needs both. |
| III | **Ambassadors** | Designers whose central motivation is *empowerment* and bridge-building — teaching, translating, and partnering across the "data people / non-data people" divide rather than working alone as an analyst. Their ethos leans on **ethos** in the classical rhetorical sense: credibility earned through stated values, expertise, and transparent style, not just technique. |
| IV | **Narrators** | Designers rooted in journalism, whose craft is inseparable from storytelling discipline — editorial judgment about what's newsworthy, "the far and the near" (an overview plus the ability to drill into individual data points), and an explicit ethic of care toward the people represented in the data, not just the readers consuming it. |

## Craft, Not Just Analysis

Cairo is explicit that this book is not about *analytical* insight (finding patterns in data) but about **insight into the designers themselves** — how their craft shapes their identity and their identity shapes their craft. He borrows philosopher John Dewey's argument (*Art as Experience*, 1934) that craft and art are not separable categories: any human activity, including chart-making, becomes art when it produces a "heightened experience." This grounds a recurring tension the book surfaces without resolving: designers who work at the boundary between rigorous information design and personal, even autobiographical, expression (data physicalization, data art installations) are not doing something categorically different from designers building a quarterly sales dashboard — they are operating under a different discourse, for a different audience, toward a different goal.

## Quick Diagnostic

When asked "what's the right way to design this" or "are there universal dataviz rules":

| Question | If the answer is "it depends on discourse" | Action |
|---|---|---|
| What is this visualization actually *for* — inform, persuade, delight, or build solidarity/community? | Different discourses answer differently and legitimately | Name the discourse the project is operating under before importing another discourse's rules |
| Is a "rule" being cited actually universal, or is it one discourse's convention (e.g. Tufte's Principles)? | Usually the latter | State whose rule it is and under what discourse it applies, rather than presenting it as objective law |
| Is a critique judging a business dashboard by journalistic/artistic conventions, or an art piece by dashboard conventions? | This is the "wrong dialect" error Cairo warns against | Re-anchor the critique in the artifact's own stated purpose and audience |
| Is the designer being asked to justify an unconventional (eccentric) choice? | Eccentricity is a legitimate, historically productive stance, not automatically an error | Ask what the choice is trying to achieve that convention couldn't, and judge it on those terms |

## Reference Files

- [`references/discourses-and-archetypes.md`](references/discourses-and-archetypes.md): fuller detail on each discourse's exemplar and each archetype's named designers and projects from the book

## Further Reading

- Cairo, Alberto. *The Art of Insight: How Great Visualization Designers Think*. Hoboken, NJ: Wiley, 2023.
- Dick, Murray. *The Infographic: A History of Data Graphics in News and Communications*. Cambridge, MA: MIT Press, 2020. — the source of the four-discourse framework Cairo builds on.
- Tufte, Edward. *The Visual Display of Quantitative Information*. Cheshire, CT: Graphics Press, 1983. — the canonical functionalist-idealist text; cite-only, do not present its "Principles" as universal without noting they are one discourse's rule-set.
- D'Ignazio, Catherine, and Lauren Klein. *Data Feminism*. Cambridge, MA: MIT Press, 2020.

## About the Author

**Alberto Cairo** is the same author as the **truth** canon's *How Charts Lie* — see that brief for his professional background. *The Art of Insight* is his most recent book (2023) and his most explicitly reflective one, turning from "is this chart honest" toward "how do the people who make charts understand their own work."

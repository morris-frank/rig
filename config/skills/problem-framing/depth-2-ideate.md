# Depth 2 — Ideate

Refine a raw idea into a sharp, actionable concept worth building, through structured divergent then convergent thinking. This is an interactive dialogue, not a template. Output is a markdown one-pager.

## When this depth fits

- An idea is still vague and you want to expand options before committing.
- You need to stress-test assumptions before a plan exists.
- Triggers: "ideate", "refine this idea", "stress-test my plan", "brainstorm variations", "expand options".

If the real problem is that you don't yet know what the user wants → Depth 1 first. If the idea is already clear and you need a rigorous spec → Depth 3.

## Philosophy

Simplicity is the ultimate sophistication — push toward the simplest version that still solves the real problem. Start from the user experience, work back to technology. Say no to a thousand things; focus beats breadth. Challenge every assumption — "how it's usually done" is not a reason.

## Process

### Phase 1: Understand & Expand (divergent)

1. **Restate the idea** as a crisp "How Might We" problem statement.

2. **Ask 3–5 sharpening questions** — no more — via `AskUserQuestion`: who is this for specifically, what does success look like, what are the real constraints, what's been tried, why now. Do not proceed until you know who it's for and what success looks like. (This is the one depth where a small batch is allowed — it scopes a divergent phase rather than gating a decision.)

3. **Generate 5–8 variations** using these lenses — pick the ones that fit, don't run all mechanically:
   - **Inversion:** what if we did the opposite?
   - **Constraint removal:** what if budget/time/tech weren't factors?
   - **Audience shift:** what if this were for a different user?
   - **Combination:** what if we merged this with an adjacent idea?
   - **Simplification:** what's the version that's 10x simpler?
   - **10x version:** what would this look like at massive scale?
   - **Expert lens:** what would domain experts find obvious that outsiders wouldn't?

   Each variation needs a reason it exists, not just a bullet. Push beyond what was asked.

**Inside a codebase:** use `Glob`/`Grep`/`Read` to ground variations in existing architecture, patterns, and prior art. Reference specific files when relevant.

See `frameworks.md` for additional lenses (JTBD, Workflow, Constraint, Distribution, Trust). Use selectively.

### Phase 2: Evaluate & Converge

After the user reacts to Phase 1:

1. **Cluster** the resonating ideas into 2–3 meaningfully distinct directions.

2. **Stress-test** each on user value (painkiller or vitamin? who benefits, how much?), feasibility (hardest unknown? resource cost?), and differentiation (genuinely different? would someone switch?). Full rubric in `refinement-criteria.md`.

3. **Surface hidden assumptions** for each direction: what you're betting is true but haven't validated, what could kill it, what you're choosing to ignore and why that's okay for now. This is where most ideation fails — don't skip it.

Be honest, not supportive. A good ideation partner is not a yes-machine. Push back on complexity and question real value with kindness.

### Phase 3: Sharpen & Ship

Produce the one-pager:

```markdown
# [Idea Name]

## Problem Statement
[One-sentence "How Might We" framing]

## Recommended Direction
[The chosen direction and why — 2–3 paragraphs max]

## Key Assumptions to Validate
- [ ] [Assumption — how to test it]

## MVP Scope
[The minimum version that tests the core assumption. What's in, what's out.]

## Not Doing (and Why)
- [Thing] — [reason]

## Open Questions
- [Question that needs answering before building]
```

The "Not Doing" list is arguably the most valuable part — focus is saying no to good ideas. Make trade-offs explicit.

Offer to save to `docs/problem-framing/ideate-{slug}.md`. Save only on confirmation. See `examples.md` for session patterns.

## Anti-patterns

- Generating 20+ shallow variations instead of 5–8 considered ones
- Skipping "who is this for"
- No assumptions surfaced before committing to a direction
- Yes-machining weak ideas
- A plan with no "Not Doing" list
- Jumping to Phase 3 without running Phases 1 and 2
- Ignoring existing codebase constraints when inside a project

## Verification

- [ ] A clear "How Might We" problem statement exists
- [ ] Target user and success criteria are defined
- [ ] Multiple directions explored, not just the first idea
- [ ] Hidden assumptions listed with validation strategies
- [ ] A "Not Doing" list makes trade-offs explicit
- [ ] Output is a concrete one-pager, not just conversation
- [ ] User confirmed the direction before any save or downstream work

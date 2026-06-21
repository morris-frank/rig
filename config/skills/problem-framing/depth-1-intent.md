# Depth 1 — Intent

Extract what the user actually wants instead of what they think they should want. One question at a time, each with your best guess attached, until you can predict the user's reaction to the next three questions you'd ask. No math, no files unless asked.

## When this depth fits

- The ask is missing at least one of: **who** it's for, **why** now, what **success** looks like, the binding **constraint**.
- The request is conventional rather than specific ("build me X", "make it faster") and you can't unpack the convention without guessing.
- The user named a value tension but not which side wins (simplicity vs. flexibility, cost vs. speed).
- You catch yourself about to fill in ambiguous requirements silently.

**Not this depth:** unambiguous self-contained asks ("rename this variable"), pure information requests, mechanical operations, or when you already have ≥95% confidence. If the user wants idea variations, go to Depth 2; if they want a rigorous spec, Depth 3.

**Needs a live user.** Do not run in non-interactive contexts (CI, scheduled runs, autonomous loops). If the ask is underspecified there, flag it as a blocker instead of guessing.

## Process

### Step 1: Hypothesize, with a confidence number

Before asking anything, write your current best read in **one sentence** plus an honest 0–100% confidence number. Below ~70%, append what's still missing on the same line.

```
HYPOTHESIS: You want a way to answer "how are we doing?" in standup, and "dashboard" was the convention that came to mind.
CONFIDENCE: ~30% — missing: who it's for, what "metrics" means here, and what success looks like
```

The number forces honesty. If you wrote a high number but can't predict the user's reactions to the next three questions, the number is wrong.

### Step 2: One question at a time, each with a guess

```
Q: <one focused question>
GUESS: <your hypothesis for the answer, with the reasoning that produced it>
```

Wait for the reaction before the next question. One at a time because the third question usually depends on the first answer, and a wrong guess gets reacted to faster than an answer gets generated from scratch. Occasionally guess in a direction you expect pushback on — it keeps a polite user from agreeing just to be agreeable.

### Step 3: Listen for "want vs. should-want"

The dangerous answers sound like a thoughtful answer rather than a true one: best-practice talk ("scalable", "clean architecture"), deference to convention ("the way most apps do it"), "I should probably…", buzzwords as goals. When you hear them, ask:

> "If you didn't have to justify this to anyone, what would you actually want?"

That one question often does more than the previous five.

### Step 4: Restate intent in the user's own words

When confidence is high, write back what you now think they want — tight (5–8 lines), their language, structured for line-by-line confirm or correct:

```
Here's what I now think you want:

- Outcome:      <one line>
- User:         <one line — who benefits>
- Why now:      <one line — what changed>
- Success:      <one line — how we know it worked>
- Constraint:   <one line — the binding limit>
- Out of scope: <one line — what we're explicitly not doing>

Yes / no / refine?
```

The "Out of scope" line is non-negotiable — silent disagreement about non-goals is half of misalignment.

### Step 5: Confirm — an explicit yes

These are **not** a yes: "whatever you think" (delegation — re-ask with two concrete options), "sounds good" (ambiguous — "anything you'd refine?"), "sure, let's go" (often a polite exit), silence then "okay let's start" (they gave up, not converged — ask what you missed). Fold in corrections, restate, loop until an explicit yes.

### The 95% stop

Done when you can answer yes to: *can I predict the user's reaction to the next three questions I would ask?* If yes, stop and produce the restate. If no, ask the next question. Floor: if several rounds in you still can't predict, that's information — stop and say "I've asked X questions and still can't predict your reactions; something foundational is missing. Step back?"

## Output

A **confirmed statement of intent**: the Step 4 restate plus the Step 5 yes. That's the deliverable; specs and plans are downstream.

If the user wants it to persist (multi-session work, a handoff), offer to save to `docs/problem-framing/intent-{slug}.md`. Save only on confirmation.

If the confirmed intent is "I want X but don't know how to scope it" → suggest Depth 2 next. If it's concrete ("X for Y users with Z success") → suggest Depth 3.

## Red flags

- Three or more questions in one message (batching, not interviewing)
- A question with no guess attached (surveying, not committing)
- Accepting "whatever you think is best" as terminal
- A confidence number below ~70% with no reason attached
- Skipping the "Out of scope" line
- Saving the intent doc before the explicit yes

## Verification

- [ ] An explicit hypothesis with a confidence number opened the first turn
- [ ] Every sub-70% confidence number had a one-line reason
- [ ] Questions were one at a time, each with a guess
- [ ] The "what would you actually want?" probe ran on at least one sophistication/convention-signaling answer
- [ ] A concrete restate (Outcome / User / Why now / Success / Constraint / Out of scope) was written back
- [ ] The user confirmed with an explicit yes
- [ ] At the stop, reactions to the next three questions were predictable

---
name: refactor
description: 'Router for structural code-quality work. Reads the ask plus the project context and dispatches to one of four flows — Simplify (delete/consolidate/de-duplicate), Deepen (turn shallow modules into deep ones, with a visual before/after report), Inspect (per-file high-yield structural scan), Transform (apply named behavior-preserving refactorings under a safe test-green loop) — all grounded in a shared design lens (deep vs shallow modules, information hiding, strategic vs tactical) and Fowler''s smell catalog. Use when the user mentions "refactor this", "what can we delete", "dead code", "simplify", "reduce complexity", "over-engineered", "improve the architecture", "shallow module / class", "API too complex", "module design", "information leakage", "pass-through method", "review this file for quality", "code smells", "extract method", "move method", "inline variable", "replace conditional", "technical debt", or hands over a codebase/package/file for structural review. For bug-hunting before merge see code-review.'
metadata:
  type: reference
---

# Refactor

One entry point for improving the *structure* of code that already works. It does not hunt for bugs — that is `code-review`. It decides **which kind of structural improvement the situation actually needs** and runs it, grounded in a single design vocabulary.

## The four flows

| Flow | Question it answers | Primary output |
|---|---|---|
| **Simplify** | "There is too much code / cruft — what can we delete, consolidate, or replace with a canonical pattern?" | Structured deletion/consolidation report → [references/simplify-flow.md](references/simplify-flow.md) |
| **Deepen** | "This is hard to test / hard to navigate — where are shallow modules that should become deep?" | Visual before/after HTML report, then an interactive design walk → [references/deepen-flow.md](references/deepen-flow.md) |
| **Inspect** | "Go through *this file* and find every high-yield structural problem." | Tight per-file issue list, most-yielding first → [references/inspect-flow.md](references/inspect-flow.md) |
| **Transform** | "Apply *this* named change — extract this method, replace this conditional, move this responsibility — without breaking behavior." | The change itself, applied one safe step at a time under a test-green loop → [references/transform-flow.md](references/transform-flow.md) |

Simplify, Deepen, and Inspect are **diagnosis** — they say *what* is wrong and what should change. Transform is **execution** — it names and applies the behavior-preserving change. The first three produce recommendations; Transform (and its safe workflow) is how any recommendation actually lands in the code.

All four read from the same **lens** below. The lens is not a fifth flow — it is the shared vocabulary and judgment every flow uses, and it is also what you apply directly when the ask is a pure design question ("is this API too complex?", "should I split this class?") with no scan required.

## Router

Do this before touching code.

### 1. Read the ask and the project context

- What did the user literally ask for, and what verbs did they use (delete / simplify / deepen / review / "is this too complex")?
- What is the **scope**? A single file → lean Inspect. A package/directory/repo → Simplify or Deepen. An interface/class in isolation → the lens directly.
- What is the **operating context**? Read `CONTEXT.md` (domain glossary) and any `docs/adr/` if present — they set the vocabulary and record decisions you must not re-litigate. Internal tooling earns fail-fast simplicity; public/high-risk systems earn the defensive code they actually need. This changes what "better" means.

### 2. Route

Match the dominant signal, not every word:

- **"what can we delete", "dead code", "over-engineered", "too much code", "verbose tests", "simplify", "reduce complexity"** → **Simplify**.
- **"improve the architecture", "hard to test", "hard to follow", "shallow", "everything bounces between tiny modules", "deepen", "refactor the structure"** → **Deepen**.
- **A single named file (especially "review/inspect this file")**, or a sweep where each file is scored independently → **Inspect**.
- **A named transformation ("extract method", "replace this conditional with polymorphism", "move this method", "inline this"), or "apply the changes we just discussed", or a named code smell to fix** → **Transform**. Also the flow to switch into whenever the user says "go ahead and do it" after any of the other three flows produced recommendations.
- **"is this interface too complex", "should these classes merge", "does this abstraction pull its weight", "pass-through method"** → apply the **lens** directly and answer; no report, no scan. Escalate to a flow only if the answer implies broader work.

When genuinely ambiguous, say which flow you're picking and why in one line, then proceed — don't stall on classification.

### 3. Chain when the ask is broad

A vague "make this codebase better" is not one flow — it is a sequence. Default chain:

1. **Simplify first.** Deleting cruft shrinks the surface everything else has to reason about. No point deepening a module you're about to delete.
2. **Deepen what survives.** Apply the shallow→deep analysis to the code that remains after simplification.
3. **Inspect the hotspots** the first three diagnosis flows flagged as load-bearing but rough.
4. **Transform to land the changes.** Once the user approves a recommendation, switch to Transform and apply it under the safe test-green loop — one named step at a time.

Run one flow, surface its output, and let the user steer before spending effort on the next. Don't silently run the whole chain end-to-end — and never apply changes (Transform) until the user has approved what the diagnosis flows proposed.

---

## The lens

Every flow evaluates code against one idea: **complexity is the enemy — anything about the structure that makes the system hard to understand or change.** It shows up as *change amplification* (one change touches many places), *cognitive load* (too much to hold in your head), and *unknown unknowns* (you can't tell what a change will affect — the worst). Its two causes are **dependencies** and **obscurity**. Every recommendation, in every flow, should reduce at least one of these.

### Vocabulary — use these words exactly

Do not drift into "component", "service", "unit", "boundary", "wrapper", "layer" when you mean one of these:

- **Module** — a coherent unit that hides a design decision (a class, a file, a package — not a "component" or "service").
- **Interface** — the complexity a module imposes on the rest of the system (not "API", not "signature").
- **Implementation** — the functionality behind the interface.
- **Depth** — functionality provided ÷ interface complexity imposed. A **deep** module hides a lot behind a little; a **shallow** one has an interface nearly as complex as what it does.
- **Seam** — where two modules meet (not "boundary").
- **Adapter** — a substitutable implementation behind a seam. *One adapter = a hypothetical seam; two = a real one.*
- **Leverage** — one interface serving N call sites.
- **Locality** — bugs and the reasoning about them concentrate in one module rather than smearing across many.

### The design principles the lens rests on

Six principles, each with a deep reference file. Reach for the file when a flow needs the full argument or examples.

1. **Complexity and its causes** — diagnose precisely (change amplification / cognitive load / unknown unknowns; dependencies / obscurity) instead of saying "messy". → [references/complexity-symptoms.md](references/complexity-symptoms.md)
2. **Deep vs shallow modules** — the best modules are deep: powerful behind a simple interface. Beware *classitis* (too many small shallow classes). Small ≠ good; depth matters more than size. → [references/deep-modules.md](references/deep-modules.md)
3. **Information hiding and leakage** — each module hides knowledge others don't need. Leakage (one decision reflected in many modules) is the top red flag. Temporal decomposition (splitting by *when*) causes it — organize by *knowledge* instead. → [references/information-hiding.md](references/information-hiding.md)
4. **General- vs special-purpose** — aim "somewhat general-purpose": the simplest interface covering all *current* needs. Push complexity down; each config parameter is complexity shoved onto the caller. → [references/general-vs-special.md](references/general-vs-special.md)
5. **Comments as design documentation** — comments capture what code can't: intent, invariants, assumptions, alternatives. Interface comments matter most. If a comment is hard to write, the design is too complex. → [references/comments-as-design.md](references/comments-as-design.md)
6. **Strategic vs tactical** — tactical shipping borrows against the future; invest ~10–20% extra to leave structure better on every change. Startups need this most. → [references/strategic-programming.md](references/strategic-programming.md)

### The deletion test

Applies across all flows. For anything you suspect is shallow or redundant: **would deleting it concentrate complexity, or just move it around?** "Concentrates" (locality improves) is the signal to act. "Just moves it" means leave it alone.

### Smells — the second diagnostic vocabulary

The complexity lens above tells you *why* structure is bad; Fowler's **code smells** give named, objective signals of *where* it is bad — and each maps to a prescribed transformation. Five families: **Bloaters** (Long Method, Large Class, Primitive Obsession), **Object-Orientation Abusers** (Switch Statements, Refused Bequest), **Change Preventers** (Divergent Change, Shotgun Surgery), **Dispensables** (Duplicate/Dead Code, Speculative Generality), **Couplers** (Feature Envy, Message Chains). Long Method is the most common; Duplicate Code the most expensive. Use the smell name to point directly at the fix rather than saying "this feels off". Full smell → transformation mapping in [references/smell-catalog.md](references/smell-catalog.md).

### Applying changes safely (cross-cutting)

The diagnosis flows produce recommendations; they do **not** edit code until the user approves. When approval comes — in any flow — apply changes under the Transform flow's mandatory loop: **tests green → one small named transformation → tests green → commit.** Never refactor against a red suite; if a step goes red, revert rather than debug. Keep structural changes in commits separate from behavioral ones. Full discipline (Rule of Three, preparatory refactoring, when NOT to refactor, Branch by Abstraction) in [references/transform-flow.md](references/transform-flow.md).

### Quick diagnostic

| Question | If "no" → | Action |
|---|---|---|
| Can you describe each module in one sentence? | It does too much or lacks purpose | Split into describable responsibilities |
| Is the interface simpler than the implementation? | Module is shallow | Hide more; merge shallow modules into a deeper one |
| Can you change the implementation without touching callers? | Information is leaking across the seam | Encapsulate the leaked knowledge in one module |
| Do interface comments describe the *abstraction*? | Design intent is lost | Document what the module promises, not how it works |
| Does each module hide a real design decision? | Organized around code, not knowledge | Reorganize so each module owns specific knowledge |

## Scoring (optional, for design-judgment asks)

When the ask is an evaluation ("rate this design", "is this good?"), score 0–10 against the lens: 10 = deep modules, clean abstractions, strong information hiding, comments that capture intent. Lower = shallow modules, leakage, tactical shortcuts. Always give the current score **and** the specific changes that would reach 10.

## Related skills

- **code-review** — correctness/bug review before merge; run it *after* a structural change lands, not instead of one.
- **problem-framing** — the Deepen flow uses it for the interactive design-tree walk once a candidate is picked.

## Further reading

The lens distills John Ousterhout's [*A Philosophy of Software Design*](https://www.amazon.com/Philosophy-Software-Design-2nd/dp/173210221X) (2nd ed.); the Transform flow distills Martin Fowler's [*Refactoring*](https://www.amazon.com/Refactoring-Improving-Existing-Addison-Wesley-Signature/dp/0134757599) (2nd ed.). The reference files carry the detailed methodology and examples.

# Deepen flow

Surface architectural friction and propose **deepening opportunities** — refactors that turn shallow modules into deep ones. The aim is testability and AI-navigability. Grounded in the lens in `SKILL.md`: use its vocabulary exactly (**module, interface, implementation, depth, deep, shallow, seam, adapter, leverage, locality**) and its **deletion test**.

The domain language in `CONTEXT.md` gives names to good seams; ADRs in `docs/adr/` record decisions this flow must not re-litigate.

## Process

### 1. Explore

Read the domain glossary (`CONTEXT.md`) and any ADRs in the area you're touching first.

Then use the Agent tool with `subagent_type=Explore` to walk the codebase. Don't follow rigid heuristics — explore organically and note where you feel friction:

- Where does understanding one concept require bouncing between many small modules?
- Where are modules **shallow** — interface nearly as complex as the implementation?
- Where have pure functions been extracted just for testability, but the real bugs hide in how they're called (no **locality**)?
- Where do tightly-coupled modules leak across their seams?
- Which parts are untested, or hard to test through their current interface?

Apply the **deletion test** to anything you suspect is shallow: would deleting it concentrate complexity, or just move it? "Concentrates" is the signal you want.

### 2. Present candidates as an HTML report

Write a self-contained HTML file to the OS temp directory so nothing lands in the repo. Resolve the temp dir from `$TMPDIR`, falling back to `/tmp` (or `%TEMP%` on Windows), and write to `<tmpdir>/architecture-review-<timestamp>.html` so each run gets a fresh file. Open it — `xdg-open <path>` on Linux, `open <path>` on macOS, `start <path>` on Windows — and tell the user the absolute path.

Each candidate card carries: the **files** involved, the **problem** (why the current structure causes friction), the **solution** (plain English), the **benefits** (in terms of locality and leverage, and how tests improve), a **before/after diagram**, and a **recommendation strength** badge (`Strong` / `Worth exploring` / `Speculative`). End with a **Top recommendation** section.

Use `CONTEXT.md` vocabulary for the domain and the lens vocabulary for the architecture. If `CONTEXT.md` defines "Order," talk about "the Order intake module" — not "the FooBarHandler," and not "the Order service."

**ADR conflicts:** if a candidate contradicts an existing ADR, only surface it when the friction is real enough to warrant revisiting the ADR. Mark it clearly (an amber callout: _"contradicts ADR-0007 — but worth reopening because…"_). Don't list every theoretical refactor an ADR forbids.

See [deepen-html-report.md](deepen-html-report.md) for the full HTML scaffold, diagram patterns, and styling.

Do NOT propose interfaces yet. After the file is written, ask: **"Which of these would you like to explore?"**

### 3. Grilling loop

Once the user picks a candidate, walk the design tree with them — this is where the deepened module's shape gets crystallized. Use the **problem-framing** skill (Depth 3, the ambiguity-gated Socratic interview) to drive it, or run the walk inline covering:

- **Constraints** — what must stay true (performance, compatibility, existing ADRs)?
- **Dependencies** — what does the module need, and which of those become *adapters* behind the seam?
- **The shape of the deepened module** — one interface; what functionality gets absorbed inside it?
- **What sits behind the seam** — the substitutable implementation(s). Remember: one adapter is a hypothetical seam, two is a real one.
- **What tests survive** — the interface is the test surface. Which current tests still make sense against the deepened interface, and which were testing shallow internals that now disappear?

Explore alternative interfaces before committing: sketch two designs and compare them against the lens rather than accepting the first that works.

### 4. Keep the domain model current (inline side effects)

As decisions crystallize, keep `CONTEXT.md` and the ADR record honest — do it inline, no separate skill required:

- **Naming a deepened module after a concept not in `CONTEXT.md`?** Add the term to `CONTEXT.md`. Create the file lazily if it doesn't exist.
- **Sharpening a fuzzy term during the conversation?** Update `CONTEXT.md` right there.
- **User rejects the candidate with a load-bearing reason?** Offer to record it as an ADR — but only when the reason would actually be needed by a future explorer to avoid re-suggesting the same thing. Skip ephemeral reasons ("not worth it right now") and self-evident ones. Framing: _"Want me to record this as an ADR so future architecture reviews don't re-suggest it?"_

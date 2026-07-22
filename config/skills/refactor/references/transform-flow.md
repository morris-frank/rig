# Transform flow

Apply **named, behavior-preserving transformations** to improve internal structure. This is the mechanical *how*: when Simplify, Deepen, or Inspect (or the user directly) says *what* to change, this flow names the transformation, applies it in the smallest safe step, and keeps tests green throughout. Grounded in Martin Fowler's refactoring catalog.

## Core principle

**Refactoring is not rewriting. It is a sequence of small, behavior-preserving transformations, each backed by tests.** You never change what the code does — only how it is organized. Big-bang rewrites fail because they combine structural change with behavioral change, making it impossible to know which broke things.

Bad code is a natural consequence of delivering under time pressure, not a character flaw. **Code smells** are objective signals of degraded structure: the smell catalog tells you *where* to look, the transformation catalog tells you *what to do*.

## The safe workflow (mandatory whenever you apply changes)

This is the cross-cutting discipline the `SKILL.md` router points every apply-step at:

1. **Green.** Run the tests. If they aren't green, stop — write or fix tests first. Never refactor red. If there are no tests and adding them isn't feasible, see "when NOT to refactor" below.
2. **One small transformation.** Apply a single named refactoring.
3. **Green again.** Run the tests. If red, **revert** — don't debug a broken refactoring. Small steps make the culprit obvious (it was the last thing you did) and reverting costs seconds.
4. **Commit.** After each green-to-green step. Keep structural commits separate from behavioral ones.

**Two hats:** refactoring and adding features are separate activities. Wear one hat at a time — refactor (commit), then add the feature (commit). Never both in one uncommitted change.

Full cycle, when-to-refactor, Branch by Abstraction, and Parallel Change: [refactoring-workflow.md](refactoring-workflow.md).

## Pick the transformation from the smell

Don't refactor by instinct — name the smell, then apply its prescribed transformation. Smells cluster into five families: **Bloaters, Object-Orientation Abusers, Change Preventers, Dispensables, Couplers**. Full smell → transformation mapping: [smell-catalog.md](smell-catalog.md).

The catalog is organized into four transformation groups:

### 1. Composing methods → [composing-methods.md](composing-methods.md)
Break long methods into small, well-named pieces that read like prose. **Extract Method is the single most important refactoring — master it first.** Urge to write a comment? Extract the block and use the comment as the method name. Also: Inline Method, Extract/Inline Variable, Replace Temp with Query, Split Temporary Variable, Replace Method with Method Object.

| Context | Transformation |
|---|---|
| Block with an explanatory comment | Extract Method (`// check eligibility` → `isEligible()`) |
| Temp used once | Inline Variable |
| Trivial delegating method | Inline Method |
| Method with many tangled locals | Replace Method with Method Object |

### 2. Moving features between objects → [moving-features.md](moving-features.md)
Put responsibilities where the data lives. Move Method/Field when one class uses more of another's features than its own; Extract Class when one class does two things (split along the axis of change); Inline Class when it does too little; Hide Delegate / Remove Middle Man for Law-of-Demeter tension (hide when the chain is unstable, remove when it's pure forwarding).

### 3. Organizing data → [organizing-data.md](organizing-data.md)
Replace raw primitives with objects that encapsulate behavior and enforce invariants. Replace Magic Number with Symbolic Constant (the simplest one — it names intent); Replace Data Value with Object (cures Primitive Obsession — `EmailAddress`, `Money`); Encapsulate Field / Encapsulate Collection (never expose raw fields or mutable internal lists); Replace Type Code with Subclasses (when the code affects behavior) or Strategy.

### 4. Simplifying conditional logic → [simplifying-conditionals.md](simplifying-conditionals.md)
Decompose Conditional (extract condition + branches into named methods); Consolidate Conditional Expression; Replace Nested Conditional with Guard Clauses (handle edge cases early and return, keep the main path unindented); **Replace Conditional with Polymorphism** (the gold standard for type-based conditionals); Introduce Special Case / Null Object; Introduce Assertion.

## When NOT to refactor

- The code is easier to **rewrite** than to refactor.
- There are **no tests** and adding them isn't feasible (characterization tests first, or don't touch it).
- The code will be **deleted or replaced soon** — polish on condemned code is waste.
- You'd be **optimizing** — refactor for clarity first, then profile, then tune the measured bottleneck. Don't conflate the two.

**Rule of Three:** tolerate duplication once, note it twice, refactor on the third occurrence. **Preparatory refactoring:** restructure to make a feature easy *before* adding it.

## Scoring (for "rate this" asks)

Rate structural quality 0–10: 10 = no obvious smells remain, each function does one thing, names reveal intent, duplication is eliminated, tests cover the refactored paths. Always give the current score and the specific transformations needed to reach 10.

## Common mistakes

| Mistake | Fix |
|---|---|
| Refactoring without tests | Write characterization tests first |
| Big-bang rewrite | Smallest possible steps, tests after each |
| Refactoring while adding features | Refactor (commit), then add feature (commit) |
| Extracting too many tiny methods | Each name must remove the need to read the body |
| Refactoring by instinct | Name the smell; apply its prescribed transformation |
| Refactoring doomed code | Check the code's lifespan justifies the investment |

## Further reading

- [*Refactoring: Improving the Design of Existing Code (2nd ed.)*](https://www.amazon.com/Refactoring-Improving-Existing-Addison-Wesley-Signature/dp/0134757599) — Martin Fowler (the catalog this flow distills)
- [*Working Effectively with Legacy Code*](https://www.amazon.com/Working-Effectively-Legacy-Michael-Feathers/dp/0131177052) — Michael Feathers (for code without tests)

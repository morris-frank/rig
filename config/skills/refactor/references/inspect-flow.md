# Inspect flow

Analyze a **single file** and identify every high-yielding structural best-practice issue in it. Tight output, most-yielding first. Use this when the ask is "go through *this file*" — not "what can we cut from the repo" (that's Simplify) or "where are the shallow modules" (that's Deepen). It's the right unit of work for a sweep where each file is scored independently (e.g. fan out one Inspect per file across a directory).

The concrete checklist below is Python-oriented — that's where it's sharpest — but the **high-yield gate** and the Structure/Resource/Maintainability categories apply to any language. Swap the language-specific footguns (async correctness, mutable defaults, bare `except`) for the target language's equivalents when inspecting non-Python code.

## The standard

Zero-tolerance structural cleanup toward canonical, best-practice code:

- Canonical, idiomatic code for the language and framework.
- No mixed abstractions, no bloat, no wrong abstractions.
- Unified style across sibling files (a sweep should leave them consistent).
- The "bare" version of each unit is the only important one — no over-engineering. (Lens check: this is the deletion test and the general-vs-special principle at file scope.)

## What "high-yielding" means

Each issue must qualify on **all three** criteria — if it fails any one, skip it, be ruthless:

| Criterion | Definition |
|---|---|
| **Impact** | Fixing it meaningfully improves correctness, maintainability, safety, or performance |
| **Structural** | It's about architecture/patterns, not style/formatting |
| **Fix cost** | Fixable in ≤5 lines with a clear before/after — high ROI |

## Scan categories (check the file against all, in order)

### 1. Correctness (bugs & footguns)
- Type safety: missing annotations on public API? Wrong return type?
- Async correctness: `time.sleep()` in async? Un-awaited coroutine? Missing `await`?
- Exception safety: bare `except:`? `except Exception` swallowing? Missing `finally` for cleanup?
- Mutability: mutable default args? Shared state that should be local?

### 2. Structure & patterns
- Wrong abstraction: a function/method doing 2+ unrelated things?
- Wrong pattern: sync where async expected? Class when a function suffices?
- Interface violation: deviating from the module/tool interface contract the siblings follow?
- Dependency: importing a whole module for one function? Circular-import risk?

### 3. Resource management
- Unclosed handles: file, socket, subprocess without a context manager?
- Temp state: temp files/dirs not cleaned up?
- Caching: unbounded cache growth? No TTL?

### 4. Performance (only if measurable)
- O(n²) where O(n) is trivial? Repeated computation in a hot path?
- Unnecessary I/O in sync code called frequently?

### 5. Maintainability
- Dead code: unreachable branches, unused params, commented-out code?
- Over-engineering: a config system for one value? An abstract factory for one impl?
- Magic numbers/strings: literals that should be named constants?

## Output format

For each issue, one bullet. If zero high-yielding issues, output exactly:

```
✅ Clean
```

Otherwise:

```
File: {path}

-  **{short issue name}** (line {N}, {category})
  Why: {1 sentence — the structural violation}
  Fix: {1 sentence — concrete before/after}

... (all issues found)
```

## Scoring guidance

| Issue type | Yield | Always include? |
|---|---|---|
| Type annotation missing on public method | Medium | ✅ if part of public API |
| Mutable default arg | High | ✅ always |
| bare `except:` | Critical | ✅ always |
| sync `time.sleep` in async path | Critical | ✅ always |
| Function doing 3+ things | High | ✅ if a clear refactor exists |
| Missing `await` | Critical | ✅ always |
| Not using a context manager for file I/O | Medium | ✅ if in a hot path |
| Unused import | Low | ❌ skip — style issue |
| Single-letter param name | Low | ❌ skip — style preference |

## Constraint

Keep output tight — roughly ≤200 tokens per file. If you find more issues than fit, keep only the highest-yielding. Omit anything you'd rate "Low" yield.

## Example (what this produces per file)

```
File: tools/weather.py

-  **Mutable default arg** (line 15, correctness)
  Why: `def get_weather(cache={})` shares state across calls, causing stale results.
  Fix: Change to `def get_weather(cache=None)` and initialize inside the function.

-  **bare except** (line 34, correctness)
  Why: `except:` catches `KeyboardInterrupt` and `SystemExit`, preventing clean shutdown.
  Fix: Change to `except Exception:` or catch the specific API error.

-  **sync call in async** (line 52, correctness)
  Why: `requests.get(url)` blocks the event loop in an `async def` method.
  Fix: Replace with `httpx.AsyncClient().get(url)` and `await` the result.
```

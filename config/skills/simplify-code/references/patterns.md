# Patterns: signals and examples

Concrete signals for the seven review dimensions, plus before/after examples and the rationalizations to reject. Each pattern is a signal, not a vague smell.

## Structural complexity

| Pattern | Signal | Simplification |
|---|---|---|
| Deep nesting (3+ levels) | Hard to follow control flow | Extract conditions into guard clauses / helpers |
| Long functions (50+ lines) | Multiple responsibilities | Split into focused, named functions |
| Nested ternaries | Requires a mental stack to parse | if/else chain, switch, or lookup table |
| Boolean parameter flags | `doThing(true, false, true)` | Options object or separate functions |
| Repeated conditionals | Same `if` check in several places | Extract to a named predicate |

## Naming and readability

| Pattern | Signal | Simplification |
|---|---|---|
| Generic names | `data`, `result`, `temp`, `val` | Rename to the content: `userProfile`, `validationErrors` |
| Abbreviated names | `usr`, `cfg`, `btn`, `evt` | Full words unless universal (`id`, `url`, `api`) |
| Misleading names | `get` that also mutates | Rename to actual behavior |
| "What" comments | `// increment counter` above `count++` | Delete — code is clear |
| "Why" comments | `// Retry: API is flaky under load` | Keep — carries intent code can't express |

## Redundancy

| Pattern | Signal | Simplification |
|---|---|---|
| Duplicated logic | Same 5+ lines in multiple places | Extract a shared function (≥3 call sites) |
| Dead code | Unreachable branches, unused vars, commented-out blocks | Remove after confirming truly dead |
| Useless wrapper | Adds no value | Inline; call the underlying function |
| Over-engineered pattern | Factory-for-a-factory, one-strategy strategy | Direct approach |
| Redundant type assertion | Cast to an already-inferred type | Remove |

## Language examples

### TypeScript / JavaScript

```typescript
// Unnecessary async wrapper
async function getUser(id: string): Promise<User> { return await userService.findById(id); }
// →
function getUser(id: string): Promise<User> { return userService.findById(id); }

// Manual array building → filter
const active: User[] = [];
for (const u of users) if (u.isActive) active.push(u);
// →
const active = users.filter((u) => u.isActive);

// Redundant boolean return
function isValid(s: string): boolean { if (s.length > 0 && s.length < 100) return true; return false; }
// →
function isValid(s: string): boolean { return s.length > 0 && s.length < 100; }
```

Note: prefer `??` over `||` when `0`/`''`/`false` are valid values — `||` changes behavior, which violates the preserve-behavior rule.

### Python

```python
# Verbose dict building → comprehension
result = {}
for item in items: result[item.id] = item.name
# →
result = {item.id: item.name for item in items}

# Nested conditionals → guard clauses
def process(data):
    if data is None: raise TypeError("Data is None")
    if not data.is_valid(): raise ValueError("Invalid data")
    if not data.has_permission(): raise PermissionError("No permission")
    return do_work(data)
```

### React / JSX

```tsx
// Branch-per-return → single return with derived values
function UserBadge({ user }: Props) {
  const variant = user.isAdmin ? 'admin' : 'default';
  const label = user.isAdmin ? 'Admin' : 'User';
  return <Badge variant={variant}>{label}</Badge>;
}
// Prop drilling / context: a judgment call — flag it, don't auto-refactor.
```

## Rationalizations to reject

| Rationalization | Reality |
|---|---|
| "It works, don't touch it" | Hard-to-read working code is hard to fix when it breaks. |
| "Fewer lines is always simpler" | A 1-line nested ternary isn't simpler than a 5-line if/else. Comprehension, not line count. |
| "I'll simplify this unrelated code too" | Unscoped edits make noisy diffs and risk regressions. Stay scoped. |
| "Types make it self-documenting" | Types document structure, not intent. A name explains *why*. |
| "This abstraction might be useful later" | Speculative abstraction is complexity without value. Re-add when a third call site appears. |
| "The author must have had a reason" | Maybe — check `git blame` (Chesterton's Fence). Often it's just residue of iteration under pressure. |
| "I'll refactor while adding the feature" | Separate them. Mixed changes are hard to review, revert, and trace. |

## Red flags (you probably broke something)

- A simplification that requires editing tests to pass → you changed behavior.
- "Simplified" code longer or harder to follow than the original.
- Renaming to personal preference rather than project convention.
- Removing error handling because it "looks cleaner."
- Simplifying code you don't fully understand.
- Batching many changes into one unreviewable commit.

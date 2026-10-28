---
name: mise-tasks
description: >-
  Clean up and align a repository's mise tasks to one fixed vocabulary: keep only
  the tasks a person or CI actually types, fold the rest into `check` or into
  plain scripts, and never shadow a mise builtin. Use when asked to tidy, reduce,
  rename, align or review mise tasks ("too many mise tasks", "do we need lint and
  test if check exists", "make the tasks match the other repos"), or when adding
  a task to a repo that already follows this. Not for the toolchain itself
  (`[tools]`, `mise.lock`) or for scaffolding a new repo.
---

# mise tasks

A task earns its place when a person or CI types it. Everything else is a step
inside another task, and steps are scripts, not tasks.

## Vocabulary

Use these names and no synonyms. A repo has the subset it needs, in this order
in `mise.toml`:

| task | what it is | folds in |
|---|---|---|
| `dev` | local loop, hot reload; `--built` serves the production build instead | `serve`, `preview`, `start`, `watch` |
| `build` | everything the shipped output is made from, incl. typecheck and generators that can run here | `typecheck`, `generate`, `harvest:*`, `render-*`, `bake` |
| `check` | everything CI runs; the definition of done | `lint`, `test`, `hooks`, `secrets`, `fmt:check`, `audit`, `e2e` |
| `publish` | upload built files somewhere they are served | `sync`, `upload`, `release` |
| `deploy` | roll out a running service | `ship`, `push` |
| `<noun>:<verb>` | a domain job a person runs by hand, e.g. `pea:refresh`, `fetch:idaho` | — |

- **Cold start is `mise install`, not a task.** `install`, `fmt`, `secrets`,
  `hooks`, `deps`, `generate`, `doctor`, `sync`, `watch`, `lock`, `prune`,
  `bootstrap`, `run`, `exec`, `test-tool` and the rest are mise builtins: a task
  of that name is only reachable as `mise run <name>`, and `mise <name>` silently
  does something else. Put dependency and git-hook installation in mise's
  postinstall hook so `mise install` alone brings a clone up:
  ```toml
  [hooks]
  postinstall = ["pnpm install --frozen-lockfile", "prek install"]
  ```
  Drop `setup` and `install` tasks. Keep `setup` only if cold start needs
  something `mise install` cannot do (a sign-in, a vault checkout); say what in
  its description.
- **No `fmt` / `lint` / `test` / `hooks` / `secrets` / `typecheck` tasks.**
  Formatting runs as prek hooks on commit; `check` runs prek over the whole
  repo, the whole-tree gitleaks scan and the tests directly. CI calls `check`,
  or the underlying commands (`pnpm test`, `prek run --all-files`), never a task
  that only exists for CI.
- **Both sides of one action are one task with a flag**, never two tasks:
  `dev --built`, `publish --hub-only`. Use mise's `usage` spec; the flag arrives
  as `usage_<name>`:
  ```toml
  [tasks.dev]
  usage = 'flag "--built" help="Serve the built dist/"'
  run = 'if [ "${usage_built:-false}" = true ]; then mise run build && pnpm vite preview; else pnpm vite; fi'
  ```
- Names are lowercase; a domain task is `noun:verb`, never `verb-noun` or
  `noun-verb`.

## Procedure

1. **Inventory.** `mise tasks`, then for each task find every caller:
   `grep -rn "mise run <task>\|mise <task>"` across docs, CI workflows,
   `.pre-commit-config.yaml`, scripts, agent allowlists (`--allowedTools`) and
   code comments. Run `mise --help` for this mise version's builtins.
2. **Classify** each task: typed by a person or CI (keep, rename to the
   vocabulary), called only by another task (inline into it, or call its
   `scripts/<name>.sh` directly), or unused (delete). Present the before/after
   list in one table before editing when more than renames are involved.
3. **Edit `mise.toml`.** Inline the folded commands into `check`/`build`; keep
   any comment that explains ordering (e.g. build before hooks). Keep scripts
   that tasks called; only the task entry goes.
4. **Repoint every caller** found in step 1. Two traps:
   - A prek hook must call `scripts/<x>.sh`, never `mise run check` or a task
     that runs prek — that recurses.
   - Agent allowlists name the exact command (`Bash(scripts/render-readme.sh:*)`).
   Update the repo's command table in AGENTS.md/CLAUDE.md/README to the new list,
   and reword comments like "`mise run lint` fails on …" to the task that now
   does it.
5. **Verify.** `mise tasks` shows only the vocabulary; `mise run check` is
   green; `grep -rn "mise run <removed>"` is empty outside generated or vendored
   content (leave those, and say so). Commit following the repo's own rules.

## Report

Lead with the final task list. Then one line per fold or rename, and anything
left behind on purpose (a generated page naming an old task, a `setup` kept and
why). No narration of the edits.

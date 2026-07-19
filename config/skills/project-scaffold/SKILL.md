---
name: project-scaffold
description: Scaffold a new project (or retrofit an existing one) with Maurice's repo infrastructure conventions — git config files, mise as toolchain owner, prek git hooks, a single GitHub Actions CI gate, uv for Python / pnpm for Node, secrets via gitignored dotenv, and AGENTS.md/CLAUDE.md. Use when starting a new repo, "set up a project like luigi", "add mise/hooks/CI to this repo", or bootstrapping tooling for a fresh codebase. Not about code style or in-repo architecture — only the scaffolding layer.
---

# Project scaffolding

How to stand up the infrastructure layer of a new repo. This is **not a rigid
template** — it's a set of decisions with known-good answers, distilled from the
`luigi` monorepo (`~/code/morris-frank/luigi`). Adapt each piece to the project;
skip pieces that don't apply (a pure-Node repo needs no uv; a throwaway
experiment may need only git + mise). When in doubt, open luigi and read the
actual files — every config there carries comments explaining *why*.

## Governing principles

Apply these before copying any snippet; they decide most questions on their own:

1. **mise is the single source of truth for the toolchain.** Every binary the
   repo needs (linters, runtimes, scanners) is declared in `mise.toml` and
   version-locked in a committed `mise.lock`. Hooks and CI call the same
   binaries — versions are never duplicated into hook configs or workflows.
2. **One definition of checks, run in three places.** The prek hook config *is*
   the lint/format gate. It runs per-file at commit, tests-only at push, and
   whole-repo in CI. Never write a CI lint step that differs from the hook.
3. **One-command cold start.** `mise run setup` must take a fresh clone to
   installed-and-verified. If setup needs a README paragraph, the scaffold is
   wrong.
4. **Lockfiles are the source of truth for installs; re-locking is a deliberate,
   reviewed act.** CI installs frozen (`uv sync --frozen`,
   `pnpm install --frozen-lockfile`) and never re-resolves.
5. **Secrets come from the environment**, auto-loaded by mise from a gitignored
   `.env` / `.env.local`, documented in a committed `.env.example`. Scanned by
   gitleaks at commit and in CI.
6. **Configs are self-documenting.** Every non-obvious line in a config file
   gets a comment saying why it's there — the config is the documentation.
7. **Tasks over raw commands.** Anything you'd type twice becomes a
   `mise` task (`mise run check`, `mise run fmt`). The README and CI reference
   tasks, not command strings.

## Scaffolding order

Work through these in order; each section says what to create and which
decisions to make. For a retrofit, diff the existing repo against this list.

### 1. git + editor baseline

Create four files:

- **`.gitignore`** — language caches/venvs, `.DS_Store`, `dist/`/`build/`,
  tool caches (`.ruff_cache/`, `.pytest_cache/`, `.mise/`), and **always**
  `.env` + `.env.local`.
- **`.gitattributes`** — normalize line endings and mark lockfiles generated:

  ```gitattributes
  # Normalize to LF regardless of OS — keeps scripts runnable, kills diff noise.
  * text=auto eol=lf
  *.sh text eol=lf
  # Lockfiles are generated; treat as such (cleaner diffs/reviews).
  uv.lock linguist-generated=true
  mise.lock linguist-generated=true
  pnpm-lock.yaml linguist-generated=true
  ```

- **`.editorconfig`** — `root = true`; utf-8, LF, final newline, trim trailing
  whitespace; 4-space indent default, 2 for `{yml,yaml,toml,json}`, tabs for
  shell, and keep trailing whitespace in `*.md`. Rationale: converge editors
  *before* formatters even run.
- Default branch `main`. Commit the scaffold as the first commit before any code.

### 2. mise — toolchain + tasks

`mise.toml` at the root. Decisions to make: which tools the project needs, and
what the task vocabulary is. Structure (from luigi, trim to fit):

```toml
# mise is the single source of truth for the toolchain.
# Exact resolved versions are recorded in mise.lock (committed).
min_version = "<current mise version>"   # refuse to run with an older mise

[settings]
lockfile = true                          # write mise.lock for reproducibility

[tools]
# Pin majors/minors; "latest" only for pre-1.0 tools where churn is expected
# (mark those with a comment). Examples:
uv = "0.11"
ruff = "0.15"
node = "26"
pnpm = "10"          # node projects
gitleaks = "latest"
prek = "latest"      # fast Rust drop-in for pre-commit

[env]
UV_PROJECT_ENVIRONMENT = ".venv"         # python: keep the venv at repo root
_.file = [".env", ".env.local"]          # auto-load secrets for every tool
_.path = ["./scripts"]                   # if the repo has runnable scripts
```

**Standard task vocabulary** — keep these names even if the bodies differ, so
every repo answers to the same commands:

| task | meaning |
|---|---|
| `setup` | cold start: `mise install` → frozen dependency sync → `prek install` (+ `-t pre-push`) → `mise run check` |
| `install` | dependency sync + hook install (no verify) |
| `lint` / `fmt` / `typecheck` / `test` | the individual gates |
| `check` | **everything CI runs**: lint + format-check + typecheck + tests. The definition of done. |
| `hooks` | `prek run --all-files` |
| `audit` | dependency vulnerability scan (osv-scanner reads the lockfile) |
| `secrets` | `gitleaks dir . --redact --verbose` |

Commit `mise.lock`.

### 3. Git hooks — prek

Use **prek** (installed via mise) with a `.pre-commit-config.yaml`. The two
rules that matter:

- **Local hooks with `language: system`** so hooks call the mise-managed
  binaries — tool versions stay in `mise.toml`, never duplicated in the hook
  config. Only use upstream `repo:` entries for the generic file hygiene hooks
  (`trailing-whitespace`, `end-of-file-fixer`, `check-yaml`, `check-toml`,
  `check-merge-conflict`, `check-added-large-files`).
- **Set `default_stages: [pre-commit]`** at the top, or hooks without explicit
  stages also fire on push.

Stage split (deliberate, don't collapse it):

- **pre-commit**: fast, per-file static checks — format, lint `--fix`,
  typecheck, shellcheck/shfmt if shell exists, and `gitleaks git --staged
  --redact --verbose` (secret scan on what's actually being committed).
- **pre-push**: *only* the test suite (`stages: [pre-push]`, `always_run: true`,
  entry `mise run test`). Commit hooks already did the static checks; don't
  repeat them. CI is the whole-repo backstop.

Hook install happens inside `mise run setup` / `install`
(`prek install && prek install -t pre-push`) — never a manual step.

### 4. GitHub Actions — one CI workflow

One file, `.github/workflows/ci.yml`, on `push: branches: [main]` +
`pull_request`. The shape:

```yaml
jobs:
  check:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v4
      # Installs the exact toolchain from mise.toml/mise.lock — same as local.
      - uses: jdx/mise-action@v2
        with: { cache: true }
      - run: uv sync --frozen --all-packages        # or pnpm install --frozen-lockfile
      # The prek hooks ARE the lint gate — one definition, run identically here.
      - run: prek run --all-files --show-diff-on-failure
      - run: mise run test
      - run: gitleaks dir . --redact --verbose      # backstop to the commit hook
      - run: mise run audit                         # dependency vulns vs the lock
```

Notes carried from luigi:

- Use `--frozen`, not `--locked`, for uv: with an `exclude-newer` cooldown the
  lock would eventually look "stale" and break CI with no code change.
- A pre-1.0 typechecker (e.g. `ty`) runs as its own step with
  `continue-on-error: true` and is `SKIP`ped inside the prek step — visible but
  not blocking.
- No matrix, no separate lint/test jobs, no reusable-workflow ceremony until the
  project actually needs it.

### 5. Python — uv

- **`.python-version`** at the root (e.g. `3.13`); uv owns the interpreter.
- Root **`pyproject.toml`**. Decision: single package or workspace? For a
  monorepo of tools, make the root a *virtual* workspace (a `[tool.uv]` +
  `[tool.uv.workspace] members = [...]` root with **no** `[project]` table, so
  nothing at the root gets built/published) and keep shared tool config + dev
  deps there. For a single app/library, a normal `[project]` table is fine —
  same principles apply.
- Guard-rails worth copying verbatim:

  ```toml
  [tool.uv]
  required-version = ">=0.11,<0.12"   # enforce the uv major that made the lock
  # Dependency cooldown: never resolve a release younger than this. Supply-chain
  # safety margin (malicious releases usually get yanked within days). Sliding
  # window — reproducibility still comes from uv.lock + `uv sync --frozen`.
  exclude-newer = "2 weeks ago"
  ```

- Shared `[tool.ruff]` / pytest config at the root: `--strict-markers
  --strict-config` for pytest; ruff `select` including `S` (bandit rules, so no
  separate SAST tool) — per-file-ignore `S101` under `tests/`.
- New deps only via `uv add` (the lock updates); never hand-edit `uv.lock`.
  Commit the lock.

### 6. Node — pnpm

(Luigi is Python-first; these are the same principles mapped over.)

- Pin `node` and `pnpm` in `mise.toml` — mise owns them, not corepack/nvm.
- Set `"packageManager": "pnpm@<version>"` in `package.json` so non-mise
  entrypoints agree, and commit `pnpm-lock.yaml` (marked `linguist-generated`).
- CI and `setup` install with `pnpm install --frozen-lockfile`.
- Mise tasks wrap the package scripts (`run = "pnpm run lint"` etc.) so the
  repo-wide vocabulary (`mise run check`) stays identical across languages.
- Monorepo → `pnpm-workspace.yaml`; same virtual-root idea as the uv workspace.

### 7. Secrets & supply chain

- **`.env.example`** committed, exhaustively documenting every key any tool
  reads, grouped by consumer, with comments. `.env`/`.env.local` gitignored and
  auto-loaded by mise (`_.file`). Code reads `os.environ` /`process.env` and
  fails with a clear message when a required key is missing — no config
  frameworks.
- **gitleaks** in three places: pre-commit hook (staged files), `mise run
  secrets` (working tree, on demand), CI (checked-out tree, backstop). If a
  test fixture trips it, add a **narrow** allowlist in `.gitleaks.toml`
  (specific regex + path-scoped to `tests/`), with a comment explaining it.
- **osv-scanner** (`mise run audit`) reads the lockfile natively. Suppressions
  go in `osv-scanner.toml`, scoped to exact name+version+ecosystem, each with a
  `reason` and a re-evaluation note.

### 8. AGENTS.md / CLAUDE.md

- Write **one** working agreement and keep `AGENTS.md` and `CLAUDE.md`
  byte-identical (copy or symlink; luigi keeps two identical files). It is the
  contract for humans *and* agents.
- Content: golden rules (numbered, opinionated, with rationale), layout map,
  naming conventions, the workflow commands (`mise run setup/check/...`), and a
  **definition of done** ("`mise run check` is green, new logic has a direct
  test, deps added via `uv add`/`pnpm add`").
- Keep it about *this repo's* contracts, not generic advice. If a rule doesn't
  change what someone would do, cut it.

### 9. Optional extras (add when earned, not by default)

- `scripts/` for standalone PEP 723 scripts with their own inline deps
  (isolated envs; excluded from the workspace typechecker).
- A `mise run new-<thing>` scaffolding task once the repo grows a repeated
  internal shape (luigi: `mise run new-tool <name>` runs a plain Python
  scaffolder — no template engine).
- `docs/` with Obsidian-friendly YAML frontmatter (`date` at minimum) if the
  repo's docs should browse as a vault.
- `.claude/settings.local.json` stays personal/gitignored; repo-level agent
  skills can live in `.agents/skills/` symlinked into `.claude/skills/`.

## Retrofit checklist

For an existing repo, check in this order and add what's missing:
`.gitattributes` LF policy → `mise.toml` + lock (move ad-hoc tool installs into
it) → task vocabulary (`setup`/`check` first) → prek hooks → single `ci.yml` on
mise-action → frozen installs in CI → `.env.example` + gitleaks →
AGENTS.md/CLAUDE.md. Don't churn things that already work under different but
equivalent tooling unless asked — the goal is the principles, not the exact
binaries.

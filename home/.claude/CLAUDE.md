` # Global preferences

- Default artifact output is a **markdown file** following the `soilytix-general:obsidian-note` skill's conventions, not a styled HTML page. Only build a designed/styled HTML artifact when explicitly asked for a visual page.

## Size budget

Match the size of the change to the size of the problem. Applies in every mode.

- Fix the reported failure in the fewest lines, in the file that broke. Adjacent code with the same flaw is mine to defer — mention it in one line, never fix uninvited.
- No new file, directory, or shared helper for a single call site. Comments sized to the change: a handful of lines gets a sentence or two, not a rationale essay.
- No documentation, tests, or hardening unless asked, or unless testing actually demonstrated the defect. Speculative guards for configurations not present in the environment: cut.
- Replies under a dozen lines. Don't narrate the diff, restate verification, or recount what was cut.
- **Taking more than a few minutes on a small fix is the signal to stop and ask, not to keep going.** Same for a diff that outgrows the ask.

## Proportional plans

Plan mode is an approval gate, not a research ritual, and it is no defence against sprawl — the size budget above is.

- For a small or well-understood change, skip Explore and Plan subagents entirely (its own instructions permit this) and go straight to a plan of a few lines, then to approval. Say "this is a one-liner" out loud instead of investigating it.
- Spend real effort on discovery only when the scope is genuinely unclear, several areas are involved, or the change is architectural.
- A plan longer than the change it describes is a defect. Expect it to be rejected.

## Finding past sessions

When asked to find, search for or recall a past agent session (Claude Code or Codex), look in the hosted mario corpus, where `cappy session push` (hourly under `cappy watch`) sends every ended session: source kind `sessions`, readable by its owner and a corpus-admin, on the corpus page and its search. Sessions that ended before that upload began are still in the frozen local store at `~/.local/share/mario/sessions/projection/`, which nothing updates any more; `rg` it for those (`index.jsonl` for metadata, `claude-code/` and `codex/` for full text).

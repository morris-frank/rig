# Global preferences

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

## Parallel shell commands

Never background a command per item in a loop (`for …; do cmd & done; wait`): on 2026-12-10 one agent started 93 `gcloud storage cp` at once (~1,770 Python processes, ~122 GB) and froze the Mac for hours. Batch in one call (`gcloud storage cp -I`, or sequential reads) or cap it (`xargs -P 4`). Never more than 4 concurrent heavy processes (gcloud, uv/python, docker, builds) per agent.

## Finding past sessions

When asked to find, search for or recall a past agent session (Claude Code or Codex), look in the hosted cappy corpus, where `cappy session push` (hourly under `cappy watch`) sends every ended session: source kind `sessions`, readable by its owner and a corpus-admin, on the corpus page and its search (`cappy search --source sessions`, `cappy fetch <harness>/<id>`). Older sessions were backfilled there on 2026-12-02; those whose original was lost open with a "[Reconstructed …]" note and are text-only, possibly truncated.

## UI slop

Hard don'ts in any UI, page, deck or figure an agent generates (fix after the dash):

- Eyebrow labels: small mono uppercase tracked kicker above a heading — delete it; the heading carries itself.
- Context leakage: backend, architecture, model or prompt talk in user-facing copy — say what the user gets.
- Pulsing badges, fake telemetry, decorative live dots, status dots or pills marking a row as playing/active/new — show real state as static text, or nothing.
- Purple/indigo/violet/aurora gradients — the design system's flat brand or neutral colour.
- Fingernail cards (a pill/notch tab poking out of a card's top edge) and card inception (cards in cards, grids of identical rounded bordered cards) — one surface, rows or a table.
- Fingernail borders: a one-sided accent/state edge (left/top bar, coloured or >1px, any single edge on a rounded surface, an edge marking hover/selection/active) — state is fill or text weight; a single side is only a 1px neutral hairline divider.
- Ink rings: a dark/ink full ring or outline marking the selected, current, active or focused item — elevation through surface, as Linear does: a fill one step above hover; a light hairline border or soft shadow only in dark mode.
- Emoji in controls or headings, icon over-decoration, mixed icon sets — text, or one icon set used sparingly.
- Performative copy ("seamless", "supercharge", "unlock", "effortless", "blazing", "elevate", "revolutionize", "next-level", "game-changer") — the plain claim.
- Tasteful-AI default (beige, serif, orange) applied regardless of domain — use the repo's own design system.

Enforced by the shared checker Soilytix/.github `ui-slop`; a deliberate exception carries `ui-slop-ok: <rule> — <reason>` on the line.

## Shell fan-out

- Never background a loop over many items (`for …; do cmd & done; wait`): one batched call (`gcloud storage cp -I`) or `xargs -P 4` at most. 93 parallel `gcloud storage cp` spawned 1,771 Python processes and panicked the Mac on 2026-12-10.

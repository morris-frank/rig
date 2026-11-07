---
name: log-session
description: Save the current Claude Code session with a short overview and full transcript in the vault's sessions/ folder and link it from today's Obsidian daily note.
disable-model-invocation: true
---

Write a Markdown overview of the conversation up to the logging request.

- `## Summary` — describe what the user asked and what came out of it in 2–3 sentences.
- `## Decisions` — list choices actually made. Keep proposals tentative.
- `## Open items` — use unchecked boxes for outstanding work or questions.
- `## Outputs` — link files, PRs, issues, or published artifacts produced during the session.

Omit empty sections. Pass the overview to `log-session --overview-stdin` through a quoted Bash heredoc so Markdown is preserved literally. If the user supplied a title, pass it as a quoted argument after the flag. The command writes the overview and transcript together. Run it once and reply with its output only.

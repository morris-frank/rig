# Morris Frank Workflows

This repository is a plugin root for Codex, Claude Code, and Cursor. It packages reusable skills and specialist agents for coding, design, research, interviewing, and transcript analysis.

## Included assets

- `skills/` contains the portable skill catalog used by plugin-aware coding agents.
- `agents/` contains specialist subagents for review and conversation-analysis tasks.
- `assets/logo.svg` provides marketplace branding.
- `marketplace.json` is a local single-plugin marketplace manifest for testing or distribution workflows that expect a catalog file.

## Main skills

- `code-review`
- `deep-dive`
- `deep-interview`
- `design-taste-frontend`
- `idea-refine`
- `interview-me`
- `mental-modal`
- `narrate-voice-note`
- `author-psychological-profiling`
- `scientific-problem-selection`
- `simplify-code`

## Main agents

- `best-practice`
- `conversation-analyzer`

## Notes

- Codex reads `.codex-plugin/plugin.json` and the `skills/` directory.
- Claude Code and Cursor also load `agents/` from the plugin root.
- The original `_inbox/` directory is kept as raw source material; the canonical plugin assets now live under `skills/` and `agents/`.

# morris-frank plugin

A Claude plugin bundling the skills and agents from this config repo so they can
be installed together in Claude Code.

## What's inside

- **Skills** — `plugin/skills` → symlink to `home/.config/skills`
- **Agents** — `plugin/agents` → symlink to `home/.config/agents`

The symlinks keep `home/.config/` as the single source of truth (the same files
are also linked into `~/.claude` and `~/.codex`). The plugin reuses them rather
than duplicating. The `.system/` skills directory is local-only and is excluded
from the published bundle.

## Install

Claude Code, with the repo root as a plugin marketplace
(`.claude-plugin/marketplace.json`):

```
claude plugin marketplace add <repo-root>
claude plugin install morris-frank@morris-frank-config
```

## Editing

Edit skills and agents in `home/.config/skills/` and `home/.config/agents/` as
usual — the plugin picks up changes through the symlinks.

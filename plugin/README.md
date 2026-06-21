# morris-frank plugin

A Claude plugin bundling the skills and agents from this config repo so they can
be installed together in Claude CoWork (and Claude Code).

## What's inside

- **Skills** — `plugin/skills` → symlink to `home/.config/skills`
- **Agents** — `plugin/agents` → symlink to `home/.config/agents`

The symlinks keep `home/.config/` as the single source of truth (the same files
are also linked into `~/.claude` and `~/.codex`). The plugin reuses them rather
than duplicating. The `.system/` skills directory is local-only and is excluded
from the published bundle.

## Install

### CoWork (file install)

```bash
maurice cowork
```

Builds `dist/morris-frank.plugin` (a self-contained bundle with all symlinks
dereferenced into real files) and reveals it in Finder. Open that file in
Claude CoWork and accept the plugin.

### Claude Code (marketplace install)

```bash
maurice claude
```

Registers the repo root as a plugin marketplace
(`.claude-plugin/marketplace.json`) and installs the plugin via the `claude`
CLI. Equivalent to running by hand:

```
claude plugin marketplace add <repo-root>
claude plugin install morris-frank@morris-frank-config
```

## Editing

Edit skills and agents in `home/.config/skills/` and `home/.config/agents/` as
usual — the plugin picks up changes through the symlinks. Re-run
`scripts/build-plugin.sh` to produce a fresh `.plugin` for CoWork.

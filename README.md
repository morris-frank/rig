```bash
curl -fsSL https://raw.githubusercontent.com/morris-frank/.config/main/home/.local/bin/maurice.sh | bash -s -- bootstrap
```

That bootstrap clones or updates the checkout at `$HOME/.config/maurice`, then links the managed `~/.local/bin` tools, including `maurice` itself.

Notable managed bins include `stt`, an AssemblyAI-based speech-to-text CLI that writes a single Obsidian-friendly Markdown note with YAML frontmatter metadata.

The managed home tree also exposes shared skills and agents through `~/.config/{skills,agents}` and links the matching Codex, Claude, and Cursor discovery paths back to that shared content.

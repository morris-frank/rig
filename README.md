```bash
curl -fsSL https://raw.githubusercontent.com/morris-frank/.config/main/home/.local/bin/maurice | bash -s -- bootstrap
```

That bootstrap clones or updates the checkout at `$HOME/.config/maurice`, then links the managed `~/.local/bin` tools, including `maurice` itself.

The managed home tree also exposes shared skills and agents through `~/.config/{skills,agents}` and links the matching Codex, Claude, and Cursor discovery paths back to that shared content.

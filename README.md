```bash
curl -fsSL https://raw.githubusercontent.com/morris-frank/.config/main/home/.local/bin/maurice | bash -s -- bootstrap
```

That bootstrap clones or updates the checkout at `$HOME/.config/maurice`, then links the managed `~/.local/bin` tools, including `maurice` itself.

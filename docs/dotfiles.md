# Managed Dotfiles

The repo now installs into `~/.config/maurice` and manages a small macOS-focused set of dotfiles from there.

## Managed now

- `~/.local/bin/*` from the integrated personal bin repo
- `~/.zshrc`
- `~/.zprofile`
- `~/.gitconfig`
- `~/.gitignore`
- `~/.config/git/ignore`
- `~/.config/karabiner/karabiner.json`

The repository mirrors target paths under `home/`, so XDG-style files live under `home/.config/...`.

Linking is inferred from the `home/` tree itself. Each regular file under `home/` is mapped onto `$HOME/<relative path>`, except `*.md` sidecars, which are treated as documentation only and are never linked.

The tracked contents of the former `~/.local/bin` repo now live under `home/.local/bin/` verbatim. `install.sh` links that subtree automatically so the managed scripts are available immediately after install or update. The broader `links apply` flow remains available for the rest of the dotfiles.

## Good next candidates

- `~/.editorconfig`
- `~/.tmux.conf`
- `~/.Brewfile`
- `~/.hushlogin`
- `~/.config/ghostty/config`
- `~/.config/starship.toml`
- `~/.config/nvim/`

The installer is intentionally separate from `links apply`, so the repo can be seeded and reviewed before any live dotfiles are switched to symlinks. `links apply` prompts for each proposed symlink and accepts the default choice with Enter.

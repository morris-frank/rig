# ~/.local/bin

Personal CLI tools managed from this repo.

Shared helpers: `_cli-common.sh` (bash, gum-backed), `_cli_ui.py` (Python, gum-backed).

Core dependency: `gum` is the shared interface layer for prompts, theming, and spinners across managed CLIs.

---

## General & System Utilities

### backup

```bash
backup [--media] [--local] [--all] [-v] [-y]
```

---

### ffmpeg-mobile-xsmall

```bash
ffmpeg-mobile-xsmall [-y] [-v] [--trash] [--pixel] [dir]
```

- `--trash`: deletes originals after a successful encode.
- `--pixel`: optimizes for Google Pixel.

---

### macos-block-updates

```bash
macos-block-updates [-y]
```

---

### transcribe

```bash
transcribe [-v] <audio> [output_basename]
```

- Environment: `OPENAI_API_KEY`
- Outputs: `.txt`, `.json` (and a `.parts/` directory when chunked)

---

### stt

```bash
stt [options] <audio-or-url> [output.md]
```

- Environment: `ASSEMBLYAI_API_KEY`
- Output: one Obsidian-friendly Markdown note with YAML frontmatter metadata
- Supports AssemblyAI transcription plus optional diarization, custom formatting, entity detection, key phrases, sentiment analysis, topic detection, speaker identification, summaries, and chapter summaries

Example:

```bash
stt meeting.m4a --diarize --summarize --auto-chapters --key-phrases --topic-detection
```

---

### context-tag

```bash
context-tag <path> [path ...]    # file or directory (recursive); skips already-tagged
context-tag .
```

- Requires: `llm`, `tag`

---

## 📝 Notion Utilities

### notion-icon

```bash
notion-icon <concept words...>
```

---

### notion-import-csv

```bash
notion-import-csv <csv_path> [--db-title TITLE] [--rate-sleep SEC] [--dry-run]
```

- Schema inference: maps CSV columns to `select`, `multi_select`, `checkbox`, `url`, `number`, or `rich_text`.
- Environment: `NOTION_TOKEN`

---

## Git Workflows

### maurice

```bash
maurice bootstrap [--link]
maurice doctor [all|zsh|brew|bins|links|ui]
maurice investigate bins
maurice links list|apply
maurice bins list|apply
```

- `bootstrap`: clones or updates the dotfiles checkout, then links the managed bin tools.
- `doctor ui`: verifies `gum` availability and reports whether each managed CLI is on the shared shell or Python UI path.
- `investigate bins`: prints the current inventory of managed bin commands, runtime kind, and UI contract.
- `links`: manages the wider `home/` symlink set.
- `bins`: manages only the `home/.local/bin` tool links.

---

### git-go

```bash
git-go [-y]
```

- Inside a git repository: stages and commits via `git-go-commit`.
- First detects `bare` / `node` / `python`, ensures the matching runtime exists, activates it for the shell process, then sources repo-local `.env` when present.
- With a remote configured, it fetches before offering a push and only prompts or auto-pushes when the current branch is actually ahead.
- With nothing to commit or push, it prints a styled status summary instead of running a no-op push.
- Outside one: prompts to initialize via `git-go-init`.
- Details and flow diagram: [`GIT-GO.md`](GIT-GO.md).

---

### git-go-commit

```bash
git-go-commit [-y] [-n]
```

- `-y`: commits without confirmation.
- `-n`: prints the suggested message only.
- Auto-stages tracked and untracked changes when nothing is staged, then fetches before deciding whether a post-commit push is needed.
- Requires: `llm` CLI, a git repository, staged changes.

---

### git-go-init

```bash
git-go-init [-y]
```

- Appends the global gitignore `~/.config/git/ignore` to `.gitignore`.
- Prompts for `bare`, `node`, or `python` repo setup.
- Creates an initial `README.md` named for the repository.
- Optionally sets up a Python `mamba` environment or a Node environment via `mise`, through `git-go-env`.
- Creates a single bootstrap commit after initialization.
- Optionally creates a GitHub repository via `gh repo create` (owner list: personal account first, then orgs).
- Requires: `gh` CLI (authenticated) when creating the remote.

---

### git-go-env

Detects whether the current repo is `node`, `python`, or mixed, activates an existing runtime, or offers to create one. On successful activation or setup it also sources repo-local `.env` when present. Declines are remembered with `.no-env`, `.no-python-env`, or `.no-node-env` lock files in the repo.

```bash
git-go-env [-f] [-q] [-y] [--runtime python|node] [-n NAME] [--print-activate] [--activate-existing]
source git-go-env --runtime python   # activate in shell
```

---

### git-lineage-import

Imports a legacy folder of archives into a git repository as date-ordered commits.

```bash
git-lineage-import [--max-size-mb <n>] [--append|--replace] [--dry-run] [-y] [-q|-v]
```

- Files named `yyyy-mm-dd...` are committed individually in chronological order.
- Undated files are committed together in a final "as of now" commit.
- Files above the size limit (default 25MB) are skipped.

---

### git-blame-share

Shows line counts and contribution share by author email, via `git blame`.

```bash
git-blame-share <email> [email ...] [rev]
```

---

### git-fix-all-nighter

Retimes commits from the last 24 hours that fell in the local night window.

```bash
git-fix-all-nighter [-v] [-y] <repo>
```

- Environment: `LOCAL_TZ` (defaults to `Europe/Amsterdam`)
- Requires: `git-filter-repo` on `PATH`

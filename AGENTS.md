# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## What this repo is

Personal dotfiles and tooling for Maurice Frank. `home/` mirrors `$HOME` — every file in it is symlinked into the real home directory by `maurice apply`. The repo also contains a Claude Code plugin that bundles the skills and agents from `home/.config/skills/` and `home/.config/agents/`.

## Git workflow authorization

This repo is single-maintainer with no PR review process for routine work. Unless told otherwise for a specific task, an AI assistant working here is authorized to act without pausing for confirmation:

- **Typical changes** (new scripts, docs, config, small fixes) — commit and push directly to `main`.
- **Larger or riskier changes to files or code** (broad refactors, changes spanning multiple systems, anything that would benefit from review before landing) — open a PR instead of pushing straight to `main`, and open it automatically rather than asking first.

This is standing authorization for commit/push/PR-open on ordinary work; it does not cover destructive operations (force-push, history rewrites, branch/worktree deletion beyond what `git-go-prune` already does automatically for closed PRs) — those still need explicit confirmation each time.

## Core commands

```bash
# Manage dotfiles
maurice list              # show symlink status for all tracked files
maurice apply             # create / repair symlinks in $HOME
maurice add <file>        # track a new dotfile (copies into home/, replaces with symlink)
maurice doctor            # full system health check (zsh, brew, links, ui)
maurice doctor links      # link status only

# Build and install the Claude plugin
maurice cowork            # build dist/morris-frank.plugin for Claude CoWork
maurice claude            # register marketplace + install via claude CLI

# Bootstrap (fresh machine)
maurice init              # clone repo and apply all symlinks

# Daily git workflow (also via the `m` shell function)
maurice commit            # auto-stage, generate a Conventional Commit message via `llm`, commit, push — `m c`
maurice status            # fzf-pick a repo under ~/code/<owner>/ and cd into it — `m s`

# Run a skill on text (skill body = system prompt; stdout + sidecars)
skill                                      # multiline input, pick skill
skill phrasing                             # multiline input
skill phrasing -f myfile.md                # file input
skill -f myfile.md phrasing writing        # multi-skill chain on a file
skill list                                 # list skills (TTY: name + description)
cat notes.md | skill phrasing              # pipe-friendly
cat notes.md | skill phrasing writing      # positional skills = in-process chain
cat notes.md | skill phrasing | skill writing   # pipe chain (separate sidecars each)

# Speak a text file (see "text-to-speech" below)
text-to-speech brief.txt                                  # default provider, one voice
text-to-speech brief.txt -p gemini --voice Kore           # pick provider and voice
text-to-speech chat.txt --speaker Alice=af_heart --speaker Bob=am_adam
text-to-speech --list-voices -p elevenlabs                # what can I use?
text-to-speech brief.txt --dry-run                        # plan only, no API call

# Send a Telegram message (see "telegram-send" below)
echo "deploy finished" | telegram-send                    # stdin — the main path
telegram-send "build failed on main"                      # positional
telegram-send -f report.md --markdown                     # file body, formatted
telegram-send --voice brief.mp3                            # send a voice message
telegram-send --setup                                     # first run: token + chat id
```

## Linting / pre-commit

```bash
pre-commit run --all-files          # run all hooks
pre-commit run shellcheck           # shellcheck only
pre-commit run betterleaks          # secrets scanner only
```

Hooks:
- **betterleaks** — secrets scanner on every commit
- **shellcheck** — error-level only, runs on `home/.local/bin/*.sh`

## Architecture

### Dotfile management

`home/` is the single source of truth. `maurice apply` walks every file under `home/` and creates an absolute symlink from `$HOME/<rel-path>` → `<repo>/home/<rel-path>`. Files ignored by git are not linked.

**Naming rule for `home/.local/bin/`**: extensions are stripped on link (e.g. `git-go.sh` → `~/.local/bin/git-go`, `stt.py` → `~/.local/bin/stt`). Non-executable files in that directory are skipped.

### CLI scripts

All shell scripts in `home/.local/bin/` source `.cli-common.sh` for shared UI (themed output via `gum`, `ok`/`warn`/`die`/`skip` helpers, progress logging). Python CLIs import `_cli_ui`. `.cli-theme.env` sets the color palette. The `doctor ui` subcommand verifies that every managed CLI is on this shared path.

`.cli-common.sh` also resolves credentials: `load_secret VAR` prints a value from the environment, falling back to `~/.config/shell/secrets.zsh`, and `require_secret VAR "hint"` dies with a setup hint when it is unset. `.zshrc` sources that file for interactive shells only, so without these a script has no credentials under cron, launchd, or a Claude Code hook. The file is sourced in a subshell, so only the requested value escapes rather than every export in it; `CLI_SECRETS_FILE` overrides the path for tests.

### git-go suite

`git-go` is the main entry point: it detects whether the cwd is a git repo and dispatches to either `git-go-init` (first-time setup) or `git-go-commit` (conventional commit via `llm` CLI). `git-go-commit` auto-stages, sends the diff to `llm`, proposes a Conventional Commit message, and offers Commit / Edit / Cancel. Before staging it buckets the working tree into staged (S), unstaged tracked modifications/deletions (U), and untracked new files (N); when ≥2 buckets are present on an interactive run (including `m c`, which is `-y`) it shows a `gum` menu to choose how they map onto commits — everything as one commit, staged+unstaged as one commit plus new files as a second, or all three as separate commits (`choose_plan` builds only the *distinct* options, so 2-bucket cases collapse cleanly). A single bucket, `-n`, or a non-tty run skips the menu and commits everything as one, as before. A multi-commit pick runs one group per invocation: this run stages and commits the first group (passing `preserve_staged_only=true` to the pre-commit gate so later groups' unstaged changes stay out of it), then re-execs itself with the remaining groups handed forward via `GIT_GO_COMMIT_PLAN` (pipe-separated group tokens, e.g. `U|N`); the final run runs `git-go-retime` and pushes once. This folds in the old "commit staged subset, then the rest" tail-recursion. Before generating the message it runs two gates: pre-commit hooks on staged files, then a full-flow gate. The full-flow gate runs the repo's `pre-push` hooks and lets them own the test policy — it only falls back to `mise run test` directly when no `pre-push` hook ran, so a repo whose pre-push hook already runs the suite (e.g. Luigi's `mise run test`) doesn't run it twice. Because that gate already executed the pre-push checks, the eventual real push uses `git push --no-verify` (via `push_if_remote … true`) so the suite isn't run a third time; the plain "no local changes" push path in `git-go` keeps hook verification on. `--no-test` skips the full-flow gate but keeps the pre-commit hooks; `-f`/`--force` skips both. These flags flow through `maurice commit` (`-t`/`--no-test`, `-f`/`--force`) and `git-go`. `git-go-status` gives a global, recency-filtered overview of all repos under `~/code/<owner>/` and can fuzzy-pick one with fzf (`-p`).

`git-go-commit` smooths off-hours commit timestamps: a commit made between 00:30–07:00 is stamped onto a plausible daytime anchor (parent + 15–70 min, or a morning / prior-afternoon window). The smoother (`compute_smoothed_commit_epoch`) guarantees each commit is strictly after its parent and outside the night window `[22:00,07:00)` — a burst that overflows the evening rolls to the next morning (which is a future timestamp, so the commit stays local and isn't pushed). Because that per-commit guard can't see the whole chain, `git-go-commit` runs `git-go-retime` after every off-hours commit as a safety net: it scopes to the last night's *unpushed* commits, detects any residual disorder (night-window / non-monotonic / future timestamps), and re-lays the whole chain backward from now across daytime windows using the same sampling rules (night `[22:00,07:00)`, 15–70 min gaps, `NIGHT_START`/`NIGHT_END` kept in sync with the smoother), measuring the real daytime capacity above the fixed base and tightening gaps to fit. It rewrites via `git commit-tree` (trees and messages untouched, only dates change) and moves the branch ref, so the old tip stays in the reflog and an undo is always `git reset --hard <old-HEAD>`; the push decision is then re-evaluated against the realigned HEAD. Run it standalone as `git-go-retime [repo]` (`home/.local/bin/git-go-retime.py`): `-n`/`--dry-run` previews the plan, `-y` skips confirmation, `-q`/`--quiet` suppresses the banner and no-op output (how `git-go-commit` invokes it).

`git-go-prune` triages a repo's local branches and worktrees against GitHub. It first finds the main worktree (`git worktree list`'s first entry) and, if that checkout is clean, switches it to the primary branch (`origin/HEAD`, else `main`/`master`) — a dirty tree just gets a warning and is left alone. It then `git fetch --prune`s (`--no-fetch` to skip) and runs `git worktree prune` to clear stale administrative entries before cross-checking every other local branch: `gh pr list --head <branch> --state all` resolves each to MERGED/CLOSED/OPEN/no-PR (worktree↔branch and PR-lookup lookups go through tab-separated records files rather than associative arrays or `mapfile`, since these scripts target macOS's stock bash 3.2, not a Homebrew bash). MERGED/CLOSED branches are deleted (worktree then branch) without asking; OPEN ones are confirmed interactively unless `-y` or there is no tty, in which case they're left alone. A branch with no PR falls back to a `git branch -vv`-style "upstream gone" check (also auto-deleted, same reasoning: the remote ref is already gone) and, failing that, to a best-guess triage — age from the last commit, dirty state from the worktree, and a source guess from a substring match against known AI-coding-tool names (claude, codex, cursor, copilot, …) in the branch/worktree name — presented one at a time via `gum choose` (Keep / delete branch / delete worktree / delete both) whenever there's a tty and `-y` isn't set; otherwise it's left alone and reported. `-n`/`--dry-run` previews every action, including the primary-branch switch and worktree pruning, without changing anything.

Worktrees on a detached HEAD (no local branch — e.g. Codex/agent worktrees left mid-session) are invisible to the branch loop above, since `git worktree list --porcelain` records them with an empty branch field; they get their own "Detached worktrees" pass with no PR to check. One is auto-removed without asking, regardless of `-y`/tty, when it's both clean (no uncommitted or untracked changes) and its HEAD is a `git merge-base --is-ancestor` of the primary branch — i.e. nothing would be lost, the same standard applied to a merged PR. Anything dirty or diverged falls back to the same best-guess Keep/Remove prompt as unknown-origin branches. A locked worktree (`git worktree lock`, often an active agent session) is never force-removed silently at any point in the script — deleting one always asks to unlock first when there's a tty, and is left alone otherwise, even on an otherwise-automatic path like a merged PR or a clean/merged detached worktree.

`git-go-repo-status` is `git-go-prune`'s read-only counterpart: a deep, single-repo overview instead of a cleanup pass — it never checks out a branch, deletes anything, or prompts. It unions local branches (`refs/heads`) and remote branches (`refs/remotes/origin`) into one identity per branch name, then folds in that branch's worktree (dirty state, freshest-touched-file mtime via `stat`, lock state), its ahead/behind vs its own remote, its commit count vs the primary branch, and its `gh pr list` state into a single row — the point being that a branch, its worktree, its remote copy and its PR are one unit of work and should read as one, not four disconnected views. It reports three tiers, in this order: **"Needs your attention"** (HOT/WARM/COLD) is content that exists *only* locally — a dirty tree, or commits ahead of this branch's own remote — since that is genuinely at risk of being lost or forgotten; **"Needs attention elsewhere"** is content already pushed and safe, but not yet landed in the primary branch, split into **Open PRs** (waiting on review/merge) and **Pushed, no PR** (sitting on the remote, untracked by any PR); everything else — merged, closed, or simply unchanged — is **hidden** by default (`-a` reveals it, faint, at the bottom). Classification within "needs your attention" is a decaying-interest heuristic tuned for solo-dev "did I forget about this": uncommitted changes are always HOT regardless of age; unpushed commits decay HOT (≤4d) → WARM (≤14d) → COLD (older) by whichever is more recent, the last commit or the dirty worktree's own freshest file mtime. A branch is only ever HOT/WARM/COLD for content its own remote doesn't have yet — once it's fully pushed, an unmerged PR moves it to "elsewhere," never back to red/urgent, however old it gets. Hiding a branch entirely requires one of several proofs, not name-matching: `gh`'s PR state (MERGED/CLOSED is authoritative for "not hot" even if the branch still shows commits ahead of its own remote — a squash-merge can leave a stale local copy looking "ahead" of a remote branch that itself moved on, and no git primitive proves that residual diff is a no-op once the primary branch has independently touched the same lines since, so the PR's recorded outcome is trusted instead of chasing an unprovable content-equivalence check); the `git branch -vv` upstream-gone signal; `git merge-base --is-ancestor` for a clean fast-forward merge; `git cherry <primary> <branch>` for a squash-merged branch whose unique commits are still patch-id-equivalent to something already on the primary branch; and an exact commit-SHA match against another branch, which folds true duplicates (e.g. an orphaned `-local` retry of a branch that already has a PR) into a "duplicate of X" hide rather than showing them as separate, seemingly-urgent work. A currently-checked-out branch is reported once, in its own pinned "Main" section, rather than duplicated in the sorted list. Internally its temp record files use `\x1f` (ASCII unit separator) rather than tabs, because tab is bash `IFS` whitespace and consecutive tab delimiters around an empty field (an unset PR state, an absent worktree path) silently collapse under `read`/`awk`'s default whitespace splitting — the same class of bug `git-go-prune`'s tab-based records avoids only by never having an empty field before a non-empty one.

The suite is reached through `maurice`, not invoked directly: `maurice commit`/`m c` runs `git-go -y` (skip all prompts), and `maurice status`/`m s` runs `git-go-status -p` and `cd`s into the picked repo. `m` is a `.zshrc` shell function (`home/.zshrc`) that special-cases `s`/`status` to do the `cd` — a subprocess can't change its parent shell's directory — and forwards every other subcommand straight through to `maurice`.

### Claude plugin

`plugin/skills` and `plugin/agents` are symlinks to `home/.config/skills` and `home/.config/agents`. The `.system/` directory inside skills is local-only and excluded from the published bundle. `maurice cowork` uses `rsync -L` to dereference symlinks into a self-contained zip as `dist/morris-frank.plugin`.

### Skills

Each skill lives in `home/.config/skills/<name>/SKILL.md`. To add a skill, create that directory and file; `maurice cowork` / `maurice claude` will pick it up automatically.

### skill

`skill` (`home/.local/bin/skill.py`, shell twin `skill.sh`) runs one or more **skills** on text through claude or the `llm` CLI. Positional skill names form an in-process chain; piping between `skill` invocations chains across processes. Input comes from stdin, `-f` / `--file` (append; bare `-f` opens a file picker), or a multiline paste field when neither is present. Missing skill names open a fuzzy skill picker.

Output: **stdout** carries the final result only; **every stage** writes a sidecar. With a known `-f` path, sidecars accumulate on the stem (`myfile.md` → `myfile.phrasing.md` → `myfile.phrasing.writing.md`). Without a file, the first sidecar is `YYYY-mm-dd HH_mm <skill>.md` in cwd, then suffixes accumulate.

The skill's `SKILL.md` body is the **system prompt**; the user prompt is a fixed default instruction plus any `-a`/`--add` text. Backends: **`claude`** (default, `MAURICE_LLM_BACKEND`) or **`or`** / **`llm`** (OpenRouter via the `llm` CLI). Skills are discovered as `<root>/<name>/SKILL.md` under `~/.config/skills` and the soilytix claude-plugin general/engineering dirs (`MAURICE_SKILL_DIRS` overrides). Frontmatter keys `model:`, `style:`, `suffix:`, `backend:` are honored.

### text-to-speech

`home/.local/bin/text-to-speech.py` (linked as `text-to-speech`) turns a plaintext script — typically the `voice-brief` skill's `… (voice).txt` — into an audio file next to it. Standard library only.

Four providers behind one interface, chosen with `-p`/`--provider` (default `inworld`, overridable via `TTS_PROVIDER`): **inworld** (`INWORLD_API_KEY`, HTTP Basic, base64 audio in JSON), **gemini** (`GCP_SA_tts_GEMINI_API_API_KEY` — the TTS-scoped key in `~/.config/shell/secrets.zsh` — else `GEMINI_API_KEY`/`GOOGLE_API_KEY`; the `v1beta/interactions` endpoint, raw 24 kHz mono PCM we wrap as WAV, so it emits `wav`/`pcm` only), **elevenlabs** (`ELEVENLABS_API_KEY`, raw audio bytes; a `--voice` **name** is resolved to a voice id against the account — stock voices are named `Sarah - Mature, Reassuring, Confident`, so the leading segment or an unambiguous prefix is enough, and an unset voice means the account's first. Dialogue switches the model to `eleven_v3`, the only one that voices `text-to-dialogue`), and **openrouter** (`OPENROUTER_API_KEY`, the OpenAI-shaped `/api/v1/audio/speech`, which only encodes `mp3`/`pcm`). Keys come from the environment, then a `.env` (cwd chain, the input's directory chain, `$HOME`, `$HOME/.config`, the repo), then the `llm` CLI's `~/.config/llm/keys.json`. `--list-voices` asks the API where there is one (inworld, elevenlabs) and prints the built-in list where there is not (gemini's 30 prebuilts, the default OpenRouter model's); for OpenRouter it also lists the speech-capable models, since voices there belong to the model.

**Markdown and transcript notes.** Input is stripped to what should be spoken before anything else happens: YAML frontmatter, everything outside a `# Transcript` section when one exists (so the template's `# Summary` is skipped), headings, `> [!note]` callouts, code blocks, horizontal rules, HTML comments, leading `[00:00]` / `[00:31–01:05]` timings, wikilinks and markdown links, inline emphasis, and `*(laughs)*`-style stage directions. This is what makes the vault's `transcript.md` template — and notes that follow it, such as `unbiases/docs/2026-07-26 Podcast — Walking the Decision.md` — readable as-is. `--raw` disables the whole pass.

**Multi-voice transcripts.** A line like `Alice: …`, `**Bob:** …`, `**Veran** …` (bold speaker, no colon — the template's form) or `[Narrator]: …` starts a turn; unlabelled lines continue the previous one, and unlabelled text *before* the first speaker is treated as a document header and skipped with a warning. A label must be short, word-like and free of sentence punctuation, so a bold lead-in like `**Level: report.** A constructed artifact…` is not read as a turn. Dialogue mode engages when two or more speakers appear *and at least one of them speaks twice* (so a sectioned brief — `Headlines: … Risks: …` — is not mistaken for a conversation), or when `--speaker`/`--dialogue` is passed; `--no-dialogue` forces one voice. Map voices with `--speaker NAME=VOICE`, else they are auto-assigned from the provider's pool (fetched from the account for elevenlabs; providers with no knowable pool fail loudly rather than guess). Gemini (≤2 speakers) and ElevenLabs (`text-to-dialogue`, ≤10 voices) do multi-speaker natively in one request; inworld and openrouter get one request per speaker stretch (consecutive turns by the same speaker are merged) and the parts are stitched.

Requests are planned under each provider's per-request character limit, breaking on paragraph, then sentence, then whitespace, never mid-word, and issued `-j`/`--jobs` at a time (default 4, `1` for strictly sequential) with results reassembled in order — an 80k-character transcript is ~575 small calls on a per-turn provider, ~30 on Gemini. Voices are resolved before the first paid request, so a bad name costs nothing. MP3/Opus/FLAC/PCM parts concatenate as bytes; WAV parts are demuxed and rewritten as one valid RIFF file, so multi-request WAV output is no longer refused. `--dry-run` prints the plan, the detected speakers and the request sizes without calling anything.

### telegram-send

`home/.local/bin/telegram-send.sh` (linked as `telegram-send`) posts a message to Telegram through the Bot API. It exists for the unattended cases — a cron/launchd job, a Claude Code hook, the tail of a long `mise run` — which is why it is a binary rather than a `maurice` subcommand or a shell function.

The body comes from `--file`, else the positional args, else stdin; stdin is the path that matters (`… | telegram-send`). A single readable positional file is inferred as media: `.opus` and `.ogg` are sent as Telegram voice messages, while other files (for example, `.m4a`) are audio attachments. Explicit `--audio FILE` and `--voice FILE` override that inference. An all-whitespace text body is refused rather than sent. Output is **plain text by default**: piped log output is full of `_`, `*` and `[`, which MarkdownV2 would reject, so formatting is opt-in via `--html` / `--markdown`. `-c`/`--chat` overrides the target, `-s`/`--silent` delivers without a notification sound, and `-n`/`--dry-run` prints the target, parse mode and chunk breakdown without calling the API.

Long bodies are split across messages: the API caps one message at 4096 UTF-16 code units, which bash cannot count (astral characters cost two each), so `CHUNK_MAX` splits at 3500 *characters* — enough headroom that the real limit is never reached. Splits prefer a newline boundary inside the window and hard-split only when a single line is oversized. Because Telegram throttles a bot to roughly one message per second in one chat, chunks after the first are paced by `CHUNK_DELAY`; a single-chunk send never sleeps.

Credentials are `TELEGRAM_BOT_TOKEN` and `TELEGRAM_CHAT_ID`, resolved with `require_secret` (see "CLI scripts"), so the tool works under cron where `.zshrc` never runs. The token is passed to `curl` through a config file on stdin rather than argv, keeping it out of the process table. Errors report Telegram's own `description` field where the API answered and curl's message where it did not, instead of a bare status code.

**Send to Telegram shortcut.** `home/.config/shortcuts/send-to-telegram.wflow` is the source for a macOS shortcut that pipes the selected text (Services menu / share sheet / menu bar) into `telegram-send`, prompting via `osascript` when there is no input, and reporting the result as a notification. Import it with `cp ~/.config/shortcuts/send-to-telegram.wflow /tmp/stt.wflow && shortcuts sign -m anyone -i /tmp/stt.wflow -o /tmp/stt.shortcut && open /tmp/stt.shortcut`. The copy is not optional: `shortcuts sign` reports "isn't in the correct format" both for a symlink (which is what `maurice apply` leaves in `~/.config/shortcuts/`) and for an input file named `.plist`, so it has to be handed a real file with a `.wflow` or `.shortcut` extension. Signing needs a real logged-in GUI session, so it fails with "you must be signed into iCloud" when run from a hook or an agent even while iCloud is signed in.

**Getting the credentials.** `telegram-send --setup` does the whole flow — it takes the token, verifies it with `getMe`, waits for you to message the bot, discovers the chat id, sends a test message, and prints the two `export` lines for `~/.config/shell/secrets.zsh`. By hand it is: message `@BotFather`, `/newbot`, give it a display name and a username ending in `bot`; the reply contains the token (`123456789:AAH…`). A bot cannot open a conversation, so open `t.me/<username>`, press Start and send anything, then read `.result[].message.chat.id` from `https://api.telegram.org/bot<token>/getUpdates`. Gotchas: `getUpdates` returns nothing while a webhook is set (`deleteWebhook` clears it) and updates expire after ~24h; group ids are negative and supergroups start `-100`, and a bot must be added to a group before it can post there. `/mybots` in BotFather retrieves a token later, `/revoke` rotates it.

## Imported Claude Cowork project instructions

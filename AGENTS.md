# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## What this repo is

Personal dotfiles and tooling for Maurice Frank. `home/` mirrors `$HOME` — every file in it is symlinked into the real home directory by `relink`. The repo also contains a Claude Code plugin that bundles the skills and agents from `home/.config/skills/` and `home/.config/agents/`.

## Git workflow authorization

This repo is single-maintainer with no PR review process for routine work. Unless told otherwise for a specific task, an AI assistant working here is authorized to act without pausing for confirmation:

- **Typical changes** (new scripts, docs, config, small fixes) — commit and push directly to `main`.
- **Larger or riskier changes to files or code** (broad refactors, changes spanning multiple systems, anything that would benefit from review before landing) — open a PR instead of pushing straight to `main`, and open it automatically rather than asking first.

This is standing authorization for commit/push/PR-open on ordinary work; it does not cover destructive operations (force-push, history rewrites, branch/worktree deletion beyond what `git-prune` already does automatically for closed PRs) — those still need explicit confirmation each time.

## Core commands

```bash
# Manage dotfiles — one script, no options, no subcommands
relink                    # create / repair every symlink in $HOME, print a short report

# Regenerate iTerm2 dynamic profiles from the plist's colour presets
iterm-profiles             # idempotent; quit iTerm2 before editing the plist

# Build and install the Claude plugin
plugin-build              # build dist/morris-frank.plugin for Claude CoWork
plugin-build claude       # register marketplace + install via claude CLI

# Daily git workflow
git-auto-commit           # stage, generate a Conventional Commit message via `llm`, commit, branch, push, open a PR
git-prune                 # triage local branches/worktrees against GitHub, then prune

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

`home/` is the single source of truth. `relink` walks every file under `home/` and creates an absolute symlink from `$HOME/<rel-path>` → `<repo>/home/<rel-path>`. Files ignored by git are not linked.

**Naming rule for `home/.local/bin/`**: extensions are stripped on link (e.g. `git-prune.sh` → `~/.local/bin/git-prune`, `stt.py` → `~/.local/bin/stt`). Non-executable files in that directory are skipped.

### CLI scripts

Most shell scripts in `home/.local/bin/` source `.cli-common.sh` for shared UI (themed output via `gum`, `ok`/`warn`/`die`/`skip` helpers, progress logging). Python CLIs import `_cli_ui`. `.cli-theme.env` sets the color palette.

`relink` and `plugin-build` are the deliberate exceptions: they source nothing, so they work on a machine where the dotfiles are not linked yet — which is the one moment `relink` exists for. `git-auto-commit` and `git-prune` are standalone for a different reason: they inline the helpers they need so each file is the whole tool.

`.cli-common.sh` also resolves credentials: `load_secret VAR` prints a value from the environment, falling back to `~/.config/shell/secrets.zsh`, and `require_secret VAR "hint"` dies with a setup hint when it is unset. `.zshrc` sources that file for interactive shells only, so without these a script has no credentials under cron, launchd, or a Claude Code hook. The file is sourced in a subshell, so only the requested value escapes rather than every export in it; `CLI_SECRETS_FILE` overrides the path for tests.

### git tools

Two standalone scripts. Neither sources `.cli-common.sh` — each inlines the gum/logging helpers it actually needs, so either file can be copied anywhere and still run. `relink` is the only other script with that property.

`git-auto-commit` stages, sends the diff to `llm`, proposes a Conventional Commit message, and offers Commit / Edit / Cancel. Before staging it buckets the working tree into staged (S), unstaged tracked modifications/deletions (U), and untracked new files (N); when ≥2 buckets are present on an interactive run it shows a `gum` menu to choose how they map onto commits — everything as one commit, staged+unstaged as one commit plus new files as a second, or all three as separate commits (`choose_plan` builds only the *distinct* options, so 2-bucket cases collapse cleanly). A single bucket, `-n`, or a non-tty run skips the menu and commits everything as one. A multi-commit pick runs one group per invocation: this run stages and commits the first group (passing `preserve_staged_only=true` to the pre-commit gate so later groups' unstaged changes stay out of it), then re-execs itself with the remaining groups handed forward via `GIT_AUTO_COMMIT_PLAN` (pipe-separated group tokens, e.g. `U|N`); the last run in the chain pushes and opens the PR once. Before generating the message it runs two gates: pre-commit hooks on staged files, then a full-flow gate. The full-flow gate runs the repo's `pre-push` hooks and lets them own the test policy — it only falls back to `mise run test` directly when no `pre-push` hook ran, so a repo whose pre-push hook already runs the suite doesn't run it twice. Because that gate already executed the pre-push checks, the eventual real push uses `git push --no-verify` so the suite isn't run a third time. `--no-test` skips the full-flow gate but keeps the pre-commit hooks; `-f`/`--force` skips both.

A commit's destination is the branch it is already on — for the repos here, usually `main`, which is what this repo's own standing authorization asks for. Cutting a branch is a second decision and is asked for: `-b` commits onto a fresh branch named from the message itself, slugged (`feat(scope): do a thing` → `feat/scope-do-a-thing`), and `-pr` does that and opens the pull request from it. The three are `gc`, `gcb` and `gcpr`; the destination is a flag, never a shell chain after the command, so a split-commit run forwards it and the whole chain lands in one place.

It also smooths off-hours commit timestamps: a commit made between 00:30–07:00 is stamped onto a plausible daytime anchor (parent + 15–70 min, or a morning / prior-afternoon window). The smoother (`compute_smoothed_commit_epoch`) guarantees each commit is strictly after its parent and outside the night window `[22:00,07:00)` — a burst that overflows the evening rolls to the next morning, which is a future timestamp, so that commit stays local and isn't pushed. There is no chain-wide realignment pass any more; the per-commit guard is the whole mechanism.

`git-prune` triages a repo's local branches and worktrees against GitHub. It first finds the main worktree (`git worktree list`'s first entry) and, if that checkout is clean, switches it to the primary branch (`origin/HEAD`, else `main`/`master`) — a dirty tree just gets a warning and is left alone. It then `git fetch --prune`s (`--no-fetch` to skip) and runs `git worktree prune` to clear stale administrative entries before cross-checking every other local branch: `gh pr list --head <branch> --state all` resolves each to MERGED/CLOSED/OPEN/no-PR (worktree↔branch and PR lookups go through tab-separated records files rather than associative arrays or `mapfile`, since these scripts target macOS's stock bash 3.2, not a Homebrew bash). MERGED/CLOSED branches are deleted (worktree then branch) without asking; OPEN ones are confirmed interactively unless `-y` or there is no tty, in which case they're left alone. A branch with no PR falls back to a `git branch -vv`-style "upstream gone" check (also auto-deleted, same reasoning: the remote ref is already gone) and, failing that, to a best-guess triage — age from the last commit, dirty state from the worktree, and a source guess from a substring match against known AI-coding-tool names (claude, codex, cursor, copilot, …) in the branch/worktree name — confirmed one at a time whenever there's a tty and `-y` isn't set; otherwise it's left alone and reported. `-n`/`--dry-run` previews every action, including the primary-branch switch and worktree pruning, without changing anything.

Worktrees on a detached HEAD (no local branch — e.g. Codex/agent worktrees left mid-session) are invisible to the branch loop above, since `git worktree list --porcelain` records them with an empty branch field; they get their own "Detached worktrees" pass with no PR to check. One is auto-removed without asking, regardless of `-y`/tty, when it's both clean (no uncommitted or untracked changes) and its HEAD is a `git merge-base --is-ancestor` of the primary branch — i.e. nothing would be lost, the same standard applied to a merged PR. Anything dirty or diverged falls back to the same best-guess Keep/Remove prompt as unknown-origin branches. A locked worktree (`git worktree lock`, often an active agent session) is never force-removed silently at any point in the script — deleting one always asks to unlock first when there's a tty, and is left alone otherwise, even on an otherwise-automatic path like a merged PR or a clean/merged detached worktree.

### iTerm2 theming

`home/.config/iterm2` is iTerm2's custom prefs folder (`LoadPrefsFromCustomFolder`), so `com.googlecode.iterm2.plist` is the live prefs file -- **edit it only while iTerm2 is quit**, or the app rewrites it from memory on exit and the edit is lost.

Session identity -- which scope, which agent -- is expressed as a **profile**, never as a colour preset. Colour presets are flat: one set of colours, blind to macOS appearance. Only profiles carry `(Light)`/`(Dark)` key pairs and reload themselves when the system flips. A preset also arrives as a *session override*, which outranks the profile, so the old `SetColors=preset=` calls clobbered the profile's dark variant a beat after each appearance change and pinned every session to light. Nothing in the setup reads `AppleInterfaceStyle` any more; light/dark is iTerm2's decision alone.

`SetProfile` applies *every* profile key, not just colours, and the base profiles disagree on font, rows, transparency and status bar -- so a switch must stay inside one lineage. Each identity is therefore emitted once per lineage as a child overriding only colours: `Soilytix`/`Claude`/`Codex` parent `Hotkey Window`, and `… (Window)` parent `Default`. Emitters read `$ITERM_PROFILE` -- set once at session creation, so it always names the lineage -- to pick the right sibling. `tmux` is a third lineage and is deliberately skipped: OSC from inside tmux would need passthrough wrapping, which none of this does.

`iterm-profiles` (`home/.local/bin/iterm-profiles.py`) generates the dynamic profiles from the plist's Custom Color Presets, pairing `Soilytix`+`Soilytix Dark`, `Claude Light`+`Claude Dark`, `Codex Light`+`Codex`. Presets stay the editable source of truth (tweak them in iTerm2's UI, then re-run); non-colour keys already in a generated file -- fonts, `Initial Text` -- are round-tripped, and GUIDs are preserved for existing profiles, so re-running is safe and idempotent. Two things it does *not* round-trip: the `CHROME` invariants and the status bar layout, both written into every profile on every run (see below).

A tab is a stack of split panes, and everything iTerm2 draws in the strip by default reports the *focused* pane -- which is to say, which pane you clicked last, not what the tab holds. That is the wrong question, so those signals are off: the tab icon (`Icon` 0 in `CHROME`) and the session-status subtitle with its dot (`ShowSessionStatusInTabSubtitle`, an OSC 21337 status an agent writes per session, whose text also duplicates the progress bar). Only iTerm2's inline progress bar is kept, because it is the one thing iTerm2 already aggregates over every pane.

The other two tab signals are aggregated by hand, by `tab-state-aggregator`. Colour carries exactly one meaning: an agent is blocked on you (warn `#EE7931`). Nothing else ever tints a tab -- not location, not busy, not idle -- so a hotkey window full of tabs stays blank until something actually wants you. The hooks do **not** write it: a per-session `SetColors=tab=` is a session override, so an idle pane's `tab=default` wiped a sibling's attn the moment you looked at it. They publish `ccColor`/`ccState` instead and the aggregator takes the worst state across the tab and paints every pane, so the tab reads the same whatever has focus. What a tab *holds* is its title: the aggregator replaces the default "focused session's title, plus its cell dimensions" with what is running in each pane, one word per pane with adjacent duplicates counted (`4 claude`), so a tab full of splits is legible from the strip alone -- the honest version of the app icon that was removed. Plain shells are dropped from it, and a tab of nothing but shells says so once: a pane at a prompt is where you would start something, not something the tab holds. A known tool is drawn as its Nerd Font mark instead of its name, and this is where the table of marks was found holding nothing but empty strings -- which is not something you notice by reading it, but it made a tab of claude + rosalina + python + two shells read `2 rosa pyth`: every known tool contributed no characters at all, and the leftovers were unknown jobs truncated to four. They are escape sequences in the source now, since a private-use codepoint does not survive every tool that touches that file. The tab bar draws in the system UI font, which is not the font those marks live in, and macOS has no supported way to swap a UI font. Wrapping each mark in its own `font-family` was the obvious next idea and does **not** work: `HTMLTabTitles` does not reach a title set through the API, and the tab drew the span markup as text. A mark is emitted as its bare codepoint instead and left to CoreText's fallback (`MARK_STYLE` `plain`); `off` goes back to job names, which always render, and `html` is kept only as the recorded dead end. `Title Components` is 2 (session name only) in every generated profile; the aggregator's override is what is actually drawn.

Transparency and blur are off everywhere (`Transparency` 0, `Blur` false, in `CHROME`). They were the single largest source of visual noise: with transparency on, *every* background colour is composited with whatever is behind the window, so the window surface, the tab bar, the status bar and the offscreen command line each ended up a different wash of the desktop, and a brand colour landed on screen as something else entirely -- the Lime prompt chip rendered teal. Zeroed, the whole surface is one solid profile background and brand colours are exact.

The rest of `CHROME` is the other quiet-chrome invariants, all of them overrides the generated children must state explicitly because an absent key inherits and the hand-maintained parents had drifted apart: cursor guide off in both appearances (the hotkey lineage had it on in light mode, which put a coloured band across the prompt line), `Show Mark Indicators` off (the blue/red shell-integration arrows in the left margin), the tab icon off, and the offscreen command line off (its derived background was one more surface tint). `alphaForDeselectedCommandShade` is 0.06 -- clicking a cell selects that command and shades everything outside it, and at the default alpha that shade greyed out most of the window; 0 turns it off entirely.

The status bar is one layout for every profile, plain-shell parents included, **generated** by `iterm-profiles` rather than copied out of the plist. It cannot be hand-maintained in iTerm2's UI any more: a component's colour is a fixed knob, so "colour by where you are" and "colour by how full the context is" are expressed as several components that differ only in colour, of which exactly one is ever non-empty -- the layout drops empty components, so only the live one is drawn. The emitters decide which one that is. There is one bar per *window*, not per pane (`SeparateStatusBarsPerPane` false): a per-pane bar is drawn in a per-pane title bar, and iTerm2 gives every pane in the window one the moment a single pane needs it -- so starting an agent beside a shell grew a strip on the shell too, reading `-zsh`, the one thing about that pane that was never in question. With it off a shell pane is naked again and the window carries one bar for whatever has focus; every profile therefore shows the bar (`Show Status Bar` in `CHROME`, and on the parents), or the bar would come and go as focus moved. A plain shell fills only the location chip, and the layout drops the agent slots it leaves empty.

Text colour is the binding constraint: a component has ONE colour for both appearances, and the light (`#FAF9F5`/`#F5F3EF`) and dark (`#262624`/`#29332E`) grounds leave only a narrow band of mid-tones clearing ~3.5:1 on both. Every ink value in the script sits in that band. Where you are is drawn in the scope's own brand colour, bold, on the bar's own ground: Soilytix lime ink `#5C9A26`, the personal terracotta `#C96A52` (the `maurice-document` accent `#D78A7A`, darkened until it clears), and muted `#8A857C` for anywhere else. It used to be a *filled* chip -- too loud beside chrome this quiet, and Mint for `morris-frank` was simply wrong, since Mint is a Soilytix token. A faint fill is not available as a middle ground: one background colour would have to sit on both the light and the dark bar. Brand Lime, Mint and Terracotta themselves are never ink; each family is represented by its darkened both-grounds member. Context and rate-limit usage are seven-cell `U+2588`/`U+2591` fill bars in a pinned monospace slot at the UI size, coloured by an Ok/Warn/High triple -- a bar is made longer by adding a cell, not by setting it larger than everything around it. Session cost carries the same triple (muted under $2, warn to $4, risk past it), so the number colours itself once it is worth a decision. Only the healthy end of the two triples differs -- mint `#0F9A62` for context, the cooler glacier `#5E8C7A` for the limit -- because side by side in one colour the two bars read as a single two-part gauge; Warn and High stay shared, since "getting full" should look the same whichever gauge is saying it. The layout algorithm is tightly packed rather than stable: everything is anchored to one edge or the other around the spring, so nothing jitters, and stable widths only pushed the right-hand cluster apart. The effort level is not published at all -- the model name already says which engine this is.

Some settings cannot ride a dynamic profile at all and have to be written into the plist itself. Four are not profile keys: `ShowSessionStatusInTabSubtitle` (the tab's second line and its dot, above), `ShowButtonsForSelectedCommand` (the floating copy/share toolbar shell integration hangs off command blocks -- meant to follow the selected command, but drawn over several blocks at once inside a full-screen TUI), `minimalSplitPaneDividerProminence` and `splitPaneDividerWidth` (the rules between panes, at their faintest and one point wide). The fifth is the plain-shell background below, which belongs to `Default`/`Hotkey Window` -- the lineage *parents*, which exist only in the plist. `iterm-profiles` writes all of it, and only when iTerm2 is not running -- it prints what is pending and skips otherwise, since a running iTerm2 rewrites the file from memory on quit.

Identity is hue, never brightness. The backgrounds had drifted to four different lightnesses, so switching profile read as the lights going up or down rather than as a change of identity. Claude (`#FAF9F5` / `#262624`) is the anchor: every other identity keeps its own hue and saturation and is pinned to Claude's HSL lightness in both appearances -- Codex's Dracula ground lands at `#F5F5FA` / `#1F212B`, Soilytix's Bone/Obsidian at `#F9F8F6` / `#212925`. Soilytix is not exempted: Bone and Obsidian stay the brand tokens everywhere they are *seen* as colour -- ink, chips, documents -- but a terminal background is a surface, and a surface whose brightness changes when you `cd` is the thing being fixed. A plain shell is the same ground with the tint taken out: Claude's lightness at zero saturation, patched onto `Default` and `Hotkey Window`.

Light-mode palettes follow the rule a dark palette does not: on a light ground the *bright* ANSI variant must be darker than its base, not lighter. Every base colour clears 4.5:1 against its background and every bright one 5:1, with `Ansi 8` (dim) held at ~3.5:1 so de-emphasised text stays legible. Brand Lime and Mint are chip backgrounds, never ink -- they sit near 1.7:1 on Bone, which is why the presets and the starship palette carry Lime ink `#4A7A0F` and deep Mint `#0B714E` for text. The personal palette needed the same treatment and had never had it: `starship/morris-frank.toml` used Terracotta `#D78A7A` as directory ink at ~2.5:1 and `ink` `#767676` on a Terracotta badge at ~1.7:1, and referenced six palette names (`risk`, `muted`, `border`, `h2`, `h3`, `surface`) it never defined -- inherited from the Soilytix file it was shaped after. It now carries `terracotta_ink` `#C96A52` and `glacier_ink` `#5E8C7A`, the same values the iTerm2 status bar and the Claude footer use, so prompt, bar and footer agree.

The chrome above the terminal is one surface: the Minimal tab style (`TabStyleWithAutomaticOption` 5) takes the terminal's own background, `minimalTabStyleBackgroundColorDifference`/`minimalTabStyleOutlineStrength` are 0 and `drawBottomLineForHorizontalTabBar` is off, and the status bar layout sets neither `background color` nor `default text color` (nothing in it carries a background any more) -- so the bar follows the profile's light/dark background and the tab bar and status bar merge. `statusBarHeight` (28) is the bar's vertical padding. Timestamps are Overlap (`Timestamps Style` 1), not Automatic: no reserved right-hand gutter and no rules down the side.

Three emitters drive it; the two that switch profile do so *before* anything else, since the profile switch drops session overrides:

- `home/.config/shell/iterm-location.zsh` -- a `chpwd` hook: profile by location (soilytix scope -> `Soilytix`, else the lineage base) plus `ccScope`/`ccRepo` and the one location var of the three.
- `home/.claude/hooks/iterm-agent-state.sh` -- Claude/Codex session hooks: profile by agent, tab colour on `attn` only, `ccXxx` user vars for the status bar, and the badge -- the agent's own Nerd Font mark (Claude `U+EC82`, OpenAI `U+EC81`), not the repo, which the status bar already carries. Wired from `home/.claude/settings.json` and `home/.codex/hooks.json`, both tracked here and symlinked back.
- `home/.claude/statusline-command.sh` -- Claude Code's own `statusLine` command. It mirrors the starship prompt into Claude's footer, and mirrors *which* one: mise puts a different config on each tree, so the badge and palette follow the same rule -- `~/code/soilytix` -> `[ S ]` on Lime, `~/code/morris-frank` -> `[ MF ]` on Terracotta, anywhere else -> `atlas.toml`, which carries no badge at all. It used to hardcode the Soilytix badge and Lime everywhere, which claimed Soilytix inside a personal repo. Where a toml's ink is tuned for a light surface (`lime_ink`, `terracotta`), the footer takes the darkened both-appearance member of that family instead -- the footer renders on the terminal's own background and cannot know which appearance is up. On the way it pushes the live numbers (context, cost, rate-limit window, model, session name) into the same user vars, since they exist nowhere but its payload.

Two caveats on `settings.json`. Claude Code **writes** it -- model, theme, effort level, and the `autoMode` block it fills in per project -- so it churns on its own, and an app that saves by write-then-rename would replace the symlink with a regular file; `relink` reports and repairs that, moving the app's version into `backups/`. And its `autoMode.environment` block is session-derived Soilytix infrastructure detail (GCP projects, state buckets, Cloud Run hosts, service-account identities, sensitive doc paths), not portable config -- it lives in a personal repo now, private, and is worth pruning if that is not wanted.

There was a second hook, `prune-worktrees.sh`, on `SessionEnd` in both configs (two separate copies). It is **deactivated and deleted** -- it removed worktrees non-interactively and destroyed un-versioned work doing it. Its "a PR exists" branch force-deleted the branch without checking the tip was pushed (fixed in history, see `git log -- home/.claude/hooks/prune-worktrees.sh`), but `git worktree remove` also silently deletes gitignored files -- a worktree's `.env` went with it -- and refusing on ignored files would mean skipping nearly every worktree. `git-prune` already does this job properly and asks first, so use that.

### Claude plugin

`plugin/skills` and `plugin/agents` are symlinks to `home/.config/skills` and `home/.config/agents`. The `.system/` directory inside skills is local-only and excluded from the published bundle. `plugin-build` uses `rsync -L` to dereference symlinks into a self-contained zip as `dist/morris-frank.plugin`.

### Skills

Each skill lives in `home/.config/skills/<name>/SKILL.md`. To add a skill, create that directory and file; `plugin-build` will pick it up automatically.

### skill

`skill` (`home/.local/bin/skill.sh`) runs one or more **skills** on text through claude or the `llm` CLI. Positional skill names form an in-process chain; piping between `skill` invocations chains across processes. Input comes from stdin, `-f` / `--file` (append; bare `-f` opens a file picker), or a multiline paste field when neither is present. Missing skill names open a fuzzy skill picker.

Output: **stdout** carries the final result only; **every stage** writes a sidecar. With a known `-f` path, sidecars accumulate on the stem (`myfile.md` → `myfile.phrasing.md` → `myfile.phrasing.writing.md`). Without a file, the first sidecar is `YYYY-mm-dd HH_mm <skill>.md` in cwd, then suffixes accumulate.

The skill's `SKILL.md` body is the **system prompt**; the user prompt is a fixed default instruction plus any `-a`/`--add` text. Backends: **`claude`** (default, `MAURICE_LLM_BACKEND`) or **`or`** / **`llm`** (OpenRouter via the `llm` CLI). Skills are discovered as `<root>/<name>/SKILL.md` under `~/.config/skills` and the soilytix claude-plugin general/engineering dirs (`MAURICE_SKILL_DIRS` overrides). Frontmatter keys `model:`, `style:`, `suffix:`, `backend:` are honored.

### text-to-speech

`home/.local/bin/text-to-speech.py` (linked as `text-to-speech`) turns a plaintext script — typically the `voice-brief` skill's `… (voice).txt` — into an audio file next to it. Standard library only.

Four providers behind one interface, chosen with `-p`/`--provider` (default `inworld`, overridable via `TTS_PROVIDER`): **inworld** (`INWORLD_API_KEY`, HTTP Basic, base64 audio in JSON), **gemini** (`GCP_SA_tts_GEMINI_API_API_KEY` — the TTS-scoped key in `~/.config/shell/secrets.zsh` — else `GEMINI_API_KEY`/`GOOGLE_API_KEY`; if none of those are set it falls back to Application Default Credentials — `gcloud auth application-default login`, `GOOGLE_APPLICATION_CREDENTIALS`, or the GCE/Cloud Run metadata server — and sends a Bearer token plus `x-goog-user-project`; the `v1beta/interactions` endpoint, raw 24 kHz mono PCM we wrap as WAV, so it emits `wav`/`pcm` only), **elevenlabs** (`ELEVENLABS_API_KEY`, raw audio bytes; a `--voice` **name** is resolved to a voice id against the account — stock voices are named `Sarah - Mature, Reassuring, Confident`, so the leading segment or an unambiguous prefix is enough, and an unset voice means the account's first. Dialogue switches the model to `eleven_v3`, the only one that voices `text-to-dialogue`), and **openrouter** (`OPENROUTER_API_KEY`, the OpenAI-shaped `/api/v1/audio/speech`, which only encodes `mp3`/`pcm`). Keys come from the environment, then a `.env` (cwd chain, the input's directory chain, `$HOME`, `$HOME/.config`, the repo), then the `llm` CLI's `~/.config/llm/keys.json`. `--list-voices` asks the API where there is one (inworld, elevenlabs) and prints the built-in list where there is not (gemini's 30 prebuilts, the default OpenRouter model's); for OpenRouter it also lists the speech-capable models, since voices there belong to the model.

**Markdown and transcript notes.** Input is stripped to what should be spoken before anything else happens: YAML frontmatter, everything outside a `# Transcript` section when one exists (so the template's `# Summary` is skipped), headings, `> [!note]` callouts, code blocks, horizontal rules, HTML comments, leading `[00:00]` / `[00:31–01:05]` timings, wikilinks and markdown links, inline emphasis, and `*(laughs)*`-style stage directions. This is what makes the vault's `transcript.md` template — and notes that follow it, such as `unbiases/docs/2026-07-26 Podcast — Walking the Decision.md` — readable as-is. `--raw` disables the whole pass.

**Multi-voice transcripts.** A line like `Alice: …`, `**Bob:** …`, `**Veran** …` (bold speaker, no colon — the template's form) or `[Narrator]: …` starts a turn; unlabelled lines continue the previous one, and unlabelled text *before* the first speaker is treated as a document header and skipped with a warning. A label must be short, word-like and free of sentence punctuation, so a bold lead-in like `**Level: report.** A constructed artifact…` is not read as a turn. Dialogue mode engages when two or more speakers appear *and at least one of them speaks twice* (so a sectioned brief — `Headlines: … Risks: …` — is not mistaken for a conversation), or when `--speaker`/`--dialogue` is passed; `--no-dialogue` forces one voice. Map voices with `--speaker NAME=VOICE`, else they are auto-assigned from the provider's pool (fetched from the account for elevenlabs; providers with no knowable pool fail loudly rather than guess). Gemini (≤2 speakers) and ElevenLabs (`text-to-dialogue`, ≤10 voices) do multi-speaker natively in one request; inworld and openrouter get one request per speaker stretch (consecutive turns by the same speaker are merged) and the parts are stitched.

Requests are planned under each provider's per-request character limit, breaking on paragraph, then sentence, then whitespace, never mid-word, and issued `-j`/`--jobs` at a time (default 4, `1` for strictly sequential) with results reassembled in order — an 80k-character transcript is ~575 small calls on a per-turn provider, ~30 on Gemini. Voices are resolved before the first paid request, so a bad name costs nothing. MP3/Opus/FLAC/PCM parts concatenate as bytes; WAV parts are demuxed and rewritten as one valid RIFF file, so multi-request WAV output is no longer refused. `--dry-run` prints the plan, the detected speakers and the request sizes without calling anything.

### telegram-send

`home/.local/bin/telegram-send.sh` (linked as `telegram-send`) posts a message to Telegram through the Bot API. It exists for the unattended cases — a cron/launchd job, a Claude Code hook, the tail of a long `mise run` — which is why it is a binary rather than a shell function.

The body comes from `--file`, else the positional args, else stdin; stdin is the path that matters (`… | telegram-send`). A single readable positional file is inferred as media: `.opus` and `.ogg` are sent as Telegram voice messages, while other files (for example, `.m4a`) are audio attachments. Explicit `--audio FILE` and `--voice FILE` override that inference. An all-whitespace text body is refused rather than sent. Output is **plain text by default**: piped log output is full of `_`, `*` and `[`, which MarkdownV2 would reject, so formatting is opt-in via `--html` / `--markdown`. `-c`/`--chat` overrides the target, `-s`/`--silent` delivers without a notification sound, and `-n`/`--dry-run` prints the target, parse mode and chunk breakdown without calling the API.

Long bodies are split across messages: the API caps one message at 4096 UTF-16 code units, which bash cannot count (astral characters cost two each), so `CHUNK_MAX` splits at 3500 *characters* — enough headroom that the real limit is never reached. Splits prefer a newline boundary inside the window and hard-split only when a single line is oversized. Because Telegram throttles a bot to roughly one message per second in one chat, chunks after the first are paced by `CHUNK_DELAY`; a single-chunk send never sleeps.

Credentials are `TELEGRAM_BOT_TOKEN` and `TELEGRAM_CHAT_ID`, resolved with `require_secret` (see "CLI scripts"), so the tool works under cron where `.zshrc` never runs. The token is passed to `curl` through a config file on stdin rather than argv, keeping it out of the process table. Errors report Telegram's own `description` field where the API answered and curl's message where it did not, instead of a bare status code.

**Getting the credentials.** `telegram-send --setup` does the whole flow — it takes the token, verifies it with `getMe`, waits for you to message the bot, discovers the chat id, sends a test message, and prints the two `export` lines for `~/.config/shell/secrets.zsh`. By hand it is: message `@BotFather`, `/newbot`, give it a display name and a username ending in `bot`; the reply contains the token (`123456789:AAH…`). A bot cannot open a conversation, so open `t.me/<username>`, press Start and send anything, then read `.result[].message.chat.id` from `https://api.telegram.org/bot<token>/getUpdates`. Gotchas: `getUpdates` returns nothing while a webhook is set (`deleteWebhook` clears it) and updates expire after ~24h; group ids are negative and supergroups start `-100`, and a bot must be added to a group before it can post there. `/mybots` in BotFather retrieves a token later, `/revoke` rotates it.

## Imported Claude Cowork project instructions

# tui-kit

Every interactive tool in this repo is TypeScript on Bun, built on this kit, so they look and
behave as one toolbox. The kit is what they share; a tool is only its data and its actions.
OpenTUI (`@opentui/core`, pinned here) is pre-1.0: when it moves, it is fixed here once.

## Layout

```
package.json, bun.lock        the Bun workspace (one node_modules for every tool)
tools/tui-kit/                this kit
tools/<name>/src/main.ts      a tool; tests in tools/<name>/test/*.test.ts (bun test)
bin/<name>                    three lines: exec "$(dirname "$(readlink -f "$0")")/.bun-tool" <name> "$@"
bin/.bun-tool                 installs the workspace on first use, then runs the tool with bun
Formula/<name>.rb             for tools installed from the tap (template below)
```

`bun run check` typechecks every package; `bun test` runs every tool's tests.

## The CLI contract (every tool, full-screen or not)

- **stdout is the result only**: a table, a path, JSON. Messages, spinners, prompts and errors go
  to stderr (`say.*`, `spin`). A pick is echoed as a faint `→ thing` on stderr (`say.arrow`).
- **Help** is a hand-written `HELP` string: first line `name: purpose`, then `Usage:`, aligned
  flag and example columns, then a `Keys` block. `cli(HELP, options)` handles `-h` (stdout, exit
  0) and unknown flags (`ERR …` + help on stderr, exit 2). Formula tests assert `Usage`.
- **Exit codes** (`EXIT`): 0 ok · 1 failed · 2 bad invocation · 3 declined · 4 dependency missing
  · 5 conflict · 130 interrupted.
- **Errors** are one `ERR <what failed>` line, printed once at the top (`run(main)` does it; `die`
  for expected failures, with the fix as a hint when there is one). Never a stack trace.
- **Flags** reuse these letters: `-h`, `-y/--yes`, `-n/--dry-run`, `-j/--json`, `-q/--quiet`,
  `--setup`. `--json` is the versioned envelope (`emitJson`).
- **A non-interactive path for everything**: flags, `-y`, `--json`, a plain table when piped.
  Without a terminal nothing prompts, and nothing destructive is accepted by default
  (`interactive()`, `requireTty`).
- **Quiet**: subprocesses are captured (`capture`, `exec`) and shown only on failure; the sprout
  spinner appears past 200 ms and only on a terminal.
- **Colour** only on a terminal, off with `NO_COLOR`, forced with `FORCE_COLOR` (`paint.*`).

## The full-screen shape: `PickerApp`

One shape for every list-of-things tool: header (`name ›`, filter, status, count), optional
column headings, the list, an optional preview (right, or bottom for wide rows), the footer
legend. Build it from a `PickerSpec`: `load`, `id`, `row`, `filterText`, `preview`, `actions`.

### Keys: the same everywhere

| Key | Meaning |
|---|---|
| ↑ ↓ pgup pgdn home end | move (j/k, g/G too in keys mode); wheel scrolls, click selects |
| type | filters, while the filter is focused (the default when the tool has one) |
| esc | backs out one level: close modal → clear filter → leave the filter for keys mode. **Never quits** |
| `/` | back to the filter (keys mode) |
| `?` | every key, actions first (keys mode) |
| `q` | quit (keys mode) · **^c** quits from anywhere, always |
| enter | the row's main action; it always does something |
| alt-enter | the richer twin of enter (rig: put on the prompt) |

Actions bind by meaning, with a ctrl twin so they also work while the filter is focused; reuse
these, and pick a different letter rather than give one of these a second meaning:

| Action | Keys | | Action | Keys |
|---|---|---|---|---|
| edit in `$VISUAL` | `^e` `e` | | new | `^n` `n` |
| copy | `^y` `y` | | delete (always confirmed) | `^x` `d` |
| open in browser / app | `^o` `o` | | refresh | `^r` `r` |
| pause / resume | `^p` `space` | | toggle a mode | `^t` |

A tool whose rows are a table to read (git-changes) starts in keys mode (`ready: a => a.leaveFilter()`)
and may give plain letters to sorts and modes; a tool you type into (rig) starts in the filter.

### Feedback and modals

- `app.flash(msg)` / `app.flash(msg, "error")`: the footer line, accent or red, for a moment.
- `app.task(label, promise, done)`: background work with the sprout spinner; flashes the result
  or `label failed · reason`. Nothing blocks input while it runs.
- `app.confirm(q)` (only `y` confirms; `{destructive: false}` for enter-confirms),
  `app.prompt(q, initial)`, `app.choose(q, options)`, `app.show(title, lines)`.
- `app.outside(argv)` hands the terminal to an editor, pager or interactive child and comes back.
- `app.reload(keep)` refetches and keeps the cursor on the same row; the latest call wins.
- Selection is a tinted row with a `▌` accent bar, never reverse video.

## Linear tools: `ask`

Tools that run top to bottom and ask a question or two (git-prune, git-auto-commit, `--setup`
flows) don't take the screen. `ask.confirm`, `ask.choose`, `ask.checklist` (multi-select, every
row starts on) and `ask.input` draw on stderr under the scrollback, so what you decide on stays
in view and a piped stdout stays clean; they share the look and keys and leave one answered line
behind (`? question › answer`). A menu taller than the terminal scrolls. Each needs a terminal;
check `interactive()` first and fall back to the flag or safe default. ^c in a prompt exits 130
without running `finally` blocks, so cleanup that must happen goes in `process.on("exit")`.

## Look

Colour roles only (`C.accent`, `muted`, `positive`, `warning`, `negative`, `tint`), never a named
colour in a tool. They are mid-tones legible on both the light and the dark ground. Nerd Font
glyphs are fine; no emoji. Truncate with `…` (`fit`, `pad`), never wrap a table row.

## Formula template

```ruby
class Name < Formula
  desc "One line; rig shows it as the caption"
  homepage "https://github.com/morris-frank/rig/tree/main/tools/name"
  head "https://github.com/morris-frank/rig.git", branch: "main"
  license "MIT"

  depends_on "bun"

  def install
    (libexec/"tools").install "tools/tui-kit", "tools/name"
    (libexec/"package.json").write <<~JSON
      { "name": "rig-name", "private": true, "workspaces": ["tools/tui-kit", "tools/name"] }
    JSON
    cd(libexec) { system Formula["bun"].opt_bin/"bun", "install", "--production" }
    (bin/"name").write <<~SH
      #!/bin/bash
      exec "#{Formula["bun"].opt_bin}/bun" --no-env-file "#{libexec}/tools/name/src/main.ts" "$@"
    SH
  end

  test do
    assert_match "Usage", shell_output("#{bin}/name --help")
  end
end
```

## Porting a tool: checklist

1. Same flags, same non-interactive output (diff it against the old version), same exit codes.
2. fzf menus, curses, termios and numbered prompts become `PickerApp` or `ask.*`.
3. Keys follow the table above; where an old key changes meaning, say so in the PR.
4. The old tests become `bun test` tests of the same behaviour; no tests of the screen itself.
5. `HELP`, the tool's README/AGENTS.md, the formula and the repo AGENTS.md agree with the code.

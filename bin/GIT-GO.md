# git-go

`git-go` is the high-level git workflow command for this bin directory. It decides whether the current directory needs a `git-go-commit`, a push, or initial repository setup.

## Quick Use

```bash
git-go        # prompt before staging/committing/pushing/initializing
git-go -y     # accept commit/push/init defaults without prompts where supported
```

## Flow

```mermaid
flowchart TD
  start(["git-go"]) --> parse["Parse flags: -y / --yes, -h / --help"]
  parse --> isRepo{"Inside a git repo?"}

  isRepo -- yes --> runtime["Detect bare / node / python\nensure env exists\nactivate env\nsource .env"]
  runtime --> changes{"Any git changes?"}

  changes -- yes --> commit["Auto-stage as needed\nsuggest commit message\ncommit"]
  commit --> push{"Remote exists?"}

  changes -- no --> push
  push -- yes --> sync["Pull/rebase if needed\npush"]
  push -- no --> done(["Done"])
  sync --> done

  isRepo -- no --> initChoice{"Initialize repo?"}
  initChoice -- no --> cancelled(["Cancelled"])
  initChoice -- yes / -y --> init["Initialize repo\nchoose bare / node / python"]
  init --> bootstrap["Create package.json or pyproject when needed\nadd .gitignore\nadd README if missing"]
  bootstrap --> envChoice{"Need node/python env?"}
  envChoice -- yes --> createEnv["Create or activate env\nthen source .env"]
  envChoice -- no --> remoteChoice
  createEnv --> commitInit["Create bootstrap commit"]
  bootstrap --> commitInit
  commitInit --> remoteChoice{"Create GitHub remote?"}
  remoteChoice -- yes --> github["Create or connect GitHub repo\npush"]
  remoteChoice -- no / -y --> done
  github --> done
```

## Behavior

```bash
git-go [-y] [-h]
```

- In a git repo, it detects `bare`, `node`, or `python`, then tries to ensure the matching runtime is available before commit/push work.
- For Python repos, it uses `git-go-mamba` to activate an existing env or offer to create one.
- For Node repos, it activates an existing `mise`/`nvm` setup when present, or offers to create a `mise` `node@lts` setup.
- After runtime activation, it sources repo-local `.env` when present.
- If there are staged, unstaged, or untracked changes, `git-go` commits them through the `git-go-commit` flow.
- If there are no changes, it pushes when a remote exists.
- Outside a git repo, it initializes the folder, lets you choose `bare` / `node` / `python`, creates one bootstrap commit, and can optionally set up runtime and GitHub.
- `-y` accepts the default noninteractive path where supported.

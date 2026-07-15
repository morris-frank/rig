#!/usr/bin/env bash
# git-go — Initialize or commit depending on git status
set -euo pipefail

resolve_script_dir() {
  local source="${BASH_SOURCE[0]:-$0}"
  while [[ -L "$source" ]]; do
    local dir
    dir="$(cd "$(dirname "$source")" && pwd)"
    source="$(readlink "$source")"
    [[ "$source" == /* ]] || source="$dir/$source"
  done
  cd "$(dirname "$source")" && pwd
}

_BIN="$(resolve_script_dir)"
# shellcheck source=.cli-common.sh
source "$_BIN/.cli-common.sh"
enable_git_go_error_report

yes=false
no_push=false
no_test=false
force=false
git_progress_state_reset

usage() {
  say "Usage: git-go [-y] [--no-push] [--no-test] [-f] [-h] [github-url|owner/repo]"
  say "  Auto-commit with confirmation, or auto-initialize if not a git repo"
  say "  With a GitHub repo, clone into \$HOME/code/<owner>/<repo> first"
  say "  -y  push/commit without prompt"
  say "  --no-push  skip pushing entirely"
  say "  --no-test  skip pre-push + test gate (still run pre-commit hooks)"
  say "  -f/--force  skip all hooks and tests"
  say "  -h  show this help"
  exit "${1:-0}"
}

normalize_repo_arg() {
  local repo=$1
  if [[ "$repo" == \[*\]\(*\) ]]; then
    repo=${repo#*\(}
    repo=${repo%\)}
  fi
  printf '%s' "$repo"
}

github_owner_repo_from_arg() {
  local repo
  repo=$(normalize_repo_arg "$1")
  repo=${repo%%\?*}
  repo=${repo%%#*}

  case "$repo" in
    git@github.com:*)
      repo=${repo#git@github.com:}
      ;;
    https://github.com/* | http://github.com/* | ssh://git@github.com/*)
      repo=${repo#*github.com/}
      ;;
    github.com/*)
      repo=${repo#github.com/}
      ;;
  esac

  repo=${repo#/}
  repo=${repo%/}
  if [[ "$repo" =~ ^([^/]+)/([^/]+)(/.*)?$ ]]; then
    printf '%s/%s' "${BASH_REMATCH[1]}" "${BASH_REMATCH[2]%.git}"
    return 0
  fi
  return 1
}

clone_or_enter_repo() {
  local repo_arg=$1 owner_repo owner repo clone_url base_dir parent_dir dest

  owner_repo=$(github_owner_repo_from_arg "$repo_arg") ||
    die "expected GitHub repo as URL or owner/repo: $repo_arg"

  owner=${owner_repo%%/*}
  repo=${owner_repo##*/}
  clone_url=$(normalize_repo_arg "$repo_arg")
  if [[ "$clone_url" == git@github.com:* ]]; then
    clone_url="git@github.com:$owner_repo.git"
  else
    clone_url="https://github.com/$owner_repo.git"
  fi

  base_dir=${GIT_GO_CLONE_BASE:-"$HOME/code"}
  parent_dir="$base_dir/$owner"
  dest="$parent_dir/$repo"

  git_progress_log clone "target=$dest"
  if [[ -e "$dest" ]]; then
    warn "clone target already exists: $dest"
    if [[ -d "$dest" && -z "$(find "$dest" -mindepth 1 -maxdepth 1 -print -quit 2>/dev/null)" ]]; then
      ok "target is empty; cloning into it"
    elif [[ -d "$dest/.git" ]]; then
      if $yes || confirm "Use existing checkout at $dest?"; then
        cd "$dest"
        ok "using existing checkout"
        return 0
      fi
      skip "cancelled"
      exit 0
    else
      die "target exists and is not an empty directory or git checkout: $dest"
    fi
  fi

  mkdir -p "$parent_dir"
  run_quiet "cloning $owner_repo" git clone "$clone_url" "$dest" || die "clone failed"
  cd "$dest"
  ok "cloned into $dest"
}

repo_arg=
while [[ $# -gt 0 ]]; do
  case "$1" in
    -y | --yes) yes=true ;;
    --no-push) no_push=true ;;
    --no-test | --skip-test | --skip-tests) no_test=true ;;
    -f | --force) force=true ;;
    -h | --help) usage 0 ;;
    -*)
      die "unknown option: $1"
      ;;
    *)
      [[ -z "$repo_arg" ]] || die "only one repository argument is supported"
      repo_arg=$1
      ;;
  esac
  shift
done

if [[ -n "$repo_arg" ]]; then
  clone_or_enter_repo "$repo_arg"
fi

if git rev-parse --git-dir >/dev/null 2>&1; then
  git_progress_log detect "repository found"
  project_type=$(detect_project_type .)
  git_progress_log runtime "project_type=$project_type" false 1 4
  prepare_repo_runtime . "$yes" >/dev/null 2>&1
  git_progress_log runtime "runtime prepared" false 2 4
  if ! git diff --quiet 2>/dev/null || ! git diff --cached --quiet 2>/dev/null ||
    [[ -n "$(git ls-files -o --exclude-standard 2>/dev/null)" ]]; then
    git_progress_log commit "dispatching to git-go-commit" true 3 4
    commit_args=()
    $yes && commit_args+=(-y)
    $no_push && commit_args+=(--no-push)
    $no_test && commit_args+=(--no-test)
    $force && commit_args+=(--force)
    exec env GIT_GO_RUNTIME_READY=1 git-go-commit "${commit_args[@]+"${commit_args[@]}"}"
  else
    git_progress_log status "no local changes detected" false 4 4
    if [[ -n "$(git remote 2>/dev/null | head -1)" ]]; then
      if $no_push; then
        skip "push skipped (--no-push)"
      elif $yes; then
        push_if_remote false
      else
        push_if_remote true
      fi
    else
      show_git_status_summary "no remote configured"
    fi
  fi
else
  git_progress_log init "not a git repository"
  warn "Not a git repository."
  if $yes; then
    exec git-go-init -y
  elif confirm "Initialize git repository?"; then
    exec git-go-init
  else
    skip "cancelled"
    exit 0
  fi
fi

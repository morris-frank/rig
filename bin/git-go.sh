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
git_progress_state_reset

usage() {
  say "Usage: git-go [-y] [-h]"
  say "  Auto-commit with confirmation, or auto-initialize if not a git repo"
  say "  -y  push/commit without prompt"
  say "  -h  show this help"
  exit "${1:-0}"
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    -y | --yes) yes=true ;;
    -h | --help) usage 0 ;;
    *) die "unknown option: $1" ;;
  esac
  shift
done

if git rev-parse --git-dir >/dev/null 2>&1; then
  git_progress_log detect "repository found"
  project_type=$(detect_project_type .)
  git_progress_log runtime "project_type=$project_type" false 1 4
  prepare_repo_runtime . "$yes" >/dev/null 2>&1
  git_progress_log runtime "runtime prepared" false 2 4
  if ! git diff --quiet 2>/dev/null || ! git diff --cached --quiet 2>/dev/null ||
    [[ -n "$(git ls-files -o --exclude-standard 2>/dev/null)" ]]; then
    git_progress_log commit "dispatching to git-go-commit" true 3 4
    if $yes; then
      exec env GIT_GO_RUNTIME_READY=1 git-go-commit -y
    else
      exec env GIT_GO_RUNTIME_READY=1 git-go-commit
    fi
  else
    git_progress_log status "no local changes detected" false 4 4
    if [[ -n "$(git remote 2>/dev/null | head -1)" ]]; then
      if $yes; then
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

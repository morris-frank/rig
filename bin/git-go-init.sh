#!/usr/bin/env bash
# git-go-init — initialize git repo with .gitignore, README, optional GitHub remote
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
# shellcheck source=_cli-common.sh
source "$_BIN/_cli-common.sh"

yes=false
git_progress_state_reset

usage() {
  say "Usage: git-go-init [-y] [-h]"
  say "  Initialize repo, optional README and Python env, optional GitHub remote"
  say "  -y  skip confirmation prompts (including GitHub create)"
  exit "${1:-0}"
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    -y|--yes) yes=true ;;
    -h|--help) usage 0 ;;
    *) die "unknown option: $1" ;;
  esac
  shift
done

append_unique_lines() {
  local path=$1; shift
  touch "$path"
  local item
  for item in "$@"; do
    [[ -n "$item" ]] || continue
    grep -Fqx "$item" "$path" || printf '%s\n' "$item" >>"$path"
  done
}

ensure_betterleaks_files() {
  touch .betterleaksignore

  if [[ -f .pre-commit-config.yaml ]]; then
    if ! grep -Fq 'repo: https://github.com/betterleaks/betterleaks' .pre-commit-config.yaml; then
      if ! grep -Eq '^repos:[[:space:]]*$' .pre-commit-config.yaml; then
        printf '\n%s\n' 'repos:' >> .pre-commit-config.yaml
      fi
      printf '\n' >> .pre-commit-config.yaml
      cat >> .pre-commit-config.yaml <<'EOF'
  - repo: https://github.com/betterleaks/betterleaks
    rev: v1.0.1
    hooks:
      - id: betterleaks
EOF
    fi
  else
    cat > .pre-commit-config.yaml <<'EOF'
repos:
  - repo: https://github.com/betterleaks/betterleaks
    rev: v1.0.1
    hooks:
      - id: betterleaks
EOF
  fi
}

choose_project_type() {
  local guessed default_label
  guessed=$(detect_project_type .)
  if $yes || [[ ! -t 0 ]]; then
    case "$guessed" in
      node|python|bare) printf '%s' "$guessed" ;;
      *) printf '%s' node ;;
    esac
    return 0
  fi

  case "$guessed" in
    bare) default_label=bare ;;
    python) default_label=python ;;
    *) default_label=node ;;
  esac

  cli_gum choose --header "Project type" --selected "$default_label" bare node python
}

apply_gitignore_for_type() {
  local project_type=$1
  append_unique_lines .gitignore ".DS_Store"
  case "$project_type" in
    node)
      append_unique_lines .gitignore "node_modules/" "dist/" ".env" ".pnpm-store/"
      ;;
    python)
      append_unique_lines .gitignore "__pycache__/" "*.py[cod]" ".venv/" ".mypy_cache/" ".pytest_cache/"
      ;;
  esac
  if [[ -f ~/.config/git/ignore ]]; then
    while IFS= read -r line; do
      [[ -n "$line" ]] || continue
      grep -Fqx "$line" .gitignore || printf '%s\n' "$line" >> .gitignore
    done < ~/.config/git/ignore
  fi
}

create_pyproject_if_missing() {
  local repo_name=$1
  [[ -f pyproject.toml ]] && return 0
  cat > pyproject.toml <<EOF
[build-system]
requires = ["setuptools>=68"]
build-backend = "setuptools.build_meta"

[project]
name = "$repo_name"
version = "0.1.0"
requires-python = ">=3.10"
dependencies = []
EOF
  ok "created pyproject.toml"
}

init_node_if_missing() {
  [[ -f package.json ]] && return 0
  run_quiet "pnpm init" pnpm init || die "pnpm init failed"
  ok "initialized package.json"
}

choose_github_owner() {
  local gh_user owners=() org owner default_idx=0 parent_folder default_owner
  gh_user=$(gh api user -q .login)

  owners=("$gh_user")
  while IFS= read -r org; do
    [[ -n "$org" && "$org" != "$gh_user" ]] && owners+=("$org")
  done < <(gh org list 2>/dev/null || true)

  parent_folder=$(basename "$(dirname "$(git rev-parse --show-toplevel)")")
  local i
  for i in "${!owners[@]}"; do
    if [[ "$(printf '%s' "${owners[$i]}" | tr '[:upper:]' '[:lower:]')" \
       == "$(printf '%s' "$parent_folder" | tr '[:upper:]' '[:lower:]')" ]]; then
      default_idx=$i
      break
    fi
  done

  default_owner=${owners[$default_idx]}
  for i in "${!owners[@]}"; do
    if [[ $i -eq 0 ]]; then
      owners[$i]="${owners[$i]} (personal)"
    fi
  done
  if [[ $default_idx -eq 0 ]]; then
    default_owner="${default_owner} (personal)"
  fi
  owner=$(printf '%s\n' "${owners[@]}" | cli_gum filter --header "GitHub owner" --placeholder "$default_owner" --select-if-one)
  printf '%s' "${owner%% (personal)}"
}

choose_github_visibility() {
  cli_gum choose --header "Repository visibility" --selected private private public
}

gh_error_message() {
  local err=${1//$'\n'/ }
  err=${err#GraphQL: }
  err=${err% (createRepository)}
  printf '%s' "$err"
}

link_existing_github_repo() {
  local display_target=$1 remote_url
  remote_url=$(gh repo view "$display_target" --json url -q .url) ||
    die "could not find $display_target on GitHub"
  run_quiet "adding origin" git remote add origin "$remote_url"
  run_quiet "push" git push -u origin HEAD || die "push failed"
  ok "connected to $display_target"
}

create_github_repo() {
  local owner visibility repo_name gh_user gh_target display_target log err pid
  [[ -z "$(git remote 2>/dev/null)" ]] || { warn "remote already configured; skipping GitHub create"; return 0; }

  require_cmd gh
  gh auth status >/dev/null 2>&1 || die "gh not authenticated; run: gh auth login"

  gh_user=$(gh api user -q .login)
  owner=$(choose_github_owner)
  visibility=$(choose_github_visibility)
  repo_name=$(repo_basename)
  display_target="$owner/$repo_name"

  if [[ "$owner" == "$gh_user" ]]; then
    gh_target="$repo_name"
  else
    gh_target="$owner/$repo_name"
  fi

  say "$(style_text strong "Creating") $(style_text success "$display_target") ($visibility)"
  log=$(mktemp "${TMPDIR:-/tmp}/git-go-init.XXXXXX")
  if ! run_capture_quiet "creating GitHub repository" "$log" gh repo create "$gh_target" "--$visibility" --source=. --remote=origin --push; then
    err=$(cat "$log")
    rm -f "$log"
    if [[ "$err" == *"Name already exists"* ]]; then
      warn "$display_target already exists on GitHub"
      if confirm "Connect this folder to the existing repository?"; then
        link_existing_github_repo "$display_target"
      else
        skip "skipped GitHub repository"
      fi
      return 0
    fi
    die "$(gh_error_message "$err")"
  fi
  rm -f "$log"
  ok "remote origin set and pushed"
}

git_progress_log init "initializing repository" false 1 5
run_quiet "initializing repository" git init

repo_name=$(repo_basename)
git_progress_log detect "selecting project type" false 2 5
project_type=$(choose_project_type)

case "$project_type" in
  node)
    git_progress_log runtime "setting up node project" false 3 5
    init_node_if_missing
    if $yes; then
      "$_BIN/git-go-env" --runtime node -q --yes || true
    else
      "$_BIN/git-go-env" --runtime node -q || true
    fi
    source_repo_dotenv . || true
    ;;
  python)
    git_progress_log runtime "setting up python project" false 3 5
    create_pyproject_if_missing "$repo_name"
    if $yes; then
      "$_BIN/git-go-env" --runtime python -q --yes || true
    else
      "$_BIN/git-go-env" --runtime python -q || true
    fi
    source_repo_dotenv . || true
    ;;
  *)
    git_progress_log runtime "using bare project flow" false 3 5
    source_repo_dotenv . || true
    ;;
esac

apply_gitignore_for_type "$project_type"
ensure_betterleaks_files

if [[ ! -f README.md ]]; then
  echo "# ${repo_name}" > README.md
  ok "created README.md with title: ${repo_name}"
fi

if [[ -n "$(git status --short)" ]]; then
  git_progress_log commit "creating bootstrap commit" false 4 5
  run_quiet "staging initial files" git add . || die "failed to stage initial files"
  run_git_commit_quiet "initial commit" git commit -m "chore(init): bootstrap repository" || die "initial commit failed"
  ok "created initial commit"
fi

ok "repository initialized"

if git remote get-url origin >/dev/null 2>&1; then
  :
elif $yes; then
  git_progress_log remote "skipping GitHub remote" false 5 5
  skip "skipped GitHub repository"
elif confirm "Create GitHub repository?"; then
  git_progress_log remote "creating GitHub remote" false 5 5
  create_github_repo
else
  git_progress_log remote "skipping GitHub remote" false 5 5
  skip "skipped GitHub repository"
fi

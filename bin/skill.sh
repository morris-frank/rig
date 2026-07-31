#!/usr/bin/env bash
# skill — run a skill (SKILL.md) on a file through claude or the llm CLI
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

SCRIPT_DIR="$(resolve_script_dir)"
# shellcheck source=.cli-common.sh
source "$SCRIPT_DIR/.cli-common.sh"

LLM_DIR="${MAURICE_LLM_DIR:-${XDG_CONFIG_HOME:-$HOME/.config}/llm-prompts}"
LLM_MODEL_DEFAULT="${MAURICE_LLM_MODEL:-gemini}"
LLM_BACKEND_DEFAULT="${MAURICE_LLM_BACKEND:-claude}"
LLM_STYLE_DEFAULT="${MAURICE_LLM_STYLE:-/Users/mfr/code/soilytix/claude-plugin/general/skills/phrasing/SKILL.md}"
LLM_INSTRUCTION_DEFAULT="Apply the skill given in your system instructions to the provided file content. Return only the result, with no preamble or commentary."

llm_styles_dir() { printf '%s\n' "$LLM_DIR/styles"; }

# Roots searched for skills, in priority order (first match wins on name
# collisions). Each holds <name>/SKILL.md subdirectories. Override with
# MAURICE_SKILL_DIRS (colon-separated).
llm_skill_dirs() {
  if [[ -n "${MAURICE_SKILL_DIRS:-}" ]]; then
    printf '%s\n' "${MAURICE_SKILL_DIRS//:/$'\n'}"
    return 0
  fi
  printf '%s\n' \
    "${XDG_CONFIG_HOME:-$HOME/.config}/skills" \
    "$HOME/code/soilytix/claude-plugin/general/skills" \
    "$HOME/code/soilytix/claude-plugin/engineering/skills"
}

llm_skill_names() {
  # Emit each skill's name (the directory holding its SKILL.md) across all
  # roots, sorted and de-duplicated.
  local dir sub name
  {
    while IFS= read -r dir; do
      [[ -d "$dir" ]] || continue
      for sub in "$dir"/*/; do
        [[ -f "${sub}SKILL.md" ]] || continue
        name="$(basename "$sub")"
        printf '%s\n' "$name"
      done
    done < <(llm_skill_dirs)
  } | sort -u
}

llm_skill_path() {
  # Resolve a skill name to its SKILL.md, first matching root wins.
  local name="$1" dir
  while IFS= read -r dir; do
    if [[ -f "$dir/$name/SKILL.md" ]]; then
      printf '%s\n' "$dir/$name/SKILL.md"
      return 0
    fi
  done < <(llm_skill_dirs)
  return 1
}

llm_resolve_style() {
  # Resolve a style directive to a path: absolute/~ used as-is, otherwise
  # looked up (with or without .md) under the styles dir.
  local style="$1" dir cand
  [[ -n "$style" ]] || return 0
  case "$style" in
    /*) printf '%s\n' "$style"; return 0 ;;
    "~"/*) printf '%s\n' "$HOME/${style#\~/}"; return 0 ;;
  esac
  dir="$(llm_styles_dir)"
  for cand in "$dir/$style" "$dir/$style.md"; do
    [[ -f "$cand" ]] && { printf '%s\n' "$cand"; return 0; }
  done
  printf '%s\n' "$dir/$style"
}

# Parse a skill's SKILL.md into LLM_TPL_MODEL / LLM_TPL_STYLE / LLM_TPL_SUFFIX /
# LLM_TPL_BACKEND / LLM_TPL_PROMPT. The leading `---` frontmatter block may set
# key: value directives (model, style, suffix, backend); any other keys (name,
# description, group) are ignored. Everything after the frontmatter is the
# prompt body, which becomes the model's system prompt.
llm_parse_template() {
  local file="$1" template="$2"
  LLM_TPL_MODEL="$LLM_MODEL_DEFAULT"
  LLM_TPL_STYLE=""
  LLM_TPL_SUFFIX="$template"
  LLM_TPL_BACKEND=""
  LLM_TPL_PROMPT=""

  # A leading `---` opens an optional frontmatter block of key: value
  # directives; everything after it (or the whole file, if absent) is the prompt.
  local line in_fm=false first=true key val
  while IFS= read -r line || [[ -n "$line" ]]; do
    if $first; then
      first=false
      if [[ "$line" == "---" ]]; then
        in_fm=true
        continue
      fi
    fi
    if $in_fm; then
      if [[ "$line" == "---" ]]; then
        in_fm=false
        continue
      fi
      key="${line%%:*}"
      val="${line#*:}"
      key="${key// /}"
      val="${val#"${val%%[![:space:]]*}"}"
      case "$key" in
        model) [[ -n "$val" ]] && LLM_TPL_MODEL="$val" ;;
        style) LLM_TPL_STYLE="$val" ;;
        suffix) [[ -n "$val" ]] && LLM_TPL_SUFFIX="$val" ;;
        backend) [[ -n "$val" ]] && LLM_TPL_BACKEND="$val" ;;
      esac
      continue
    fi
    LLM_TPL_PROMPT+="$line"$'\n'
  done <"$file"

  # Trim trailing whitespace/newlines from the prompt.
  LLM_TPL_PROMPT="${LLM_TPL_PROMPT%"${LLM_TPL_PROMPT##*[![:space:]]}"}"
}

llm_output_path() {
  # myfile.md + suffix rephrase -> myfile.rephrase.md ; no extension -> myfile.rephrase
  local file="$1" suffix="$2" dir base stem ext out_path
  dir="$(dirname "$file")"
  base="$(basename "$file")"
  if [[ "$base" == *.* ]]; then
    stem="${base%.*}"
    ext="${base##*.}"
    out_path="$dir/$stem.$suffix.$ext"
  else
    out_path="$dir/$base.$suffix"
  fi

  if [[ -e "$out_path" ]]; then
    local i=1
    while [[ -e "$out_path" ]]; do
      if [[ "$base" == *.* ]]; then
        out_path="$dir/$stem.$suffix.$i.$ext"
      else
        out_path="$dir/$base.$suffix.$i"
      fi
      ((i++))
    done
  fi

  printf '%s\n' "$out_path"
}

llm_user_prompt() {
  # The user turn: the default instruction plus any --add additions.
  local extra="$1" prompt="$LLM_INSTRUCTION_DEFAULT"
  [[ -n "$extra" ]] && prompt+=$'\n\n'"$extra"
  printf '%s' "$prompt"
}

llm_run_claude() {
  # Run the skill through the local `claude -p`: the skill body is appended to
  # claude's system prompt; the user turn + file content are piped on stdin.
  local system="$1" user="$2" model="$3"
  shift 3
  local -a files=("$@")
  local -a args=(-p --append-system-prompt "$system")
  [[ -n "$model" ]] && args+=(--model "$model")
  {
    printf -- '%s\n\n' "$user"
    for f in "${files[@]}"; do
      printf -- '--- FILE: %s ---\n' "$(basename "$f")"
      cat "$f"
      printf '\n\n'
    done
  } | claude "${args[@]}"
}

llm_run_via_llm() {
  # Run the skill through the `llm` CLI (OpenRouter/Gemini etc.): the skill body
  # is the system prompt (-s), the file is attached as a fragment (-f), and an
  # optional style file is added as a further system fragment (--sf).
  local system="$1" user="$2" model="$3" style_path="$4"
  shift 4
  local -a files=("$@")
  local -a args=("$user" -m "$model" -s "$system")
  [[ -n "$style_path" ]] && args+=(--sf "$style_path")
  for f in "${files[@]}"; do
    args+=(-f "$f")
  done
  llm "${args[@]}"
}

LLM_LAST_OUTPUT=""

llm_execute_skill() {
  local skill="$1" flag_backend="$2" flag_model="$3" flag_style="$4" extra="$5" flag_log="$6"
  shift 6
  local -a files=("$@")

  local tpl_path
  tpl_path="$(llm_skill_path "$skill")" || die "unknown skill: $skill (try 'skill list')"

  local LLM_TPL_MODEL LLM_TPL_STYLE LLM_TPL_SUFFIX LLM_TPL_BACKEND LLM_TPL_PROMPT
  llm_parse_template "$tpl_path" "$skill"
  [[ -n "$LLM_TPL_PROMPT" ]] || die "skill has no prompt body: $tpl_path"

  # Backend: built-in default -> frontmatter -> CLI flag.
  local backend="$LLM_BACKEND_DEFAULT"
  [[ -n "$LLM_TPL_BACKEND" ]] && backend="$LLM_TPL_BACKEND"
  [[ -n "$flag_backend" ]] && backend="$flag_backend"
  case "$backend" in
    claude | or) ;;
    *) die "unknown backend: $backend (use 'claude' or 'or')" ;;
  esac

  if [[ "$backend" == "or" ]]; then
    require_cmd llm
  else
    require_cmd "$backend"
  fi

  local active_style="$LLM_STYLE_DEFAULT"
  [[ -n "$LLM_TPL_STYLE" ]] && active_style="$LLM_TPL_STYLE"
  [[ -n "$flag_style" ]] && active_style="$flag_style"

  local style_path=""
  if [[ -n "$active_style" ]]; then
    style_path="$(llm_resolve_style "$active_style")"
    [[ -f "$style_path" ]] || die "style file not found: $style_path"
  fi

  local out user system
  out="$(llm_output_path "${files[0]}" "$LLM_TPL_SUFFIX")"
  user="$(llm_user_prompt "$extra")"
  system="$LLM_TPL_PROMPT"

  if [[ "$backend" == claude ]]; then
    # `claude` has no system-fragment flag, so fold any style into the system prompt.
    [[ -n "$style_path" ]] && system+=$'\n\n'"$(cat "$style_path")"

    if $flag_log; then
      local log_file="${out}.log"
      {
        printf 'Backend: claude\nModel: %s\n\n' "${flag_model:-default}"
        printf '=== SYSTEM PROMPT ===\n%s\n\n' "$system"
        printf '=== USER PROMPT ===\n%s\n\n' "$user"
        for f in "${files[@]}"; do
          printf '=== FILE: %s ===\n' "$(basename "$f")"
          cat "$f"
          printf '\n\n'
        done
      } > "$log_file"
      ok "wrote log $log_file"
    fi

    ok "$skill [claude:${flag_model:-default}] -> $out"
    llm_run_claude "$system" "$user" "$flag_model" "${files[@]}" > "$out" || {
      rm -f "$out"
      die "claude failed"
    }
  else
    local model="${flag_model:-$LLM_TPL_MODEL}"
    [[ "$model" != openrouter/* ]] && model="openrouter/$model"

    if $flag_log; then
      local log_file="${out}.log"
      {
        printf 'Backend: or (llm)\nModel: %s\n\n' "$model"
        printf '=== SYSTEM PROMPT ===\n%s\n\n' "$system"
        if [[ -n "$style_path" ]]; then
          printf '=== STYLE FRAGMENT ===\n%s\n\n' "$(cat "$style_path")"
        fi
        printf '=== USER PROMPT ===\n%s\n\n' "$user"
        for f in "${files[@]}"; do
          printf '=== FILE: %s ===\n' "$(basename "$f")"
          cat "$f"
          printf '\n\n'
        done
      } > "$log_file"
      ok "wrote log $log_file"
    fi

    ok "$skill [or:$model] -> $out"
    llm_run_via_llm "$system" "$user" "$model" "$style_path" "${files[@]}" > "$out" || {
      rm -f "$out"
      die "or (llm) failed"
    }
  fi
  LLM_LAST_OUTPUT="$out"
  ok "wrote $out"
}

llm_run_stage_args() {
  local -a args=("$@") pos=()
  local flag_backend="" flag_model="" flag_style="" extra="" flag_log=false
  while ((${#args[@]})); do
    case "${args[0]}" in
      --via|-b|--backend) flag_backend="${args[1]:-}"; args=("${args[@]:2}") ;;
      -m|--model) flag_model="${args[1]:-}"; args=("${args[@]:2}") ;;
      -s|--style) flag_style="${args[1]:-}"; args=("${args[@]:2}") ;;
      -a|--add) [[ -n "$extra" ]] && extra+=$'\n\n'; extra+="${args[1]:-}"; args=("${args[@]:2}") ;;
      -l|--log) flag_log=true; args=("${args[@]:1}") ;;
      --) pos+=("${args[@]:1}"); break ;;
      -*) die "unknown flag: ${args[0]} (see 'skill -h')" ;;
      *) pos+=("${args[0]}"); args=("${args[@]:1}") ;;
    esac
  done

  ((${#pos[@]})) || die "no file given (see 'skill -h')"
  local skill=""; local -a files=()
  if [[ ! -f "${pos[0]}" ]]; then
    skill="${pos[0]}"; files=("${pos[@]:1}")
  else
    files=("${pos[@]}")
  fi
  ((${#files[@]})) || die "no file given (see 'skill -h')"
  for f in "${files[@]}"; do [[ -f "$f" ]] || die "file not found: $f"; done
  if [[ -z "$skill" ]]; then
    local names
    names="$(llm_skill_names)"
    [[ -n "$names" ]] || die "no skills found in any skill dir"
    [[ -t 0 ]] || die "no skill given and no interactive terminal to pick one"
    skill="$(cli_gum choose --header "skill for $(basename "${files[0]}")" <<<"$names")" || exit 0
  fi
  [[ -n "$skill" ]] || exit 0
  llm_execute_skill "$skill" "$flag_backend" "$flag_model" "$flag_style" "$extra" "$flag_log" "${files[@]}"
}

llm_plan_stage_output() {
  local -a args=("$@") pos=()
  while ((${#args[@]})); do
    case "${args[0]}" in
      --via|-b|--backend|-m|--model|-s|--style|-a|--add) args=("${args[@]:2}") ;;
      -l|--log) args=("${args[@]:1}") ;;
      --) pos+=("${args[@]:1}"); break ;;
      -*) die "unknown flag: ${args[0]} (see 'skill -h')" ;;
      *) pos+=("${args[0]}"); args=("${args[@]:1}") ;;
    esac
  done
  ((${#pos[@]} >= 2)) || die "a chain LLM stage needs a named skill and input artifact"
  local skill="${pos[0]}" input="${pos[${#pos[@]} - 1]}" tpl
  [[ ! -f "$skill" ]] || die "a chain LLM stage needs a named skill"
  tpl="$(llm_skill_path "$skill")" || die "unknown skill: $skill"
  local LLM_TPL_MODEL LLM_TPL_STYLE LLM_TPL_SUFFIX LLM_TPL_BACKEND LLM_TPL_PROMPT
  llm_parse_template "$tpl" "$skill"
  llm_output_path "$input" "$LLM_TPL_SUFFIX"
}

llm_chain_confirm_delivery() {
  local artifact="$1" kind="$2"
  say "Delivery  $kind: $artifact"
  if cli_can_gum; then
    cli_gum confirm "Send this $kind to Telegram?" || die "delivery cancelled"
  elif [[ -t 0 ]]; then
    local answer
    read -r -p "Send this $kind to Telegram? [y/N] " answer
    [[ "$answer" =~ ^[Yy]([Ee][Ss])?$ ]] || die "delivery cancelled"
  else
    die "telegram delivery needs a terminal confirmation (or pass --yes)"
  fi
}

cmd_llm_chain() {
  local chain_yes=false chain_dry_run=false
  while [[ "${1:-}" == --yes || "${1:-}" == --dry-run ]]; do
    case "$1" in
      --yes) chain_yes=true ;;
      --dry-run) chain_dry_run=true ;;
    esac
    shift
  done

  local -a stage=() initial=()
  while (($#)) && [[ "$1" != --then ]]; do initial+=("$1"); shift; done
  ((${#initial[@]})) || die "chain needs an initial skill and file"
  if $chain_dry_run; then
    say "Plan      llm ${initial[*]}"
  else
    llm_run_stage_args "${initial[@]}"
  fi

  local artifact="${LLM_LAST_OUTPUT:-}" artifact_kind=text
  if $chain_dry_run; then
    artifact="$(llm_plan_stage_output "${initial[@]}")"
    say "Artifact  $artifact"
  fi

  while (($#)); do
    [[ "$1" == --then ]] || die "expected --then before the next chain stage"
    shift
    stage=()
    while (($#)) && [[ "$1" != --then ]]; do stage+=("$1"); shift; done
    ((${#stage[@]})) || die "--then needs a stage"
    case "${stage[0]}" in
      llm)
        ((${#stage[@]} >= 2)) || die "llm stage needs a skill"
        if $chain_dry_run; then
          say "Plan      ${stage[*]} $artifact"
          artifact="$(llm_plan_stage_output "${stage[@]:1}" "$artifact")"
          say "Artifact  $artifact"
        else
          llm_run_stage_args "${stage[@]:1}" "$artifact"
          artifact="$LLM_LAST_OUTPUT"
          ok "chain artifact $artifact"
        fi
        ;;
      text-to-speech)
        [[ "$artifact_kind" == text ]] || die "text-to-speech needs text input, got $artifact"
        if $chain_dry_run; then
          say "Plan      text-to-speech ${stage[*]:1} $artifact"
          artifact_kind=audio
        else
          artifact="$(text-to-speech --print-output "$artifact" "${stage[@]:1}")"
          [[ -f "$artifact" ]] || die "text-to-speech did not produce an audio file"
          artifact_kind=audio
          ok "chain artifact $artifact"
        fi
        ;;
      telegram-send)
        if $chain_dry_run; then
          say "Plan      telegram-send ${stage[*]:1} $artifact ($artifact_kind)"
          (($# == 0)) || die "telegram-send must be the final chain stage"
          continue
        fi
        local delivery_kind=text; local -a delivery_args=("${stage[@]:1}")
        if [[ "$artifact_kind" == audio ]]; then
          delivery_kind=audio
          delivery_args=(--voice "$artifact" "${delivery_args[@]}")
        else
          delivery_args=(-f "$artifact" "${delivery_args[@]}")
        fi
        (($# == 0)) || die "telegram-send must be the final chain stage"
        $chain_yes || llm_chain_confirm_delivery "$artifact" "$delivery_kind"
        telegram-send "${delivery_args[@]}"
        ;;
      *) die "unsupported chain stage: ${stage[0]} (use llm, text-to-speech, or telegram-send)" ;;
    esac
  done
}

cmd_llm() {
  case "${1:-}" in
    chain)
      shift
      cmd_llm_chain "$@"
      return 0
      ;;
    -h | --help)
      cat <<'EOF'
Usage:
  skill [opts] <skill> <file>...   run a named skill on one or more files
  skill [opts] <file>...           pick a skill interactively, then run it
  skill list                       list available skills
  skill chain [--yes] [--dry-run] <skill> <file> --then <stage>...

Options:
  --via claude|or    backend to run through (default: claude)
  -m, --model NAME   model override (claude model, or OpenRouter model)
  -s, --style PATH   style override (default: phrasing/SKILL.md)
  -a, --add TEXT     extra instruction appended to the prompt (repeatable)
  -l, --log          create a log file sidecar with the exact prompt and model

The skill's SKILL.md body is used as the system prompt; a default instruction
plus any --add text is the user prompt; the file is attached. `claude` runs the
local `claude -p`; `or` runs the `llm` CLI (OpenRouter). Skills are read
from <root>/<name>/SKILL.md across ~/.config/skills and the soilytix
claude-plugin general/engineering skill dirs (override with MAURICE_SKILL_DIRS).
Output is written next to the file as <name>.<skill>.<ext>.

Chain stages are `llm <skill>`, `text-to-speech`, and `telegram-send`.
Each stage receives the previous artifact; intermediate artifacts are retained.
Telegram delivery asks for confirmation unless `chain --yes` is given.
EOF
      return 0
      ;;
    list | "")
      local names
      names="$(llm_skill_names)"
      [[ -n "$names" ]] || die "no skills found in any skill dir"
      printf '%s\n' "$names"
      return 0
      ;;
  esac

  local flag_backend="" flag_model="" flag_style="" extra="" flag_log=false saw_end_of_options=false
  local -a pos=()
  while (($#)); do
    case "$1" in
      --via | -b | --backend) flag_backend="${2:-}"; shift 2 ;;
      -m | --model) flag_model="${2:-}"; shift 2 ;;
      -s | --style) flag_style="${2:-}"; shift 2 ;;
      -a | --add) [[ -n "$extra" ]] && extra+=$'\n\n'; extra+="${2:-}"; shift 2 ;;
      -l | --log) flag_log=true; shift ;;
      --) saw_end_of_options=true; shift; while (($#)); do pos+=("$1"); shift; done ;;
      -*) die "unknown flag: $1 (see 'skill -h')" ;;
      *) pos+=("$1"); shift ;;
    esac
  done

  local -a run_args=()
  [[ -n "$flag_backend" ]] && run_args+=(--via "$flag_backend")
  [[ -n "$flag_model" ]] && run_args+=(--model "$flag_model")
  [[ -n "$flag_style" ]] && run_args+=(--style "$flag_style")
  $flag_log && run_args+=(--log)
  [[ -n "$extra" ]] && run_args+=(--add "$extra")
  $saw_end_of_options && run_args+=(--)
  if ((${#run_args[@]})); then
    llm_run_stage_args "${run_args[@]}" "${pos[@]}"
  else
    llm_run_stage_args "${pos[@]}"
  fi
}

main() {
  cmd_llm "$@"
}

main "$@"

#!/usr/bin/env bash
# skill — run SKILL.md prompts on text; pipe-friendly, multi-skill chains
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
LLM_MODEL_DEFAULT="${MAURICE_LLM_MODEL:-google/gemini-3.5-flash}"
LLM_BACKEND_DEFAULT="${MAURICE_LLM_BACKEND:-claude}"
LLM_STYLE_DEFAULT="${MAURICE_LLM_STYLE:-/Users/mfr/code/soilytix/claude-plugin/general/skills/phrasing/SKILL.md}"
LLM_INSTRUCTION_DEFAULT="Apply the skill given in your system instructions to the provided file content. Return only the result, with no preamble or commentary."

SKILL_LAST_SIDECAR=""
SKILL_FOOTER_HINTS='[Enter]select  [/]filter  [Esc]cancel'

llm_styles_dir() { printf '%s\n' "$LLM_DIR/styles"; }

skill_dirs() {
  if [[ -n "${MAURICE_SKILL_DIRS:-}" ]]; then
    printf '%s\n' "${MAURICE_SKILL_DIRS//:/$'\n'}"
    return 0
  fi
  printf '%s\n' \
    "${XDG_CONFIG_HOME:-$HOME/.config}/skills" \
    "$HOME/code/soilytix/claude-plugin/general/skills" \
    "$HOME/code/soilytix/claude-plugin/engineering/skills"
}

skill_names() {
  local dir sub name
  {
    while IFS= read -r dir; do
      [[ -d "$dir" ]] || continue
      for sub in "$dir"/*/; do
        [[ -f "${sub}SKILL.md" ]] || continue
        name="$(basename "$sub")"
        printf '%s\n' "$name"
      done
    done < <(skill_dirs)
  } | sort -u
}

skill_path_for() {
  local name="$1" dir
  while IFS= read -r dir; do
    if [[ -f "$dir/$name/SKILL.md" ]]; then
      printf '%s\n' "$dir/$name/SKILL.md"
      return 0
    fi
  done < <(skill_dirs)
  return 1
}

llm_resolve_style() {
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

llm_parse_template() {
  local file="$1" template="$2"
  LLM_TPL_MODEL="$LLM_MODEL_DEFAULT"
  LLM_TPL_STYLE=""
  LLM_TPL_SUFFIX="$template"
  LLM_TPL_BACKEND=""
  LLM_TPL_PROMPT=""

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
  LLM_TPL_PROMPT="${LLM_TPL_PROMPT%"${LLM_TPL_PROMPT##*[![:space:]]}"}"
}

unique_path() {
  local path="$1"
  [[ ! -e "$path" ]] && { printf '%s\n' "$path"; return 0; }
  local dir base stem ext i=1
  dir="$(dirname "$path")"
  base="$(basename "$path")"
  if [[ "$base" == *.* ]]; then
    stem="${base%.*}"
    ext="${base##*.}"
    while [[ -e "$dir/$stem.$i.$ext" ]]; do ((i++)); done
    printf '%s\n' "$dir/$stem.$i.$ext"
  else
    while [[ -e "$dir/$base.$i" ]]; do ((i++)); done
    printf '%s\n' "$dir/$base.$i"
  fi
}

dated_base() {
  local stamp
  stamp="$(date '+%Y-%m-%d %H_%M')"
  printf '%s\n' "$(pwd)/$stamp.md"
}

sidecar_path() {
  local base="$1" suffix="$2" dir stem ext out
  dir="$(dirname "$base")"
  base="$(basename "$base")"
  if [[ "$base" != *.* ]]; then
    out="$dir/$base.$suffix"
    unique_path "$out"
    return
  fi
  stem="${base%.*}"
  ext="${base##*.}"
  if [[ "$stem" =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}\ [0-9]{2}_[0-9]{2}$ ]]; then
    out="$dir/$stem $suffix.$ext"
  else
    out="$dir/$stem.$suffix.$ext"
  fi
  unique_path "$out"
}

stdin_available() {
  [[ ! -t 0 ]]
}

read_stdin_if_piped() {
  if stdin_available; then
    cat
  fi
}

pick_skill() {
  local header="${1:-skill}" names picked
  names="$(skill_names)"
  [[ -n "$names" ]] || die "no skills found in any skill dir"
  [[ -t 2 ]] || die "no skill given and no interactive terminal to pick one"
  say "$SKILL_FOOTER_HINTS"
  picked="$(cli_gum filter --placeholder 'filter skills…' --header "$header" <<<"$names")" || exit 0
  [[ -n "$picked" ]] || exit 0
  printf '%s\n' "$picked"
}

pick_file_path() {
  local header="${1:-pick a file to append}" picked
  [[ -t 2 ]] || die "-f needs an interactive terminal for the file picker"
  say "$SKILL_FOOTER_HINTS"
  picked="$(cli_gum file --file --header "$header" .)" || exit 0
  [[ -n "$picked" ]] || exit 0
  [[ -f "$picked" ]] || die "file not found: $picked"
  printf '%s\n' "$picked"
}

multiline_input() {
  local header="${1:-input}" text
  [[ -t 2 ]] || die "no input: pipe stdin, pass -f, or run interactively"
  text="$(cli_gum write --height 12 --placeholder 'Paste text, then submit…' --header "$header")" || exit 0
  [[ -n "$text" ]] || die "empty input"
  printf '%s' "$text"
}

concat_parts() {
  local -a parts=("$@")
  local out="" part
  for part in "${parts[@]}"; do
    [[ -n "$part" ]] || continue
    if [[ -n "$out" ]]; then
      out+=$'\n\n'"$part"
    else
      out="$part"
    fi
  done
  [[ -n "$out" ]] || die "empty input"
  printf '%s' "$out"
}

llm_user_prompt() {
  local extra="$1" prompt="$LLM_INSTRUCTION_DEFAULT"
  [[ -n "$extra" ]] && prompt+=$'\n\n'"$extra"
  printf '%s' "$prompt"
}

llm_run_claude_content() {
  local system="$1" user="$2" model="$3" content="$4" label="$5"
  local -a args=(-p --append-system-prompt "$system")
  [[ -n "$model" ]] && args+=(--model "$model")
  {
    printf -- '%s\n\n' "$user"
    printf -- '--- FILE: %s ---\n' "$label"
    printf -- '%s\n\n' "$content"
  } | claude "${args[@]}"
}

llm_run_via_llm_content() {
  local system="$1" user="$2" model="$3" style_path="$4" content="$5"
  local tmp args=()
  tmp="$(mktemp "${TMPDIR:-/tmp}/skill.XXXXXX")"
  printf '%s' "$content" >"$tmp"
  args=("$user" -m "$model" -s "$system" -f "$tmp")
  [[ -n "$style_path" ]] && args+=(--sf "$style_path")
  llm "${args[@]}"
  rm -f "$tmp"
}

execute_skill_content() {
  local skill="$1" content="$2" label="$3" sidecar_base="$4"
  local flag_backend="$5" flag_model="$6" flag_style="$7" extra="$8" flag_log="$9"
  shift 9

  local tpl_path
  tpl_path="$(skill_path_for "$skill")" || die "unknown skill: $skill (try 'skill list')"

  local LLM_TPL_MODEL LLM_TPL_STYLE LLM_TPL_SUFFIX LLM_TPL_BACKEND LLM_TPL_PROMPT
  llm_parse_template "$tpl_path" "$skill"
  [[ -n "$LLM_TPL_PROMPT" ]] || die "skill has no prompt body: $tpl_path"

  local backend="$LLM_BACKEND_DEFAULT"
  [[ -n "$LLM_TPL_BACKEND" ]] && backend="$LLM_TPL_BACKEND"
  [[ -n "$flag_backend" ]] && backend="$flag_backend"
  case "$backend" in
    claude | or | llm)
      [[ "$backend" == llm ]] && backend=or
      ;;
    *) die "unknown backend: $backend (use 'claude' or 'or'/'llm')" ;;
  esac

  if [[ "$backend" == or ]]; then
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

  local out user system result
  out="$(sidecar_path "$sidecar_base" "$LLM_TPL_SUFFIX")"
  user="$(llm_user_prompt "$extra")"
  system="$LLM_TPL_PROMPT"

  if [[ "$backend" == claude ]]; then
    [[ -n "$style_path" ]] && system+=$'\n\n'"$(cat "$style_path")"
    if $flag_log; then
      local log_file="${out}.log"
      {
        printf 'Backend: claude\nModel: %s\n\n' "${flag_model:-default}"
        printf '=== SYSTEM PROMPT ===\n%s\n\n' "$system"
        printf '=== USER PROMPT ===\n%s\n\n' "$user"
        printf '=== CONTENT ===\n%s\n\n' "$content"
      } >"$log_file"
      ok "wrote log $log_file"
    fi
    ok "$skill [claude:${flag_model:-default}] -> $out"
    result="$(llm_run_claude_content "$system" "$user" "$flag_model" "$content" "$label")" || {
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
        printf '=== CONTENT ===\n%s\n\n' "$content"
      } >"$log_file"
      ok "wrote log $log_file"
    fi
    ok "$skill [or:$model] -> $out"
    result="$(llm_run_via_llm_content "$system" "$user" "$model" "$style_path" "$content")" || {
      rm -f "$out"
      die "or (llm) failed"
    }
  fi

  printf '%s' "$result" >"$out"
  ok "wrote $out"
  SKILL_LAST_SIDECAR="$out"
  printf '%s' "$result"
}

cmd_skill() {
  case "${1:-}" in
    -h | --help)
      cat <<'EOF'
Usage:
  skill                              multiline input, pick skill
  skill <skill>...                   multiline input (or stdin / -f)
  skill -f                           pick file, pick skill
  skill -f <file>                    file input, pick skill
  skill <skill> -f <file>            run skill on file
  skill -f <file> <skill>...         run skill chain on file
  skill list                         list skills

  cat doc.md | skill rephrase
  cat doc.md | skill rephrase writing
  cat doc.md | skill rephrase | skill writing
  cat doc.md | skill rephrase -f       append picked file to stdin
  cat doc.md | skill -f                append file, pick skill

Options:
  -f, --file [PATH]     append file contents (picker when PATH omitted)
  --via claude|or|llm   backend (default: claude)
  -m, --model NAME      model override
  -s, --style PATH      style override
  -a, --add TEXT        extra user instruction (repeatable)
  -l, --log             write .log sidecar with prompt details

Output: final result on stdout; every stage writes a sidecar.
EOF
      return 0
      ;;
    list)
      local names
      names="$(skill_names)"
      [[ -n "$names" ]] || die "no skills found in any skill dir"
      printf '%s\n' "$names"
      return 0
      ;;
  esac

  local -a skills=()
  local flag_backend="" flag_model="" flag_style="" extra="" flag_log=false
  local file_flag=false file_path="" known_path="" sidecar_base="" label="input"
  local stdin_text="" file_text="" pasted="" content="" result=""

  SKILL_LAST_SIDECAR=""
  while (($#)); do
    case "$1" in
      --via | -b | --backend) flag_backend="${2:-}"; shift 2 ;;
      -m | --model) flag_model="${2:-}"; shift 2 ;;
      -s | --style) flag_style="${2:-}"; shift 2 ;;
      -a | --add)
        [[ -n "$extra" ]] && extra+=$'\n\n'
        extra+="${2:-}"
        shift 2
        ;;
      -l | --log) flag_log=true; shift ;;
      -f | --file)
        file_flag=true
        if [[ -n "${2:-}" && "${2:-}" != -* ]]; then
          file_path="$2"
          shift 2
        else
          shift
        fi
        ;;
      --) shift; skills+=("$@"); break ;;
      -*) die "unknown flag: $1 (see 'skill -h')" ;;
      *) skills+=("$1"); shift ;;
    esac
  done

  ((${#skills[@]})) || skills=("$(pick_skill)")
  [[ -n "${skills[0]:-}" ]] || exit 0

  if stdin_available; then
    stdin_text="$(read_stdin_if_piped)"
  fi

  if [[ -n "$file_path" ]]; then
    [[ -f "$file_path" ]] || die "file not found: $file_path"
    known_path="$(cd "$(dirname "$file_path")" && pwd)/$(basename "$file_path")"
    file_text="$(<"$known_path")"
  elif $file_flag; then
    known_path="$(pick_file_path)"
    file_text="$(<"$known_path")"
  fi

  if [[ -z "$stdin_text" && -z "$file_text" ]]; then
    pasted="$(multiline_input "input for ${skills[*]}")"
  fi

  content="$(concat_parts "$stdin_text" "$file_text" "$pasted")"

  if [[ -n "$known_path" ]]; then
    sidecar_base="$known_path"
    label="$(basename "$known_path")"
  else
    sidecar_base="$(dated_base)"
    label="$(basename "$sidecar_base")"
  fi

  result="$content"
  for skill in "${skills[@]}"; do
    result="$(execute_skill_content "$skill" "$result" "$label" "$sidecar_base" \
      "$flag_backend" "$flag_model" "$flag_style" "$extra" "$flag_log")"
    sidecar_base="$SKILL_LAST_SIDECAR"
    label="$(basename "$sidecar_base")"
  done

  printf '%s' "$result"
  [[ "$result" == *$'\n' ]] || printf '\n'
}

main() {
  cmd_skill "$@"
}

main "$@"

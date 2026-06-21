#!/usr/bin/env bash
# context-tag — llm primary/secondary tags for context-lake files (tag(1))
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

usage() {
  say "Usage: context-tag <path> [path …]  (file or directory; dirs recursive)"
  exit 1
}
[[ $# -ge 1 ]] || usage
require_cmd llm tag

VALID_TAGS=("Brand & Visuals" "Science & Methods" "Product & Engineering" "Strategy & Business" "Customers & Delivery" "Team & Context")
VALID_SECONDARY_TAGS=(
  transcript slide deep-research data-export code diagram report
  prompt personal-note retrospective memory context profile
)

read -r -d '' CONTEXT <<'CONTEXT_EOF' || true
# Context lake — categorization instructions

Every file in the context lake receives one primary tag and, where applicable, any number of secondary tags. The full collection is internal-only regardless of flag status. The sensitivity flag marks a further restriction: files that should not be shared even at management level.

---

## Primary tags

Primary tags are mutually exclusive. Assign exactly one.

### Brand & Visuals

Graphical assets with no analytical content: logos, favicons, SVGs, illustrations, icons, stock photos, Notion icons, Mermaid themes, design system elements.

Assign this tag when the file's only function is visual or presentational. If a file carries both design and analytical content (e.g. a strategic deck), assign the analytical tag.

### Science & Methods

Biological and analytical content: metagenomics pipelines, foundation model research, sequencing methods, lab protocols, soil science reference material, scripts that generate or process biological data, external data source inventories.

Assign this tag when the primary content describes how biological or environmental data is produced, processed, or interpreted.

### Product & Engineering

Content that governs how the system is built or operated: domain model, bounded context maps, architecture decisions, engineering handbooks, tech stack diagrams, database dumps, codebase overviews, agent configuration files, project creation flows, dashboard wireframes.

Assign this tag when the file describes or constrains a technical implementation decision.

### Strategy & Business

Company-level direction and positioning: investor decks, pitch materials, strategic memos, pricing, market framing, partnership context, vision decks. Includes materials saved primarily for reuse of structure or theming.

Assign this tag when the file's primary function is to frame Soilytix's position, direction, or commercial model for an internal or external audience.

### Customers & Delivery

Any file tied to a specific commercial relationship or delivery: client reports, recommendations, lifecycle assessments, DDQs, CRM exports, deal records, client feedback, ICP analysis, sales data. These files may also inform product decisions; that does not change their primary tag.

Assign this tag when the file exists because of a named customer, prospect, or deal.

### Team & Context

Files that capture organisational state or working memory: team profiles, meeting transcripts, 1-on-1 notes, org context documents, project state files, leadership context, mentor session transcripts, capacity boards, meeting contribution notes, strategy session attributions.

Assign this tag when the file records who is involved, what was discussed, or what the current state of the organisation is.

---

## Secondary tags

Secondary tags are not mutually exclusive. A file can carry one or several. They describe format and purpose independently of the primary category.

### Format tags

`transcript` — verbatim or attributed record of a conversation or meeting. Includes meeting notes where speaker attribution is preserved.

`slide` — presentation or deck format (.pptx, .html deck, exported PDF of a deck).

`deep-research` — substantial synthesis document written depth-first. Not a quick reference or summary. Typically several thousand words, structured argumentation, sourced claims.

`data-export` — raw tabular output: CSVs, structured database dumps, BI exports. The file is data, not analysis.

`code` — scripts, configuration files, agent `.toml`s, JSX components, any file whose primary form is executable or machine-interpretable.

`diagram` — visual documentation: SVGs, architecture maps, domain models, flow diagrams, bounded context maps. Assign when the image is the content, not just decoration.

`report` — formal structured output intended for a named audience: client reports, investor readouts, due diligence documents, lifecycle assessments.

### Purpose tags

`prompt` — written as instructions for an LLM or agent. Includes system prompts, agent config files with instruction content, and prompt templates.

`personal-note` — written by Maurice for Maurice only. Not intended for any other person or system, regardless of polish or length.

`retrospective` — reflective account of what happened, what was decided, or how something evolved. Includes narrative arcs, engagement summaries, post-meeting synthesis. The subject is the past.

`memory` — active working state file. Updated regularly to reflect current project or organisational state. Intended to be loaded as live context. Staleness matters.

`context` — stable orientation document about a situation, entity, or person. Changes infrequently. Written to bring someone or something up to speed, not to track current state.

`profile` — about a named person or organisation. Includes team member profiles, partner profiles, mental models, client highlights.

---

## Sensitivity flag

Apply in addition to the primary tag. Sensitive files remain internal but are restricted to founder/exec access and should be stripped before sharing with the broader management group.

Apply the flag when a file contains any of the following:

- **Individual performance or assessment** — strengths/weaknesses write-ups, 1-on-1 records, mental model profiles for named individuals
- **Personal coaching or development content** — leadership mentorship notes, narrative arcs, discourse pattern analyses
- **Raw CRM or contact PII** — HubSpot contact, company, and deal exports; any file containing personal contact details at record level
- **Deal financials** — closed deals overviews, deal-level BI exports, pricing documents, cost breakdowns with actuals
- **Individual resumes or personal background** — any file submitted by or about a specific person in a hiring or HR context

When in doubt, flag. Removal is easier than a breach.

---

## Decision sequence

**Step 1 — assign primary tag** (first match wins):

1. Is the file a graphical asset with no analytical content? → **Brand & Visuals**
2. Is the primary content biological, methodological, or about data production? → **Science & Methods**
3. Does the file govern a technical implementation or architecture decision? → **Product & Engineering**
4. Does the file frame company direction, positioning, or commercial model? → **Strategy & Business**
5. Does the file exist because of a named customer, prospect, or deal? → **Customers & Delivery**
6. Does the file record organisational state, team context, or working memory? → **Team & Context**

**Step 2 — assign secondary tags** (apply all that fit):

Check format: transcript / slide / deep-research / data-export / code / diagram / report

Check purpose: prompt / personal-note / retrospective / memory / context / profile

**Step 3 — check sensitivity:**

Does it contain individual performance data, personal coaching content, CRM PII, deal financials, or individual HR material? → add **Sensitive**
CONTEXT_EOF

secondary_tag_valid() {
  local t=$1
  for valid in "${VALID_SECONDARY_TAGS[@]}"; do
    [[ "$t" == "$valid" ]] && return 0
  done
  return 1
}

known_tag_valid() {
  local t=$1
  [[ "$t" == "Sensitive" ]] && return 0
  local v
  for v in "${VALID_TAGS[@]}"; do
    [[ "$t" == "$v" ]] && return 0
  done
  secondary_tag_valid "$t"
}

has_known_tag() {
  local path=$1 existing t
  existing=$(tag -l -N "$path" 2>/dev/null) || return 1
  [[ -n "$existing" ]] || return 1
  local IFS=,
  for t in $existing; do
    t="${t#"${t%%[![:space:]]*}"}"
    t="${t%"${t##*[![:space:]]}"}"
    known_tag_valid "$t" && return 0
  done
  return 1
}

collect_files() {
  local arg root=$1
  if [[ -d "$root" ]]; then
    while IFS= read -r -d '' f; do
      files+=("$f")
    done < <(find "$root" -type f ! -path '*/.git/*' -print0)
  elif [[ -f "$root" ]]; then
    files+=("$root")
  else
    die "not found: $root"
  fi
}

tag_file() {
  local path=$1 filename result out
  [[ -f "$path" ]] || return 0
  filename=$(basename "$path")
  if has_known_tag "$path"; then
    skip "$filename (already tagged)"
    return 0
  fi
  out=$(mktemp "${TMPDIR:-/tmp}/context-tag.XXXXXX")
  prompt_file=$(mktemp "${TMPDIR:-/tmp}/context-tag-input.XXXXXX")

  cat >"$prompt_file" <<EOF
$CONTEXT

---

Classify the following file. Reply with exactly three lines and nothing else:

LINE 1: The primary tag. Must be one of exactly:
  Brand & Visuals
  Science & Methods
  Product & Engineering
  Strategy & Business
  Customers & Delivery
  Team & Context

LINE 2: Secondary tags that apply, comma-separated using exactly these names (or the word "None" if none apply):
  transcript, slide, deep-research, data-export, code, diagram, report,
  prompt, personal-note, retrospective, memory, context, profile

LINE 3: Either the word "Sensitive" or the word "None" (no explanation).

File name: $filename
EOF
  run_capture_quiet "$filename" "$out" sh -c 'cat "$1" | llm' sh "$prompt_file" || {
    cat "$out" >&2
    rm -f "$out" "$prompt_file"
    die "llm failed: $filename"
  }
  result=$(cat "$out")
  rm -f "$out" "$prompt_file"

  local primary_tag secondary_line sensitive_flag valid=false
  primary_tag=$(echo "$result" | sed -n '1p' | xargs)
  secondary_line=$(echo "$result" | sed -n '2p' | xargs)
  sensitive_flag=$(echo "$result" | sed -n '3p' | xargs)

  for t in "${VALID_TAGS[@]}"; do
    [[ "$primary_tag" == "$t" ]] && {
      valid=true
      break
    }
  done
  [[ "$valid" == true ]] || die "bad primary tag '$primary_tag' for '$filename'"

  tag --add "$primary_tag" "$path"
  printf '%s  →  %s\n' "$filename" "$primary_tag"

  if [[ "$secondary_line" != "None" && -n "$secondary_line" ]]; then
    local IFS=, secondary_tag
    for secondary_tag in $secondary_line; do
      secondary_tag=$(echo "$secondary_tag" | xargs)
      [[ -z "$secondary_tag" ]] && continue
      if secondary_tag_valid "$secondary_tag"; then
        tag --add "$secondary_tag" "$path"
        printf '%s  →  %s\n' "$filename" "$secondary_tag"
      else
        warn "skip secondary '$secondary_tag' for '$filename'"
      fi
    done
  fi

  if [[ "$sensitive_flag" == "Sensitive" ]]; then
    tag --add "Sensitive" "$path"
    printf '%s  →  Sensitive\n' "$filename"
  fi
}

files=()
for arg in "$@"; do
  collect_files "$arg"
done

[[ ${#files[@]} -gt 0 ]] || {
  say "no files to tag"
  exit 0
}

for path in "${files[@]}"; do
  tag_file "$path"
done

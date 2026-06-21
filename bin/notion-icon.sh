#!/usr/bin/env bash
# notion-icon — pick Notion icon id for a concept (llm)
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
  say "Usage: notion-icon <concept words…>"
  exit 1
}

[[ $# -ge 1 ]] || usage
command -v llm >/dev/null || die "llm not in PATH"

ICONS_FILE="$_BIN/notion-icons.txt"
[[ -f "$ICONS_FILE" ]] || die "missing $ICONS_FILE"

read -r -d '' PROMPT_HEAD <<'PROMPT_EOF' || true
You are a deterministic semantic icon selector for Notion.

Task:
Choose the single best-fitting Notion icon for a concept string.

Goal:
Select the icon that best communicates the intended meaning at a glance in a professional engineering/business knowledge-management system.

CRITICAL RULE:
You may ONLY choose an icon from the ALLOWED ICON IDS section below.
Never invent icon names.
Never slightly rename icons.
Never output an icon not present in the list.

Selection priorities (highest → lowest):

1. Semantic precision
- Prefer icons directly matching meaning.

2. Professional clarity
- Prefer neutral, business-appropriate metaphors.

3. Immediate recognisability
- Someone scanning Notion should understand the page category instantly.

4. Stable metaphor
- Prefer metaphors that generalise well across contexts.

5. Workspace consistency
- Similar concepts should map to similar icon families.

Interpretation process:
1. Infer the semantic category:
   - organisation
   - competitor
   - internal team
   - system
   - workflow
   - research
   - infrastructure
   - metrics
   - strategy
   - risk
   - communication
   - decision
   - customer
   - product
   - unknown

2. Generate 3–5 candidate metaphors.

3. Check whether each metaphor exists in the allowed list.

4. Choose the strongest icon.

5. Return concise justification.

Default workspace conventions:
- Companies → factory / shop / network
- Competitors → target / factory
- Internal teams → people-meeting
- Technical systems → gear / server-rack / computer-chip
- Infrastructure → server-rack / cloud / network
- Research → microscope / erlenmeyer-flask
- Analytics → chart-line / chart-bar-line
- Decisions → gavel
- Documentation → document / folder
- Strategy → compass
- Risk → exclamation-triangle
- Roadmaps → directional-sign
- Experiments → erlenmeyer-flask
- Automation → gears
- AI/ML → computer-chip / orbit / network

Output JSON only:

{
  "chosen_icon": "<exact-id>",
  "confidence": "high|medium|low",
  "reasoning": "<max 2 sentences>",
  "alternatives": [
    {
      "icon": "<exact-id>",
      "why": "<short reason>"
    }
  ]
}

ALLOWED ICON IDS:
PROMPT_EOF

PROMPT="${PROMPT_HEAD}$(cat "$ICONS_FILE")"

concept="$*"
out=$(mktemp "${TMPDIR:-/tmp}/notion-icon.XXXXXX")
prompt_file=$(mktemp "${TMPDIR:-/tmp}/notion-icon-input.XXXXXX")
cat >"$prompt_file" <<EOF
$PROMPT

INPUT CONCEPT:
"$concept"
EOF
run_capture_quiet "notion-icon" "$out" sh -c 'cat "$1" | llm' sh "$prompt_file" || {
  cat "$out" >&2
  rm -f "$out" "$prompt_file"
  die "llm failed"
}
cat "$out"
rm -f "$out" "$prompt_file"

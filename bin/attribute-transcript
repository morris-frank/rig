#!/usr/bin/env bash
# attribute-transcript — text-only speaker attribution for formatted transcript notes via llm/OpenRouter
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

MODEL="${ATTRIBUTE_TRANSCRIPT_MODEL:-openrouter/deepseek/deepseek-v4-flash}"
UNKNOWN_LABEL="${ATTRIBUTE_TRANSCRIPT_UNKNOWN_LABEL:-Unknown}"
MIN_CONFIDENCE="${ATTRIBUTE_TRANSCRIPT_MIN_CONFIDENCE:-0.65}"
TRANSCRIPT_HEADING="${ATTRIBUTE_TRANSCRIPT_HEADING:-# Transcript}"

declare -a EXTRA_SPEAKERS=()
declare -a SPEAKER_CONTEXTS=()
declare -a CONTEXT_FILES=()

INPUT_PATH=
OUTPUT_PATH=
JSON_OUT=
IN_PLACE=false
FORCE=false
YES=false
VERBOSE=false

usage() {
  cat <<EOF >&2
Usage: attribute-transcript [options] NOTE.md

Attribute likely speaker labels to the '# Transcript' section of a formatted
Markdown note using llm with an OpenRouter model. The note is preserved except
for the transcript body, which is rewritten as labeled paragraphs.

Options:
  -o, --output PATH              Output path (default: <input>.attributed.md)
  -i, --in-place                 Overwrite the input note
  -m, --model MODEL              llm model (default: $MODEL)
      --speaker NAME             Extra speaker candidate; repeatable
      --speaker-context SPEC     Speaker context as 'Name::description'; repeatable
      --context-file PATH        Extra context file to include; repeatable
      --unknown-label LABEL      Label for uncertain blocks (default: $UNKNOWN_LABEL)
      --min-confidence FLOAT     Below this becomes unknown unless --force (default: $MIN_CONFIDENCE)
      --force                    Force every block to a known speaker
      --json-out PATH            Save raw attribution JSON
  -v, --verbose                  Print extra progress details
  -y, --yes                      Skip overwrite confirmation
  -h, --help                     Show this help

Examples:
  attribute-transcript note.md
  attribute-transcript --in-place --speaker-context "Maurice Frank::CTO and meeting lead" note.md
  attribute-transcript -m openrouter/~anthropic/claude-sonnet-latest note.md
EOF
  exit "${1:-0}"
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    -o|--output)
      [[ $# -ge 2 ]] || die "missing value for $1"
      OUTPUT_PATH=$2
      shift 2
      ;;
    -i|--in-place)
      IN_PLACE=true
      shift
      ;;
    -m|--model)
      [[ $# -ge 2 ]] || die "missing value for $1"
      MODEL=$2
      shift 2
      ;;
    --speaker)
      [[ $# -ge 2 ]] || die "missing value for $1"
      EXTRA_SPEAKERS+=("$2")
      shift 2
      ;;
    --speaker-context)
      [[ $# -ge 2 ]] || die "missing value for $1"
      SPEAKER_CONTEXTS+=("$2")
      shift 2
      ;;
    --context-file)
      [[ $# -ge 2 ]] || die "missing value for $1"
      CONTEXT_FILES+=("$2")
      shift 2
      ;;
    --unknown-label)
      [[ $# -ge 2 ]] || die "missing value for $1"
      UNKNOWN_LABEL=$2
      shift 2
      ;;
    --min-confidence)
      [[ $# -ge 2 ]] || die "missing value for $1"
      MIN_CONFIDENCE=$2
      shift 2
      ;;
    --force)
      FORCE=true
      shift
      ;;
    --json-out)
      [[ $# -ge 2 ]] || die "missing value for $1"
      JSON_OUT=$2
      shift 2
      ;;
    -v|--verbose)
      VERBOSE=true
      shift
      ;;
    -y|--yes)
      YES=true
      shift
      ;;
    -h|--help)
      usage 0
      ;;
    --)
      shift
      break
      ;;
    -*)
      die "unknown option: $1"
      ;;
    *)
      [[ -z "${INPUT_PATH:-}" ]] || die "unexpected argument: $1"
      INPUT_PATH=$1
      shift
      ;;
  esac
done

[[ -n "${INPUT_PATH:-}" ]] || usage 1
[[ -f "$INPUT_PATH" ]] || die "not found: $INPUT_PATH"
require_cmd llm python3

if $IN_PLACE && [[ -n "${OUTPUT_PATH:-}" ]]; then
  die "use either --in-place or --output, not both"
fi

if ! [[ "$MIN_CONFIDENCE" =~ ^(0(\.[0-9]+)?|1(\.0+)?)$ ]]; then
  die "--min-confidence must be between 0 and 1"
fi

if [[ -z "${OUTPUT_PATH:-}" ]]; then
  if $IN_PLACE; then
    OUTPUT_PATH=$INPUT_PATH
  else
    case "$INPUT_PATH" in
      *.md) OUTPUT_PATH="${INPUT_PATH%.md}.attributed.md" ;;
      *) OUTPUT_PATH="${INPUT_PATH}.attributed.md" ;;
    esac
  fi
fi

if [[ "$OUTPUT_PATH" != "$INPUT_PATH" ]]; then
  mkdir -p "$(dirname "$OUTPUT_PATH")"
fi
if [[ -n "${JSON_OUT:-}" ]]; then
  mkdir -p "$(dirname "$JSON_OUT")"
fi

if ((${#CONTEXT_FILES[@]})); then
  for context_file in "${CONTEXT_FILES[@]}"; do
    [[ -f "$context_file" ]] || die "context file not found: $context_file"
  done
fi

if ((${#SPEAKER_CONTEXTS[@]})); then
  for spec in "${SPEAKER_CONTEXTS[@]}"; do
    [[ "$spec" == *"::"* ]] || die "--speaker-context must look like 'Name::description'"
  done
fi

tmpdir=$(mktemp -d "${TMPDIR:-/tmp}/attribute-transcript.XXXXXX")
cleanup() {
  rm -rf "$tmpdir"
}
trap cleanup EXIT

meta_json="$tmpdir/meta.json"
context_json="$tmpdir/context.json"
schema_json="$tmpdir/schema.json"
prompt_txt="$tmpdir/prompt.txt"
response_json="$tmpdir/response.json"
result_json="$tmpdir/result.json"
rendered_note="$tmpdir/rendered.md"
extra_speakers_json="$tmpdir/extra_speakers.json"
speaker_contexts_json="$tmpdir/speaker_contexts.json"
context_files_json="$tmpdir/context_files.json"

say "$(build_log_line --tick 1 --stage parse --detail "extracting note structure" --waiting-on-llm false --elapsed-seconds 0 --current 1 --total 4)"
python3 - "$INPUT_PATH" "$TRANSCRIPT_HEADING" "$meta_json" <<'PY'
import json
import re
import sys
from pathlib import Path

input_path = Path(sys.argv[1])
heading = sys.argv[2]
out_path = Path(sys.argv[3])
text = input_path.read_text(encoding="utf-8")

fm_match = re.match(r"^---\n(.*?)\n---\n", text, re.S)
frontmatter = fm_match.group(1) if fm_match else ""

participants = []
in_participants = False
for raw_line in frontmatter.splitlines():
    if raw_line.startswith("participants:"):
        in_participants = True
        continue
    if in_participants:
        if raw_line.startswith("  - "):
            value = raw_line[4:].strip()
            if (value.startswith('"') and value.endswith('"')) or (value.startswith("'") and value.endswith("'")):
                value = value[1:-1]
            wiki_match = re.fullmatch(r"\[\[(?:people/)?([^\]]+)\]\]", value)
            if wiki_match:
                value = wiki_match.group(1)
            participants.append(value)
        elif raw_line.strip() and not raw_line.startswith(" "):
            break

lines = text.splitlines(keepends=True)
heading_line = None
for idx, line in enumerate(lines):
    if line.strip() == heading:
        heading_line = idx
        break

if heading_line is None:
    raise SystemExit(f"missing transcript heading: {heading}")

body_start = heading_line + 1
while body_start < len(lines) and lines[body_start].strip() == "":
    body_start += 1

body_end = len(lines)
for idx in range(body_start, len(lines)):
    if idx == body_start:
        continue
    if lines[idx].startswith("# "):
        body_end = idx
        break

prefix = "".join(lines[:body_start])
transcript_body = "".join(lines[body_start:body_end]).strip()
suffix = "".join(lines[body_end:])

raw_blocks = re.split(r"\n{2,}", transcript_body) if transcript_body else []
blocks = [block.strip() for block in raw_blocks if block.strip()]
context_text = prefix
if len(context_text) > 12000:
    context_text = context_text[:12000] + "\n\n[context truncated]"

payload = {
    "input_path": str(input_path),
    "participants": participants,
    "transcript_heading": heading,
    "prefix": prefix,
    "suffix": suffix,
    "transcript_body": transcript_body,
    "blocks": blocks,
    "context_text": context_text,
}
out_path.write_text(json.dumps(payload, ensure_ascii=False, indent=2), encoding="utf-8")
PY

if ((${#EXTRA_SPEAKERS[@]})); then
  python3 - "$extra_speakers_json" "${EXTRA_SPEAKERS[@]}" <<'PY'
import json
import sys
from pathlib import Path

Path(sys.argv[1]).write_text(json.dumps(sys.argv[2:], ensure_ascii=False, indent=2), encoding="utf-8")
PY
else
  python3 - "$extra_speakers_json" <<'PY'
import json
import sys
from pathlib import Path

Path(sys.argv[1]).write_text("[]", encoding="utf-8")
PY
fi

if ((${#SPEAKER_CONTEXTS[@]})); then
  python3 - "$speaker_contexts_json" "${SPEAKER_CONTEXTS[@]}" <<'PY'
import json
import sys
from pathlib import Path

Path(sys.argv[1]).write_text(json.dumps(sys.argv[2:], ensure_ascii=False, indent=2), encoding="utf-8")
PY
else
  python3 - "$speaker_contexts_json" <<'PY'
import json
import sys
from pathlib import Path

Path(sys.argv[1]).write_text("[]", encoding="utf-8")
PY
fi

if ((${#CONTEXT_FILES[@]})); then
  python3 - "$context_files_json" "${CONTEXT_FILES[@]}" <<'PY'
import json
import sys
from pathlib import Path

Path(sys.argv[1]).write_text(json.dumps(sys.argv[2:], ensure_ascii=False, indent=2), encoding="utf-8")
PY
else
  python3 - "$context_files_json" <<'PY'
import json
import sys
from pathlib import Path

Path(sys.argv[1]).write_text("[]", encoding="utf-8")
PY
fi

python3 - "$meta_json" "$extra_speakers_json" "$speaker_contexts_json" "$context_files_json" >"$context_json" <<'PY'
import json
import sys
from pathlib import Path

meta = json.loads(Path(sys.argv[1]).read_text(encoding="utf-8"))
extra_speakers = json.loads(Path(sys.argv[2]).read_text(encoding="utf-8"))
speaker_contexts = json.loads(Path(sys.argv[3]).read_text(encoding="utf-8"))
context_files = json.loads(Path(sys.argv[4]).read_text(encoding="utf-8"))

candidates = []
seen = set()

def add_candidate(value: str) -> None:
    value = value.strip()
    if not value or value in seen:
        return
    seen.add(value)
    candidates.append(value)

for participant in meta.get("participants", []):
    add_candidate(participant)
for participant in extra_speakers:
    add_candidate(participant)

speaker_metadata = {}
for spec in speaker_contexts:
    if "::" not in spec:
        continue
    name, description = spec.split("::", 1)
    name = name.strip()
    description = description.strip()
    if not name or not description:
        continue
    add_candidate(name)
    speaker_metadata[name] = description

context_sections = []
for path_str in context_files:
    path = Path(path_str)
    if not path.exists():
        continue
    text = path.read_text(encoding="utf-8")
    if len(text) > 5000:
        text = text[:5000] + "\n\n[context truncated]"
    context_sections.append({"path": str(path), "text": text})

payload = {
    "candidates": candidates,
    "speaker_metadata": speaker_metadata,
    "context_sections": context_sections,
}
print(json.dumps(payload, ensure_ascii=False, indent=2))
PY

candidate_count=$(python3 - "$context_json" <<'PY'
import json, sys
from pathlib import Path
data = json.loads(Path(sys.argv[1]).read_text(encoding="utf-8"))
print(len(data.get("candidates", [])))
PY
)
block_count=$(python3 - "$meta_json" <<'PY'
import json, sys
from pathlib import Path
data = json.loads(Path(sys.argv[1]).read_text(encoding="utf-8"))
print(len(data.get("blocks", [])))
PY
)

(( block_count > 0 )) || die "no transcript blocks found under $TRANSCRIPT_HEADING"
(( candidate_count > 0 )) || die "no speaker candidates found; add --speaker or frontmatter participants"

if $VERBOSE; then
  say "candidates: $candidate_count · blocks: $block_count"
fi

python3 - "$context_json" "$UNKNOWN_LABEL" "$FORCE" "$schema_json" <<'PY'
import json
import sys
from pathlib import Path

context = json.loads(Path(sys.argv[1]).read_text(encoding="utf-8"))
unknown_label = sys.argv[2]
force = sys.argv[3] == "true"
speaker_enum = list(context.get("candidates", []))
if not force:
    speaker_enum.append(unknown_label)

schema = {
    "type": "object",
    "properties": {
        "attributions": {
            "type": "array",
            "items": {
                "type": "object",
                "properties": {
                    "index": {"type": "integer", "minimum": 0},
                    "speaker": {"type": "string", "enum": speaker_enum},
                    "confidence": {"type": "number", "minimum": 0, "maximum": 1},
                    "rationale": {"type": "string"},
                },
                "required": ["index", "speaker", "confidence", "rationale"],
                "additionalProperties": False,
            }
        }
    },
    "required": ["attributions"],
    "additionalProperties": False,
}
Path(sys.argv[4]).write_text(json.dumps(schema, ensure_ascii=False, indent=2), encoding="utf-8")
PY

python3 - "$meta_json" "$context_json" "$FORCE" "$MIN_CONFIDENCE" "$UNKNOWN_LABEL" >"$prompt_txt" <<'PY'
import json
import sys
from pathlib import Path

meta = json.loads(Path(sys.argv[1]).read_text(encoding="utf-8"))
context = json.loads(Path(sys.argv[2]).read_text(encoding="utf-8"))
force = sys.argv[3] == "true"
min_confidence = sys.argv[4]
unknown_label = sys.argv[5]

speaker_metadata = context.get("speaker_metadata", {})
context_sections = context.get("context_sections", [])

print("Attribute likely speakers to transcript blocks from a formatted meeting note.")
print("Use only the provided speaker candidates.")
if force:
    print("You must assign every block to one of the known speaker candidates.")
else:
    print(f"If evidence is weak or ambiguous, use '{unknown_label}'.")
    print(f"Treat confidence below {min_confidence} as insufficient for a named assignment.")
print("Do not rewrite transcript text. Infer only who likely said each block.")
print()
print("Speaker candidates:")
for name in context.get("candidates", []):
    description = speaker_metadata.get(name)
    if description:
        print(f"- {name}: {description}")
    else:
        print(f"- {name}")
print()
print("Meeting note context:")
print(meta.get("context_text", "").strip())
print()
if context_sections:
    print("Additional context files:")
    for section in context_sections:
        print(f"--- {section['path']} ---")
        print(section["text"].strip())
        print()
print("Transcript blocks:")
for index, block in enumerate(meta.get("blocks", [])):
    print(f"[{index}] {block}")
PY

read -r -d '' SYSTEM_PROMPT <<'EOF' || true
You are labeling a meeting transcript by likely speaker.

Return JSON only and follow the schema exactly.
Use conversational cues, topic ownership, meeting dynamics, participant context,
and surrounding note context to attribute each block.

Rules:
- Never invent a speaker outside the provided candidates.
- Prefer uncertainty over overclaiming unless the caller explicitly forces a choice.
- Keep rationales short and concrete.
- Every transcript block must have exactly one attribution entry with the same index.
EOF

say "$(build_log_line --tick 2 --stage prompt --detail "preparing attribution request" --waiting-on-llm false --elapsed-seconds 0 --current 2 --total 4)"
say "$(build_log_line --tick 3 --stage llm --detail "requesting speaker attribution via $MODEL" --waiting-on-llm true --elapsed-seconds 0 --current 3 --total 4)"

run_capture_quiet "attribute-transcript" "$response_json" \
  llm prompt \
    -m "$MODEL" \
    -s "$SYSTEM_PROMPT" \
    --schema "$schema_json" \
    --no-stream \
    -n \
    "$(cat "$prompt_txt")" || {
      [[ -f "$response_json" ]] && cat "$response_json" >&2
      die "llm failed"
    }

python3 - "$response_json" "$meta_json" "$context_json" "$UNKNOWN_LABEL" "$MIN_CONFIDENCE" "$FORCE" "$result_json" <<'PY'
import json
import sys
from pathlib import Path

response_path, meta_path, context_path, unknown_label, min_confidence, force_arg, out_path = sys.argv[1:8]
force = force_arg == "true"
threshold = float(min_confidence)

response = json.loads(Path(response_path).read_text(encoding="utf-8"))
meta = json.loads(Path(meta_path).read_text(encoding="utf-8"))
context = json.loads(Path(context_path).read_text(encoding="utf-8"))
blocks = meta.get("blocks", [])
candidates = set(context.get("candidates", []))

items = response.get("attributions")
if not isinstance(items, list):
    raise SystemExit("llm response missing 'attributions'")

by_index = {}
seen_indexes = set()
for item in items:
    index = item.get("index")
    if not isinstance(index, int):
        raise SystemExit("attribution index must be an integer")
    if index < 0 or index >= len(blocks):
        raise SystemExit(f"invalid attribution index: {index}")
    if index in seen_indexes:
        raise SystemExit(f"duplicate attribution index: {index}")
    seen_indexes.add(index)

    speaker = str(item.get("speaker", "")).strip()
    confidence = float(item.get("confidence", 0))
    rationale = str(item.get("rationale", "")).strip()

    if speaker not in candidates:
        if not force and speaker == unknown_label:
            pass
        else:
            raise SystemExit(f"invalid speaker label: {speaker}")

    if not force and speaker != unknown_label and confidence < threshold:
        speaker = unknown_label

    by_index[index] = {
        "index": index,
        "speaker": speaker,
        "confidence": confidence,
        "rationale": rationale,
        "text": blocks[index],
    }

missing_indexes = [index for index in range(len(blocks)) if index not in by_index]
if missing_indexes:
    print(
        f"warning: expected {len(blocks)} attributions, got {len(items)}; "
        f"marking {len(missing_indexes)} missing block(s) as {unknown_label}",
        file=sys.stderr,
    )
    for index in missing_indexes:
        by_index[index] = {
            "index": index,
            "speaker": unknown_label,
            "confidence": 0,
            "rationale": "model omitted this block",
            "text": blocks[index],
        }

normalized = [by_index[index] for index in range(len(blocks))]
Path(out_path).write_text(json.dumps({"attributions": normalized}, ensure_ascii=False, indent=2), encoding="utf-8")
PY

[[ -n "${JSON_OUT:-}" ]] && cp "$result_json" "$JSON_OUT"

python3 - "$meta_json" "$result_json" "$rendered_note" <<'PY'
import json
import sys
from pathlib import Path

meta = json.loads(Path(sys.argv[1]).read_text(encoding="utf-8"))
result = json.loads(Path(sys.argv[2]).read_text(encoding="utf-8"))
out_path = Path(sys.argv[3])

blocks = []
for item in result.get("attributions", []):
    speaker = item["speaker"]
    text = item["text"].strip()
    blocks.append(f"**{speaker}:** {text}")

rendered = meta["prefix"] + "\n\n".join(blocks).rstrip() + "\n"
if meta.get("suffix"):
    if not rendered.endswith("\n"):
        rendered += "\n"
    rendered += meta["suffix"].lstrip("\n")

out_path.write_text(rendered, encoding="utf-8")
PY

if [[ "$OUTPUT_PATH" == "$INPUT_PATH" ]]; then
  if [[ -f "$OUTPUT_PATH" && $YES == false ]]; then
    confirm "Overwrite $(basename "$OUTPUT_PATH") with attributed transcript?" || {
      skip "aborted"
      exit 0
    }
  fi
fi

say "$(build_log_line --tick 4 --stage write --detail "writing note" --waiting-on-llm false --elapsed-seconds 0 --current 4 --total 4)"
cp "$rendered_note" "$OUTPUT_PATH"
ok "wrote $OUTPUT_PATH"
if [[ -n "${JSON_OUT:-}" ]]; then
  ok "wrote $JSON_OUT"
fi

#!/bin/bash
# Ultrarefactor swarm: context-less pi agents on several OpenRouter models,
# each given one lens, then one synthesis and a per-candidate verification
# pass. Read-only on the target repo: agents work in a throwaway clone under
# runs/<stamp>/src. REPO=/path/to/repo (required), BRANCH (default main).
#
#   ./swarm.sh prep                 clone main, build inventory -> prints RUN dir
#   ./swarm.sh lenses  RUN          fan out roster.tsv (JOBS parallel, default 4)
#   ./swarm.sh synth   RUN          merge lens reports -> report.md, candidates.jsonl
#   ./swarm.sh verify  RUN          one agent per candidate -> verdicts.jsonl
#   ./swarm.sh all                  prep + lenses + synth + verify
#
# DRY_RUN=1 prints every pi invocation instead of running it. Finished
# outputs are skipped, so a re-run resumes. Fill inputs/repo.md and
# inputs/usage.md first.
# Bash 3.2 (macOS /bin/bash): no associative arrays, no mapfile.
set -euo pipefail

HERE=$(cd "$(dirname "$0")" && pwd)
REPO=${REPO:-}
BRANCH=${BRANCH:-main}
JOBS=${JOBS:-4}
SYNTH_MODEL=${SYNTH_MODEL:-anthropic/claude-opus-5.5}
VERIFY_MODEL=${VERIFY_MODEL:-anthropic/claude-sonnet-5.5}
THINKING=${THINKING:-high}

die() { echo "swarm: $*" >&2; exit 2; }

# A private pi config dir: your ~/.pi/agent/auth.json would outrank any env
# key, so the swarm gets an empty one and only SWARM_OPENROUTER_KEY.
export PI_CODING_AGENT_DIR="$HERE/.pi-agent"
mkdir -p "$PI_CODING_AGENT_DIR"
export OPENROUTER_API_KEY=${SWARM_OPENROUTER_KEY:-} # checked in run_pi

# pi with nothing but the repo: no AGENTS.md/CLAUDE.md auto-load, no skills,
# extensions, MCP or project-local config. bash stays on for git log and
# go list; the clone is disposable, the prompt forbids writes.
run_pi() { # model session-name out-file message-file [extra pi args...]
	local model=$1 name=$2 out=$3 msg=$4; shift 4
	local cmd=(pi -p --provider openrouter --model "$model" --thinking "$THINKING"
		--tools read,grep,find,ls,bash
		--no-context-files --no-skills --no-extensions --no-mcp
		--no-prompt-templates --no-themes --no-approve
		--session-dir "$RUN/sessions" --name "$name"
		--append-system-prompt "$HERE/prompts/common.md"
		"$@" "$(cat "$msg")")
	if [ "${DRY_RUN:-}" = 1 ]; then
		printf '(cd %q &&' "$RUN/src"; printf ' %q' "${cmd[@]:0:${#cmd[@]}-1}"; printf ' "$(cat %q)")\n' "$msg"
		return
	fi
	[ -n "$OPENROUTER_API_KEY" ] || die "set SWARM_OPENROUTER_KEY to the swarm-only key"
	# pi and go are mise shims; the clone's mise.toml is untrusted, so have
	# mise ignore it and use the global toolchain.
	export MISE_IGNORED_CONFIG_PATHS="$RUN/src"
	echo "swarm: start $name ($model)" >&2
	if (cd "$RUN/src" && "${cmd[@]}") >"$out.tmp" 2>"$out.log"; then
		mv "$out.tmp" "$out"; echo "swarm: done  $name" >&2
	else
		echo "swarm: FAIL  $name, see $out.log" >&2; return 1
	fi
}

last_block() { # lang file: body of the last ```lang fence
	awk -v l="$1" '$0 ~ "^```"l"$" {b=""; on=1; next} /^```$/ && on {on=0; last=b; next} on {b=b $0 "\n"} END {printf "%s", last}' "$2"
}

prep() {
	[ -d "${REPO:-}/.git" ] || die "set REPO to the target repository"
	grep -q '^- [^ ]' "$HERE/inputs/usage.md" || die "fill inputs/usage.md first"
	grep -q '^<!--' "$HERE/inputs/repo.md" && die "fill inputs/repo.md first (remove the <!-- --> hints)"
	RUN="$HERE/runs/$(date +%Y%m%d-%H%M%S)"
	mkdir -p "$RUN/lenses" "$RUN/verify" "$RUN/sessions" "$RUN/inputs"
	git clone --quiet --no-local --branch "$BRANCH" "$REPO" "$RUN/src"
	cp "$HERE/inputs/usage.md" "$HERE/inputs/repo.md" "$RUN/inputs/"
	inventory >"$RUN/inputs/inventory.md"
	echo "$RUN"
}

inventory() (
	cd "$RUN/src"
	echo "# Inventory (generated, measured)"
	echo; echo "commit $(git rev-parse HEAD) of $(git log -1 --format=%cs), $BRANCH"
	echo; echo "## Tracked lines by top-level directory and extension"
	echo; echo '```'
	git ls-files -z | xargs -0 wc -l 2>/dev/null | awk '$2 != "total" {
		n=split($2,p,"/"); d=(n>1?p[1]:"."); e=$2; sub(/.*\//,"",e); e=(e ~ /\./ ? e : "-"); sub(/.*\./,"",e)
		s[d" ."e]+=$1} END {for (k in s) printf "%8d  %s\n", s[k], k}' | sort -rn | head -60
	echo '```'
	echo; echo "## Directories (depth 2): lines, commits in last 90 days, last commit"
	echo; echo '```'
	git ls-files | awk -F/ 'NF>1 {print $1 (NF>2 ? "/"$2 : "")}' | sort -u | while read -r d; do
		n=$(git ls-files -z -- "$d" | xargs -0 cat 2>/dev/null | wc -l)
		printf '%-48s %8d %4d  %s\n' "$d" "$n" "$(git log --since=90.days --format=%h -- "$d" | wc -l)" "$(git log -1 --format=%cs -- "$d")"
	done | sort -k2 -rn | head -80
	echo '```'
	echo; echo "## Files over 400 lines"
	echo; echo '```'
	git ls-files -z | xargs -0 wc -l 2>/dev/null | awk '$2 != "total" && $1 > 400' | sort -rn | head -60
	echo '```'
	[ -f go.mod ] || exit 0
	mod=$(awk '/^module /{print $2; exit}' go.mod)
	echo; echo "## Internal Go import graph (package: internal imports)"
	echo; echo '```'
	go list -f '{{.ImportPath}}:{{range .Imports}} {{.}}{{end}}' ./... 2>/dev/null |
		awk -v m="$mod/" '{o=$1; sub(m,"",o); for (i=2;i<=NF;i++) if (index($i,m)==1) o=o" "substr($i,length(m)+1); print o}'
	echo '```'
	echo; echo "## Unreachable functions from the main packages (deadcode)"
	echo; echo '```'
	if command -v deadcode >/dev/null; then deadcode ./... 2>&1 | sed "s|^$PWD/||"
	else echo "skipped: deadcode not installed (go install golang.org/x/tools/cmd/deadcode@latest)"; fi
	echo '```'
)

lenses() {
	[ "${DRY_RUN:-}" = 1 ] || echo "swarm: $(grep -cv '^#' "$HERE/roster.tsv") lens runs, $JOBS at a time" >&2
	grep -v '^#' "$HERE/roster.tsv" | grep . | xargs -P "$JOBS" -L1 bash "$0" _lens "$RUN"
}

one_lens() { # lens model
	local lens=$1 model=$2 out="$RUN/lenses/$1--$(echo "$2" | tr / _).md"
	[ -s "$out" ] && return 0
	run_pi "$model" "lens-$lens-$model" "$out" "$HERE/prompts/lens-$lens.md" \
		"@$RUN/inputs/repo.md" "@$RUN/inputs/inventory.md" "@$RUN/inputs/usage.md"
}

synth() {
	ls "$RUN"/lenses/*.md >/dev/null 2>&1 || [ "${DRY_RUN:-}" = 1 ] || die "no lens reports in $RUN/lenses"
	local out="$RUN/synth.md" files=()
	for f in "$RUN"/lenses/*.md; do files+=("@$f"); done
	[ -s "$out" ] || run_pi "$SYNTH_MODEL" synth "$out" "$HERE/prompts/synth.md" \
		"@$RUN/inputs/repo.md" "@$RUN/inputs/inventory.md" "@$RUN/inputs/usage.md" "${files[@]}"
	[ "${DRY_RUN:-}" = 1 ] && return
	last_block jsonl "$out" >"$RUN/candidates.jsonl"
	echo "swarm: $(grep -c . "$RUN/candidates.jsonl") candidates -> $RUN/candidates.jsonl" >&2
}

verify() {
	[ -s "$RUN/candidates.jsonl" ] || die "no $RUN/candidates.jsonl; run synth"
	jq -r '.id' "$RUN/candidates.jsonl" | xargs -P "$JOBS" -n1 bash "$0" _verify "$RUN"
	[ "${DRY_RUN:-}" = 1 ] && return
	for f in "$RUN"/verify/*.md; do
		last_block json "$f" | jq -c . 2>/dev/null || echo "swarm: unparseable verdict, read $f" >&2
	done >"$RUN/verdicts.jsonl"
	echo "swarm: verdicts -> $RUN/verdicts.jsonl" >&2
}

one_verify() { # candidate-id
	local id=$1 out="$RUN/verify/$1.md" msg="$RUN/verify/$1.prompt"
	[ -s "$out" ] && return 0
	{ cat "$HERE/prompts/verify.md"; echo; echo '```json'
	  jq -c --arg id "$id" 'select(.id == $id)' "$RUN/candidates.jsonl"; echo '```'; } >"$msg"
	run_pi "$VERIFY_MODEL" "verify-$id" "$out" "$msg" "@$RUN/inputs/repo.md" "@$RUN/inputs/usage.md"
}

cmd=${1:-}; shift || true
case $cmd in
prep) prep ;;
lenses | synth | verify) RUN=$(cd "${1:?RUN dir}" && pwd); "$cmd" ;; # absolute: run_pi cds into src
all) RUN=$(prep); lenses; synth; verify; echo "$RUN" ;;
_lens) RUN=$1; one_lens "$2" "$3" ;;
_verify) RUN=$1; one_verify "$2" ;;
*) sed -n '2,16p' "$0"; exit 2 ;;
esac

---
name: llm-sessions
description: >-
  Search and reconstruct the local corpus of past LLM coding sessions — every
  Claude Code, Claude Cowork, and OpenAI Codex session and subagent, with their
  prompts, reasoning, tool calls, and failures. Use when the user asks what was
  said, thought, tried, or broken in earlier agent work: "how did we build X",
  "find the session where I asked about Y", "what did the agents try before this
  worked", "reconstruct the history of this file", "which agents worked on Z",
  "where did that go wrong", "how much did I use Opus last week". Also use when
  answering needs evidence from a past session rather than the current repo. Do
  not use for the *current* conversation, for git history (use git), or for
  content that lives in the vault (use obsidian-note or read the file).
---

# llm-sessions — query the local LLM session corpus

Every local agent session is archived as Markdown with a provenance sidecar and
projected into one SQLite index with full-text search. That is ~2 300 sessions,
~177 000 reasoning and tool events, and the parent/child links between them.

Everything is local. There is no MCP server and no network call — shell out to
`browse-session`.

## What is in the corpus

| Unit | Meaning |
| --- | --- |
| **session** | One top-level session, **or** one subagent — a subagent is its own row, keyed `<parent>--agent-<agentId>` and linked upward |
| **round** | One human prompt plus all the agent work that answered it |
| **message** | One turn's prose (`user`, `assistant`, or `system`) |
| **event** | One `reasoning` block, `tool_call`, or `observation` (a tool result, with `is_error`) |
| **link** | A lineage edge: `subagent` (delegation) or `fork` |

Sources are tagged `claude-code`, `claude-cowork`, and `codex`.

## The one thing to get right

**Prose search and event search are different indexes and miss different things.**

- `search` / `overview` search **round prose** — what the human asked and the
  agent said.
- `search-events` searches **reasoning text and tool names, arguments, and
  results** — what the agent thought and actually ran.

A shell command, a file path, a package name, or an error string usually exists
*only inside a tool call or its output*. Searching rounds for `uv sync` returns
nothing while `search-events` finds every invocation. Conversely a discussion
about an idea may never name a tool. **For anything factual about what happened,
run both.**

## Recipes

Rebuild the index after new sessions land (idempotent, ~10 s):

```bash
uv run --project ~/code/morris-frank/luigi ingest-session-claude && uv run --project ~/code/morris-frank/luigi ingest-session-codex && uv run --project ~/code/morris-frank/luigi browse-session index --force
```

All commands below are `uv run --project ~/code/morris-frank/luigi browse-session …`;
`bsx` is used as shorthand.

**Find the sessions behind a piece of work.** Start wide, both indexes:

```bash
bsx search "kb tool vault" -n 10
bsx search-events "kb" --kind tool_call -n 20
```

**Then get the whole effort, not one session.** Take a session id from above and
walk its delegation tree — this is the step that turns one session into the real
multi-agent history:

```bash
bsx tree <session-id>
```

Output is one row per session: id, agent type, start, `<turns>t/<calls>c/<errors>e`,
label. `^` marks an ancestor, indentation marks delegation depth.

**A tree is the parent's whole effort, not just the branch you matched.** Seeding
from a subagent walks up to the root and then back down through *every* sibling
branch. One `kb`-related seed pulled in 100+ `workflow:deep-research` agents that
shared a parent session but had nothing to do with `kb`. So: expand downward from
seeds freely, and when a seed is itself an agent, treat the ancestors as context
and check each sibling branch's label before counting it as part of the work.
Rolled-up totals over an unfiltered tree union will be wrong.

**Read a session.** `bsx show <session-id>` prints the full Markdown transcript
(frontmatter carries `cwd`, `git_branch`, `model`, `parent_session_id`, `usage`).
For a whole window in order, `bsx overview --view rounds --since <date>
--until <date> -q <term>`.

**See what the agents did, not what they said:**

```bash
bsx events --session-id <id> --kind tool_call --limit 500     # every call, in order
bsx events --session-id <id> --kind reasoning --full-text     # the thinking
bsx events --project <repo> --errors --limit 100              # what failed
bsx search-events "lockfile conflict" --errors                # find a failure by text
```

**List and slice sessions:**

```bash
bsx sessions --project <repo> --since 2026-07-01 -n 50
bsx sessions --source codex --model opus -n 20
```

Session listings mix top-level sessions and subagents. When a count has to mean
something, filter: the library exposes `agents=True|False`, and `bsx tree` is the
better tool for "who worked on this".

## Reconstructing a history — the procedure

1. **Locate** with `search` *and* `search-events`. Note every distinct session id.
2. **Expand** each with `bsx tree` and take the union. Subagents are ~a quarter of
   the corpus; skipping this step loses most of a multi-agent effort.
3. **Order** by `start_time` across the union — work moves between sessions and
   between tools, so a single session's internal order is not the timeline.
4. **Read prompts first** (`--view prompts`) for intent, then `--kind reasoning`
   for why, then `--kind tool_call` for what was actually done.
5. **Find the failures** with `--errors` and the `system` turns (`api_error`,
   `turn_aborted`, `compact_boundary`). These are the process evidence.
6. **Cite** session id + turn/round index for every claim.

## Reading the evidence honestly

- **Distinguish the layers.** A prompt is intent. Reasoning is deliberation and
  may be wrong or discarded. A tool call is an attempt. An observation is the
  only record of what actually happened. Never report reasoning as an outcome.
- **Truncation is marked.** Tool arguments are clipped at 4 000 chars, successful
  results at 2 000, errors at 8 000; a clipped payload carries `truncated` and
  `full_length`. Never treat a clipped result as complete — read the original
  transcript when the detail matters.
- **Codex reasoning is thinner by construction.** Codex encrypts its chain of
  thought at rest, so only the surfaced reasoning stream survives. Fewer
  reasoning events in a Codex session is a property of the store, not evidence
  that the agent reasoned less. Do not compare reasoning volume across sources.
- **Codex rarely flags failures structurally.** `is_error` is populated for
  Claude tool results and for Codex patch/MCP envelopes only; a failed `exec`
  reports its exit code in the output text. For Codex, grep the observation text
  as well as filtering `--errors`.
- **Absence is weak evidence.** Sessions get pruned upstream — some archived
  artifacts have no source left, and anything never captured is simply gone. Say
  "not in the corpus", never "did not happen".
- **`agent_type` is often empty.** A default-type `Agent` call records none. Use
  the title/description and the tree position instead of asserting a type.

## Where things live

- Artifacts: `~/.local/share/luigi/ingest-session-{claude,codex}/<key>.md` plus
  `<key>.md.meta.json`
- Index: `~/.local/share/luigi/browse-session/sessions.sqlite` (schema v3)
- Library, for anything the CLI does not expose: `luigi_session_index`
  (`sessions`, `events`, `search_events`, `session_tree`, `session_links`,
  `get_session`, `overview`) — import it rather than opening the SQLite file, so
  the row contracts stay in one place.
- Spec and format survey: `~/code/morris-frank/luigi/docs/spec-llm-session-corpus.md`

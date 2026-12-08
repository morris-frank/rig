#!/usr/bin/env -S uv run --script
# /// script
# requires-python = ">=3.10"
# dependencies = []
# ///
"""minihand — a Freehand-style agent harness in one file: one loop, one bash tool, a context the model edits, a meter.

    minihand "fix the failing test"           # runs in the current directory, with your permissions, no sandbox
    minihand -m openai/gpt-6.1-sol "..."      # any OpenRouter model id; MINIHAND_MODEL sets the default

Talks to OpenRouter (OPENROUTER_API_KEY); cost per turn comes back in the response's usage.
Idea from https://github.com/microsoft/FreeHand.
"""

import argparse
import json
import os
import subprocess
import sys
import time
import urllib.request
from pathlib import Path

PROMPT = """\
You are a coding agent. You run inside a minimal framework: one loop that sends this conversation to you, executes \
the tools you call, and appends their results. Nothing else is decided for you. How you approach the task and how you \
use your context are yours to manage; your goal is to complete the task as efficiently and accurately as possible.

Tool: bash.

Your editable context is stored in {transcript} (JSON: the messages array). The framework writes it after every turn. \
You can edit it to remove, shorten or reorganize anything; if the file changes, your version is what gets sent next. \
Good context management removes irrelevant information so you stay focused.

After each turn the framework appends one line with the turn number, context size, cost so far and elapsed time. \
When the task is done, reply without calling a tool: that reply ends the task, so say what was produced and where."""

TOOLS = [{"type": "function", "function": {
    "name": "bash",
    "description": "Run a shell command in the working directory; returns stdout, stderr and exit code.",
    "parameters": {"type": "object", "additionalProperties": False, "required": ["command"],
                   "properties": {"command": {"type": "string"},
                                  "timeout": {"type": "integer", "description": "seconds, default 120"}}},
}}]


def chat(model: str, msgs: list, key: str) -> dict:
    body = {"model": model, "messages": msgs, "tools": TOOLS, "reasoning": {"effort": "high"}, "usage": {"include": True}}
    req = urllib.request.Request(
        "https://openrouter.ai/api/v1/chat/completions", data=json.dumps(body).encode(),
        headers={"Authorization": f"Bearer {key}", "Content-Type": "application/json"})
    with urllib.request.urlopen(req, timeout=900) as r:
        return json.load(r)


def bash(command: str, timeout: int = 120, limit: int = 30_000) -> str:
    try:
        p = subprocess.run(command, shell=True, capture_output=True, text=True, timeout=timeout)
        out = f"{p.stdout}{p.stderr}\n[exit {p.returncode}]"
    except subprocess.TimeoutExpired:
        out = f"[timed out after {timeout}s]"
    return out if len(out) <= limit else out[: limit // 2] + "\n[...truncated...]\n" + out[-limit // 2 :]


def main() -> None:
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("task", nargs="*")
    ap.add_argument("-m", "--model", default=os.environ.get("MINIHAND_MODEL", "anthropic/claude-opus-5.5"))
    a = ap.parse_args()
    key = os.environ.get("OPENROUTER_API_KEY") or sys.exit("OPENROUTER_API_KEY not set")

    path = Path(".minihand/transcript.json").resolve()
    path.parent.mkdir(exist_ok=True)

    def save(m: list) -> str:
        path.write_text(text := json.dumps(m, indent=1))
        return text

    msgs = [{"role": "system", "content": PROMPT.format(transcript=path)},
            {"role": "user", "content": " ".join(a.task) or input("task> ")}]
    written, start, cost, turn = save(msgs), time.time(), 0.0, 0
    while True:
        turn += 1
        r = chat(a.model, msgs, key)
        if "error" in r:
            sys.exit(f"error: {r['error']}")
        reply = r["choices"][0]["message"]
        msgs.append(reply)
        written = save(msgs)
        cost += r.get("usage", {}).get("cost") or 0
        context = r.get("usage", {}).get("prompt_tokens", 0)

        calls = reply.get("tool_calls") or []
        if not calls:
            print(reply.get("content") or "")
            print(f"[{turn} turns, ${cost:.2f}, {time.time() - start:.0f}s]", file=sys.stderr)
            return

        results = []
        for c in calls:
            try:
                args = json.loads(c["function"]["arguments"] or "{}")
                print(f"$ {args['command']}", file=sys.stderr)
                out = bash(args["command"], int(args.get("timeout", 120)))
            except (ValueError, KeyError) as e:
                out = f"[bad tool call: {e}]"
            results.append({"role": "tool", "tool_call_id": c["id"], "content": out})

        if path.read_text() != written:  # the model edited its own context: its version wins
            msgs = json.loads(path.read_text())
            for m in msgs:  # signed reasoning is bound to the history it came from, so drop it after an edit
                m.pop("reasoning_details", None)
            if msgs[-1]["role"] != "assistant":  # keep the pending tool calls paired with their results
                msgs.append(reply)
        meter = f"[turn {turn} | context {context:,} tok | ${cost:.2f} | {time.time() - start:.0f}s]"
        msgs += results + [{"role": "user", "content": meter}]
        written = save(msgs)


if __name__ == "__main__":
    main()

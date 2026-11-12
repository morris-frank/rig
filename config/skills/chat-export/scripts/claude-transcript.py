#!/usr/bin/env python3
"""Render visible Claude Code messages from an explicitly identified session JSONL to stdout."""
import json, re, sys

NOISE = re.compile(r"<(system-reminder|command-[a-z-]+|local-command-[a-z-]+)>.*?</\1>", re.S)
KEYS = ["command", "file_path", "path", "pattern", "query", "url", "skill", "description", "prompt", "action"]

src = sys.argv[1]

def clean(s): return NOISE.sub("", s or "").strip()

def tool_line(b):
    inp = b.get("input") or {}
    arg = " ".join(str(next((inp[k] for k in KEYS if inp.get(k)), "")).split())
    name = b.get("name", "?").replace("mcp__", "").replace("__", ".")
    return f"{name}: {arg[:160]}{'…' if len(arg) > 160 else ''}" if arg else name

turns, ai_title, custom_title, date = [], None, None, None
for line in open(src, encoding="utf-8"):
    try: d = json.loads(line)
    except ValueError: continue
    t = d.get("type")
    if t == "ai-title": ai_title = d.get("aiTitle") or ai_title; continue
    if t == "custom-title": custom_title = d.get("customTitle") or custom_title; continue
    if t not in ("user", "assistant") or d.get("isMeta") or d.get("isSidechain"): continue
    ts = d.get("timestamp", ""); date = date or ts[:10]
    c = (d.get("message") or {}).get("content")
    blocks = [{"type": "text", "text": c}] if isinstance(c, str) else (c or [])
    if t == "user":
        for e in (b for b in blocks if b.get("type") == "tool_result" and b.get("is_error")):
            ec = e.get("content"); ec = ec if isinstance(ec, str) else " ".join(x.get("text", "") for x in ec or [])
            if turns and turns[-1]["role"] == "assistant": turns[-1]["tools"].append("  ↳ error: " + " ".join(ec.split())[:200])
        text = "\n\n".join(filter(None, (clean(b.get("text")) for b in blocks if b.get("type") == "text")))
        if text: turns.append({"ts": ts, "role": "user", "text": text, "tools": []})
    else:
        if not turns or turns[-1]["role"] != "assistant": turns.append({"ts": ts, "role": "assistant", "text": "", "tools": []})
        cur = turns[-1]
        for b in blocks:
            if b.get("type") == "text" and clean(b.get("text")): cur["text"] = (cur["text"] + "\n\n" + clean(b["text"])).strip()
            elif b.get("type") == "tool_use": cur["tools"].append(tool_line(b))
turns = [x for x in turns if x["text"] or x["tools"]]

out = []
for x in turns:
    out.append(f"### {'Maurice' if x['role'] == 'user' else 'Claude'} · {x['ts'][11:16]}\n")
    if x["text"]: out.append(x["text"] + "\n")
    if x["tools"]:
        out.append(f"<details><summary>{sum(not s.startswith('  ↳') for s in x['tools'])} tool calls</summary>\n")
        out += [("  - " if s.startswith("  ↳") else "- ") + "`" + s.strip().replace("`", "'") + "`" for s in x["tools"]]
        out.append("\n</details>\n")
print("\n".join(out))

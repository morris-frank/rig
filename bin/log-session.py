#!/usr/bin/env python3
"""Save the current Claude Code session to $VAULT/sessions/ and link it from today's daily note.
usage: log-session [--overview-stdin] [title]   (needs $CLAUDE_CODE_SESSION_ID; run from inside the session)"""
import glob, json, os, re, subprocess, sys

VAULT = os.path.expanduser(os.environ.get("MARIO_VAULT_DIR", "~/vault"))
NOISE = re.compile(r"<(system-reminder|command-[a-z-]+|local-command-[a-z-]+)>.*?</\1>", re.S)
KEYS = ["command", "file_path", "path", "pattern", "query", "url", "skill", "description", "prompt", "action"]

sid = os.environ.get("CLAUDE_CODE_SESSION_ID") or sys.exit("log-session: CLAUDE_CODE_SESSION_ID is not set")
src = next(iter(glob.glob(os.path.expanduser(f"~/.claude/projects/*/{sid}.jsonl"))), None) or sys.exit(f"log-session: no transcript for {sid}")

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

args = sys.argv[1:]
overview = ""
if args[:1] == ["--overview-stdin"]:
    overview = sys.stdin.read().strip()
    args = args[1:]
title = " ".join(args).strip() or custom_title or ai_title or f"Claude session {sid[:8]}"
bridge = os.environ.get("CLAUDE_CODE_BRIDGE_SESSION_ID")
claude = f"https://claude.ai/code/{bridge}" if bridge else ""
mario = f"http://127.0.0.1:8081/session?harness=claude-code&id={sid}"
name = f"{date} {re.sub(r'[\\/:*?\"<>|#^\[\]]', '', title)}".strip()

out = ["---", f"title: {json.dumps(title, ensure_ascii=False)}", f"date: {date}", "type: session",
       "harness: claude-code", f"session: {sid}", f"mario: {mario}"] + ([f"claude: {claude}"] if claude else []) + ["---", ""]
if overview:
    out.extend([overview, "", "## Transcript", ""])
for x in turns:
    out.append(f"### {'Maurice' if x['role'] == 'user' else 'Claude'} · {x['ts'][11:16]}\n")
    if x["text"]: out.append(x["text"] + "\n")
    if x["tools"]:
        out.append(f"<details><summary>{sum(not s.startswith('  ↳') for s in x['tools'])} tool calls</summary>\n")
        out += [("  - " if s.startswith("  ↳") else "- ") + "`" + s.strip().replace("`", "'") + "`" for s in x["tools"]]
        out.append("\n</details>\n")
os.makedirs(f"{VAULT}/sessions", exist_ok=True)
with open(f"{VAULT}/sessions/{name}.md", "w", encoding="utf-8") as f: f.write("\n".join(out))

links = " · ".join(filter(None, [f"[claude]({claude})" if claude else f"`claude --resume {sid}`", f"[mario]({mario})"]))
bullet = f"- [[sessions/{name}|{title}]] · {links}"
subprocess.run(["obsidian", "daily:append", f"content={bullet}"], check=True, stdout=subprocess.DEVNULL)
print(f"{VAULT}/sessions/{name}.md ({len(turns)} turns)\n{bullet}")

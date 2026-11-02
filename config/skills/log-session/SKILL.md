---
name: log-session
description: Append the current Claude Code session to today's Obsidian daily note as one bullet with its title, Claude link and mario web UI link.
disable-model-invocation: true
---

Run this exactly once with Bash, then reply with the appended line only.

```bash
id="$CLAUDE_CODE_SESSION_ID"
f=$(command ls ~/.claude/projects/*/"$id".jsonl 2>/dev/null | head -1)
title=$(grep -h '"type":"custom-title"' "$f" | tail -1 | jq -r '.customTitle // empty')
[ -z "$title" ] && title=$(grep -h '"type":"ai-title"' "$f" | tail -1 | jq -r '.aiTitle // empty')
title="${title:-Claude session $id}"
mario="http://127.0.0.1:8081/session?harness=claude-code&id=$id"
if [ -n "$CLAUDE_CODE_BRIDGE_SESSION_ID" ]; then
  line="- [$title](https://claude.ai/code/$CLAUDE_CODE_BRIDGE_SESSION_ID) · [mario]($mario)"
else
  line="- $title · [mario]($mario) · \`claude --resume $id\`"
fi
obsidian daily:append content="$line" && echo "$line"
```

If `$ARGUMENTS` is non-empty, use it as the title instead of the looked-up one.

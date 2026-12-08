#!/usr/bin/env python3
# fanout — send one prompt to several models via OpenRouter, no harness, no memory; one file per answer
import argparse
import concurrent.futures as cf
import datetime as dt
import hashlib
import json
import os
import pathlib
import re
import sys
import urllib.request

DEFAULT_MODELS = [
    "google/gemini-4-argon",
    "openai/gpt-6.1-sol",
    "anthropic/claude-opus-5.5",
    "moonshotai/kimi-k3.1-pro",
]
OUT_ROOT = pathlib.Path(os.environ.get("FANOUT_DIR", "~/vault/fanout")).expanduser()


def ask(model, prompt, web, key):
    body = {"model": model, "messages": [{"role": "user", "content": prompt}], "usage": {"include": True}}
    if web:
        body["plugins"] = [{"id": "web"}]
    req = urllib.request.Request(
        "https://openrouter.ai/api/v1/chat/completions",
        data=json.dumps(body).encode(),
        headers={"Authorization": f"Bearer {key}", "Content-Type": "application/json"},
    )
    with urllib.request.urlopen(req, timeout=900) as r:
        return json.load(r)


def main():
    p = argparse.ArgumentParser(description=__doc__ or "fan one prompt out to several models")
    p.add_argument("files", nargs="+", help="prompt files, concatenated in order ('-' for stdin)")
    p.add_argument("-m", "--model", action="append", help=f"repeatable; default: {', '.join(DEFAULT_MODELS)}")
    p.add_argument("-n", "--name", help="run name (default: first file's stem)")
    p.add_argument("--no-web", action="store_true", help="disable OpenRouter web search")
    a = p.parse_args()

    key = os.environ.get("OPENROUTER_API_KEY") or sys.exit("OPENROUTER_API_KEY not set")
    prompt = "\n\n".join(sys.stdin.read() if f == "-" else pathlib.Path(f).read_text() for f in a.files)
    models = a.model or DEFAULT_MODELS
    sha = hashlib.sha256(prompt.encode()).hexdigest()
    now = dt.datetime.now().astimezone()
    name = a.name or (pathlib.Path(a.files[0]).stem if a.files[0] != "-" else "stdin")
    out = OUT_ROOT / f"{now:%Y-%m-%d %H%M} {name}"
    out.mkdir(parents=True)
    (out / "prompt.md").write_text(prompt)

    def run(model):
        try:
            r = ask(model, prompt, not a.no_web, key)
        except Exception as e:  # keep the other answers when one model fails
            detail = e.read().decode() if hasattr(e, "read") else str(e)
            return model, None, detail
        return model, r, None

    with cf.ThreadPoolExecutor(len(models)) as ex:
        for model, r, err in ex.map(run, models):
            path = out / f"{re.sub(r'[^A-Za-z0-9.-]+', '_', model)}.md"
            if err:
                path.write_text(f"---\nmodel: {model}\nerror: true\n---\n\n{err}\n")
                print(f"✗ {model}: {err[:200]}", file=sys.stderr)
                continue
            msg = r["choices"][0]["message"]
            cites = [x["url_citation"]["url"] for x in msg.get("annotations") or [] if x.get("type") == "url_citation"]
            u = r.get("usage", {})
            meta = {
                "type": "research",
                "resource": "authored",
                "date": now.isoformat(timespec="seconds"),
                "model_requested": model,
                "model_served": r.get("model"),
                "provider": r.get("provider"),
                "prompt_sha256": sha,
                "web_search": not a.no_web,
                "tokens_in": u.get("prompt_tokens"),
                "tokens_out": u.get("completion_tokens"),
                "cost_usd": u.get("cost"),
            }
            front = "\n".join(f"{k}: {json.dumps(v)}" for k, v in meta.items())
            sources = "\n\n## Sources\n\n" + "\n".join(f"- {c}" for c in dict.fromkeys(cites)) if cites else ""
            path.write_text(f"---\n{front}\n---\n\n{msg.get('content') or ''}{sources}\n")
            print(f"✓ {model} · {u.get('completion_tokens')} tok · ${u.get('cost') or 0:.3f}", file=sys.stderr)
    print(out)


if __name__ == "__main__":
    main()

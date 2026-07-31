#!/usr/bin/env python3
"""llm-latency — probe wall-clock latency of fast, cheap OpenRouter models.

Same selection as llm-model-selector.sh: latency-sorted /models, AA /benchmarks
join, intelligence floor, output-price ceiling, last ~6 months, paid only.
Then times `llm prompt`, appends JSONL, and (on a TTY) offers fzf to set
`llm models default openrouter/<id>`.

Examples:

    llm-latency
    llm-latency --dry-run
    llm-latency --limit 10 --min-intelligence 45 --max-output-price 1
    llm-latency --rounds 3
    llm-latency --show
"""

from __future__ import annotations

import argparse
import json
import os
import shutil
import socket
import statistics
import subprocess
import sys
import time
import urllib.error
import urllib.request
import uuid
from concurrent.futures import ThreadPoolExecutor, as_completed
from dataclasses import dataclass
from datetime import datetime
from pathlib import Path
from typing import Any

import ui
from ui import die, faint, ok, say, spin, strong, warn

DEFAULT_PROMPT = "Reply with OK."
DEFAULT_MIN_INTELLIGENCE = 40.0
DEFAULT_MAX_OUTPUT_PRICE = 3.0  # USD / 1M completion tokens
DEFAULT_LIMIT = 15
DEFAULT_TIMEOUT_S = 120.0
DEFAULT_ROUNDS = 1
DEFAULT_JOBS = 1
FRESHNESS_DAYS = 183  # ~6 months, same as llm-model-selector.sh
ERROR_TRUNCATE = 500
TOKENS_PER_M = 1_000_000.0
OPENROUTER_BASE = os.environ.get("OPENROUTER_BASE", "https://openrouter.ai/api/v1")
SIDECAR_ENV = "LLM_LATENCY_SIDECAR"
DEFAULT_SIDECAR = Path.home() / ".local" / "share" / "llm-latency" / "runs.jsonl"
SECRETS_FILE = Path(os.environ.get("CLI_SECRETS_FILE", Path.home() / ".config" / "shell" / "secrets.zsh"))


@dataclass(frozen=True)
class Candidate:
    model_id: str  # openrouter/<id>
    raw_id: str
    name: str
    intelligence_index: float
    output_usd_per_mtok: float


@dataclass
class ProbeResult:
    model: str
    intelligence_index: float | None
    output_usd_per_mtok: float | None
    ms: float
    ok: bool
    exit_code: int
    error: str | None
    prompt: str
    host: str
    run_id: str
    ts: str

    def as_record(self) -> dict[str, Any]:
        return {
            "ts": self.ts,
            "model": self.model,
            "intelligence_index": self.intelligence_index,
            "output_usd_per_mtok": self.output_usd_per_mtok,
            "ms": round(self.ms, 1),
            "ok": self.ok,
            "exit_code": self.exit_code,
            "error": self.error,
            "prompt": self.prompt,
            "host": self.host,
            "run_id": self.run_id,
        }


def require_llm() -> None:
    if not shutil.which("llm"):
        die("llm not found on PATH; install https://llm.datasette.io/")


def require_fzf() -> None:
    if not shutil.which("fzf"):
        die("fzf not found on PATH")


def openrouter_ref(model_id: str) -> str:
    """Ensure exactly one openrouter/ prefix (model_id may already include it)."""
    return model_id if model_id.startswith("openrouter/") else f"openrouter/{model_id}"


def sidecar_path(override: str | None) -> Path:
    return Path(override or os.environ.get(SIDECAR_ENV) or DEFAULT_SIDECAR).expanduser()


def now_iso() -> str:
    return datetime.now().astimezone().isoformat(timespec="seconds")


def load_openrouter_key() -> str:
    env = os.environ.get("OPENROUTER_API_KEY", "").strip()
    if env:
        return env
    if SECRETS_FILE.is_file():
        for raw in SECRETS_FILE.read_text(encoding="utf-8").splitlines():
            line = raw.strip()
            if line.startswith("export "):
                line = line[7:].strip()
            if line.startswith("OPENROUTER_API_KEY="):
                val = line.split("=", 1)[1].strip().strip('"').strip("'")
                if val:
                    return val
    die("OPENROUTER_API_KEY not set — export it or add it to ~/.config/shell/secrets.zsh")
    raise SystemExit(1)


def openrouter_get(path: str, *, key: str, query: str) -> Any:
    url = f"{OPENROUTER_BASE}{path}?{query}"
    req = urllib.request.Request(
        url,
        headers={
            "Authorization": f"Bearer {key}",
            "User-Agent": "llm-latency",
            "Accept": "application/json",
        },
    )
    try:
        with urllib.request.urlopen(req, timeout=60) as resp:
            return json.loads(resp.read().decode("utf-8"))
    except urllib.error.HTTPError as exc:
        body = exc.read().decode("utf-8", errors="replace")[:ERROR_TRUNCATE]
        die(f"OpenRouter GET failed ({exc.code}): {body or exc.reason}")
    except urllib.error.URLError as exc:
        die(f"OpenRouter GET failed: {exc.reason}")
    except json.JSONDecodeError as exc:
        die(f"OpenRouter returned invalid JSON: {exc}")


def fetch_models(key: str) -> list[dict[str, Any]]:
    with spin("fetching models (latency-low-to-high)"):
        # Same query shape as llm-model-selector.sh (bare latency-low-to-high flag).
        payload = openrouter_get(
            "/models",
            key=key,
            query="output_modalities=text&latency-low-to-high",
        )
    rows = payload.get("data") if isinstance(payload, dict) else None
    if not isinstance(rows, list):
        die("OpenRouter /models did not return {data: [...]}")
    return rows


def fetch_benchmarks(key: str) -> dict[str, dict[str, Any]]:
    """AA rows keyed by model_permaslug; keep highest intelligence_index per slug."""
    with spin("fetching artificial-analysis benchmarks"):
        payload = openrouter_get(
            "/benchmarks",
            key=key,
            query="source=artificial-analysis&task_type=intelligence",
        )
    rows = payload.get("data") if isinstance(payload, dict) else None
    if not isinstance(rows, list):
        die("OpenRouter /benchmarks did not return {data: [...]}")
    by_slug: dict[str, dict[str, Any]] = {}
    for row in rows:
        if not isinstance(row, dict):
            continue
        slug = row.get("model_permaslug")
        if not isinstance(slug, str) or not slug:
            continue
        intel = row.get("intelligence_index")
        try:
            score = float(intel) if intel is not None else -1.0
        except (TypeError, ValueError):
            score = -1.0
        prev = by_slug.get(slug)
        if prev is None or score > float(prev.get("intelligence_index") or -1):
            by_slug[slug] = row
    return by_slug


def max_output_usd_per_mtok(model: dict[str, Any]) -> float | None:
    """Highest completion price including long-context overrides → USD/MTok."""
    pricing = model.get("pricing")
    if not isinstance(pricing, dict):
        return None
    values: list[float] = []
    for raw in [pricing.get("completion")] + [o.get("completion") for o in (pricing.get("overrides") or []) if isinstance(o, dict)]:
        if raw is None or raw == "":
            continue
        try:
            values.append(float(raw))
        except (TypeError, ValueError):
            continue
    if not values:
        return None
    return max(values) * TOKENS_PER_M


def select_candidates(
    models: list[dict[str, Any]],
    benchmarks: dict[str, dict[str, Any]],
    *,
    min_intelligence: float,
    max_output_price: float,
    limit: int,
) -> list[Candidate]:
    """Mirror llm-model-selector.sh jq: fresh + paid + AA + price + intel, latency order."""
    cutoff = time.time() - FRESHNESS_DAYS * 24 * 60 * 60
    picked: list[Candidate] = []

    for model in models:
        raw_id = model.get("id")
        if not isinstance(raw_id, str) or not raw_id:
            continue
        if raw_id.endswith(":batch"):
            continue

        created = model.get("created") or 0
        try:
            if float(created) < cutoff:
                continue
        except (TypeError, ValueError):
            continue

        pricing = model.get("pricing") if isinstance(model.get("pricing"), dict) else {}
        try:
            if float(pricing.get("prompt") or 0) <= 0:
                continue
            if float(pricing.get("completion") or 0) <= 0:
                continue
        except (TypeError, ValueError):
            continue

        canonical = model.get("canonical_slug")
        bench = None
        if isinstance(canonical, str):
            bench = benchmarks.get(canonical)
        if bench is None:
            bench = benchmarks.get(raw_id)
        if bench is None:
            continue

        try:
            intel = float(bench["intelligence_index"])
        except (KeyError, TypeError, ValueError):
            continue
        if intel < min_intelligence:
            continue

        out_price = max_output_usd_per_mtok(model)
        if out_price is None:
            continue
        if max_output_price > 0 and out_price > max_output_price:
            continue

        name = model.get("name") if isinstance(model.get("name"), str) else raw_id
        picked.append(
            Candidate(
                model_id=f"openrouter/{raw_id}",
                raw_id=raw_id,
                name=name,
                intelligence_index=intel,
                output_usd_per_mtok=round(out_price, 4),
            )
        )
        if len(picked) >= limit:
            break

    return picked


def run_llm(args: list[str], *, timeout: float | None = None) -> subprocess.CompletedProcess[str]:
    return subprocess.run(["llm", *args], capture_output=True, text=True, timeout=timeout)


def truncate_error(text: str) -> str:
    text = text.strip()
    return text if len(text) <= ERROR_TRUNCATE else text[: ERROR_TRUNCATE - 1] + "…"


def probe_once(
    candidate: Candidate,
    *,
    prompt: str,
    timeout: float,
    run_id: str,
    host: str,
) -> ProbeResult:
    ts = now_iso()
    started = time.perf_counter()
    try:
        proc = run_llm(
            ["prompt", "-m", candidate.model_id, "--no-stream", "-n", prompt],
            timeout=timeout,
        )
        ms = (time.perf_counter() - started) * 1000.0
        ok_flag = proc.returncode == 0
        err = None if ok_flag else truncate_error(proc.stderr or proc.stdout or f"exit {proc.returncode}")
        return ProbeResult(
            model=candidate.model_id,
            intelligence_index=candidate.intelligence_index,
            output_usd_per_mtok=candidate.output_usd_per_mtok,
            ms=ms,
            ok=ok_flag,
            exit_code=proc.returncode,
            error=err,
            prompt=prompt,
            host=host,
            run_id=run_id,
            ts=ts,
        )
    except subprocess.TimeoutExpired:
        ms = (time.perf_counter() - started) * 1000.0
        return ProbeResult(
            model=candidate.model_id,
            intelligence_index=candidate.intelligence_index,
            output_usd_per_mtok=candidate.output_usd_per_mtok,
            ms=ms,
            ok=False,
            exit_code=-1,
            error=f"timeout after {timeout:.0f}s",
            prompt=prompt,
            host=host,
            run_id=run_id,
            ts=ts,
        )
    except OSError as exc:
        ms = (time.perf_counter() - started) * 1000.0
        return ProbeResult(
            model=candidate.model_id,
            intelligence_index=candidate.intelligence_index,
            output_usd_per_mtok=candidate.output_usd_per_mtok,
            ms=ms,
            ok=False,
            exit_code=-1,
            error=truncate_error(str(exc)),
            prompt=prompt,
            host=host,
            run_id=run_id,
            ts=ts,
        )


def append_sidecar(path: Path, record: dict[str, Any]) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    with path.open("a", encoding="utf-8") as fh:
        fh.write(json.dumps(record, ensure_ascii=False) + "\n")


def median_ms(results: list[ProbeResult]) -> float | None:
    oks = [r.ms for r in results if r.ok]
    return float(statistics.median(oks)) if oks else None


def format_intel(value: float | None) -> str:
    return "—" if value is None else f"{value:.1f}"


def format_ms(value: float | None) -> str:
    return "—" if value is None else f"{value:.0f}"


def format_price(value: float | None) -> str:
    if value is None:
        return "—"
    if value < 0.01:
        return f"${value:.3f}"
    if value < 10:
        return f"${value:.2f}"
    return f"${value:.0f}"


def print_candidates(candidates: list[Candidate]) -> None:
    if not candidates:
        warn("no candidates matched the filter")
        return
    print(f"candidates ({len(candidates)}) — OpenRouter latency order")
    print(f"{'intel':>6}  {'$/M out':>8}  model")
    for c in candidates:
        print(f"{format_intel(c.intelligence_index):>6}  {format_price(c.output_usd_per_mtok):>8}  {c.model_id}")


def candidate_fzf_rows(candidates: list[Candidate]) -> list[tuple[str, str]]:
    return [
        (
            f"{format_intel(c.intelligence_index):>6}  {format_price(c.output_usd_per_mtok):>8}  {c.model_id}",
            c.model_id,
        )
        for c in candidates
    ]


def ranked_fzf_rows(rows: list[tuple[Candidate, float | None, bool, str | None]]) -> list[tuple[str, str]]:
    out: list[tuple[str, str]] = []
    for c, ms, ok_flag, _err in rows:
        status = "ok" if ok_flag else "fail"
        out.append(
            (
                f"{format_ms(ms):>7}  {format_intel(c.intelligence_index):>6}  "
                f"{format_price(c.output_usd_per_mtok):>8}  {status:<4}  {c.model_id}",
                c.model_id,
            )
        )
    return out


def fzf_pick_model(rows: list[tuple[str, str]], *, prompt: str = "model> ") -> str | None:
    """Pipe display\\tmodel_id lines to fzf; return selected model_id or None if cancelled."""
    if not rows:
        return None
    require_fzf()
    payload = "\n".join(f"{display}\t{model_id}" for display, model_id in rows)
    try:
        proc = subprocess.run(
            [
                "fzf",
                "--ansi",
                "--delimiter=\t",
                "--with-nth=1",
                "--prompt",
                prompt,
                "--height=60%",
                "--reverse",
                "--cycle",
                "--header=enter → llm models default · esc cancel",
            ],
            input=payload,
            capture_output=True,
            text=True,
        )
    except OSError as exc:
        die(f"fzf failed: {exc}")
    if proc.returncode != 0:
        return None
    line = proc.stdout.strip()
    if not line:
        return None
    return line.split("\t", 1)[-1].strip() or None


def set_llm_default(model_id: str) -> None:
    require_llm()
    ref = openrouter_ref(model_id)
    proc = run_llm(["models", "default", ref])
    if proc.returncode != 0:
        die(f"llm models default failed: {truncate_error(proc.stderr or proc.stdout or f'exit {proc.returncode}')}")
    ok(f"default model → {ref}")


def maybe_pick_and_set(rows: list[tuple[str, str]], *, as_json: bool) -> None:
    if as_json or not rows:
        return
    if not (sys.stdin.isatty() and sys.stdout.isatty()):
        return
    picked = fzf_pick_model(rows)
    if picked is None:
        say(faint("no model selected"))
        return
    set_llm_default(picked)


def print_ranked(rows: list[tuple[Candidate, float | None, bool, str | None]], *, as_json: bool) -> None:
    payload = [
        {
            "model": c.model_id,
            "intelligence_index": c.intelligence_index,
            "output_usd_per_mtok": c.output_usd_per_mtok,
            "ms": None if ms is None else round(ms, 1),
            "ok": ok_flag,
            "error": err,
        }
        for c, ms, ok_flag, err in rows
    ]
    if as_json:
        print(json.dumps(payload, ensure_ascii=False, indent=2))
        return
    if not rows:
        warn("no probe results")
        return
    print(f"{'rank':>4}  {'ms':>7}  {'intel':>6}  {'$/M out':>8}  {'status':<6}  model")
    rank = 0
    for c, ms, ok_flag, err in rows:
        if ok_flag:
            rank += 1
            label, status = f"{rank:>4}", "ok"
        else:
            label, status = "   —", "fail"
        print(
            f"{label}  {format_ms(ms):>7}  {format_intel(c.intelligence_index):>6}  "
            f"{format_price(c.output_usd_per_mtok):>8}  {status:<6}  {c.model_id}"
        )
        if not ok_flag and err:
            print(faint(f"         {err}"))


def show_sidecar(path: Path, *, as_json: bool) -> int:
    if not path.is_file():
        warn(f"no sidecar yet: {path}")
        return 1
    latest: dict[str, dict[str, Any]] = {}
    with path.open(encoding="utf-8") as fh:
        for line_no, line in enumerate(fh, 1):
            line = line.strip()
            if not line:
                continue
            try:
                rec = json.loads(line)
            except json.JSONDecodeError:
                warn(f"skip bad JSONL line {line_no} in {path}")
                continue
            if not isinstance(rec, dict) or not rec.get("ok"):
                continue
            model = rec.get("model")
            if not isinstance(model, str):
                continue
            prev = latest.get(model)
            if prev is None or str(rec.get("ts", "")) >= str(prev.get("ts", "")):
                latest[model] = rec

    rows = sorted(
        latest.values(),
        key=lambda r: (float(r["ms"]) if isinstance(r.get("ms"), (int, float)) else 1e18, r.get("model") or ""),
    )
    if as_json:
        print(json.dumps(rows, ensure_ascii=False, indent=2))
        return 0
    if not rows:
        warn(f"no successful probes in {path}")
        return 1
    say(strong(f"latest ok latency per model ({len(rows)}) — {path}"))
    print(f"{'ms':>7}  {'intel':>6}  {'$/M out':>8}  {'when':<25}  model")
    for rec in rows:
        intel = rec.get("intelligence_index")
        price = rec.get("output_usd_per_mtok")
        ms = rec.get("ms")
        print(
            f"{format_ms(float(ms) if isinstance(ms, (int, float)) else None):>7}  "
            f"{format_intel(float(intel) if isinstance(intel, (int, float)) else None):>6}  "
            f"{format_price(float(price) if isinstance(price, (int, float)) else None):>8}  "
            f"{str(rec.get('ts') or ''):<25}  {rec.get('model')}"
        )
    return 0


def run_probes(
    candidates: list[Candidate],
    *,
    prompt: str,
    timeout: float,
    rounds: int,
    jobs: int,
    sidecar: Path,
    run_id: str,
) -> list[tuple[Candidate, float | None, bool, str | None]]:
    host = socket.gethostname()
    work = [(c, i) for c in candidates for i in range(rounds)]
    by_model: dict[str, list[ProbeResult]] = {c.model_id: [] for c in candidates}
    total = len(work)
    done = 0

    def _one(item: tuple[Candidate, int]) -> ProbeResult:
        return probe_once(item[0], prompt=prompt, timeout=timeout, run_id=run_id, host=host)

    def _record(result: ProbeResult) -> None:
        nonlocal done
        append_sidecar(sidecar, result.as_record())
        by_model[result.model].append(result)
        done += 1
        status = "ok" if result.ok else "fail"
        say(faint(f"[{done}/{total}] {status} {format_ms(result.ms):>5} ms  {result.model}"))

    if jobs <= 1:
        for item in work:
            _record(_one(item))
    else:
        with ThreadPoolExecutor(max_workers=jobs) as pool:
            futures = [pool.submit(_one, item) for item in work]
            for fut in as_completed(futures):
                _record(fut.result())

    ranked: list[tuple[Candidate, float | None, bool, str | None]] = []
    for cand in candidates:
        results = by_model[cand.model_id]
        med = median_ms(results)
        if med is not None:
            ranked.append((cand, med, True, None))
        else:
            last_err = next((r.error for r in reversed(results) if r.error), "all probes failed")
            ranked.append((cand, results[-1].ms if results else None, False, last_err))
    ranked.sort(key=lambda row: (0 if row[2] else 1, row[1] if row[1] is not None else 1e18, row[0].raw_id))
    return ranked


def build_parser() -> argparse.ArgumentParser:
    ap = ui.parser(
        prog="llm-latency",
        banner_command="llm-latency",
        banner_subtitle="fast · cheap OpenRouter models",
        description=__doc__.strip().split("\n\n", 1)[0],
        formatter_class=argparse.RawDescriptionHelpFormatter,
        epilog=(
            "Selection matches llm-model-selector.sh: /models latency-low-to-high,\n"
            "AA /benchmarks, intel floor, $/M out ceiling, last ~6 months, paid only.\n"
            f"Sidecar: {DEFAULT_SIDECAR} (${SIDECAR_ENV} / --sidecar)."
        ),
    )
    ap.add_argument(
        "--min-intelligence",
        type=float,
        default=DEFAULT_MIN_INTELLIGENCE,
        metavar="N",
        help=f"AA intelligence_index floor (default: {DEFAULT_MIN_INTELLIGENCE:g})",
    )
    ap.add_argument(
        "--max-output-price",
        type=float,
        default=DEFAULT_MAX_OUTPUT_PRICE,
        metavar="USD",
        help=f"max completion USD/MTok incl. overrides (default: {DEFAULT_MAX_OUTPUT_PRICE:g}; 0 = no cap)",
    )
    ap.add_argument("--limit", type=int, default=DEFAULT_LIMIT, help=f"max candidates (default: {DEFAULT_LIMIT})")
    ap.add_argument("--prompt", default=DEFAULT_PROMPT, help=f"probe prompt (default: {DEFAULT_PROMPT!r})")
    ap.add_argument(
        "--timeout", type=float, default=DEFAULT_TIMEOUT_S, metavar="SEC", help=f"per-probe timeout (default: {DEFAULT_TIMEOUT_S:g})"
    )
    ap.add_argument("--rounds", type=int, default=DEFAULT_ROUNDS, help=f"probes per model; report median (default: {DEFAULT_ROUNDS})")
    ap.add_argument("-j", "--jobs", type=int, default=DEFAULT_JOBS, help=f"probes in flight (default: {DEFAULT_JOBS})")
    ap.add_argument("--sidecar", help=f"JSONL path (default: {DEFAULT_SIDECAR})")
    ap.add_argument("--dry-run", action="store_true", help="print candidates only; no probes")
    ap.add_argument("--show", action="store_true", help="summarize sidecar (latest ok latency per model)")
    ap.add_argument("--json", action="store_true", help="machine-readable summary on stdout")
    return ap


def main() -> int:
    args = build_parser().parse_args()
    if args.limit < 1:
        die("--limit must be >= 1")
    if args.rounds < 1:
        die("--rounds must be >= 1")
    if args.jobs < 1:
        die("--jobs must be >= 1")
    if args.timeout <= 0:
        die("--timeout must be > 0")
    if args.max_output_price < 0:
        die("--max-output-price must be >= 0 (0 = no cap)")

    path = sidecar_path(args.sidecar)
    if args.show:
        if ui.should_show_banner() and not args.json:
            ui.print_banner("llm-latency", "sidecar summary")
        return show_sidecar(path, as_json=args.json)

    if not args.dry_run:
        require_llm()
    if ui.should_show_banner() and not args.json:
        ui.print_banner("llm-latency", "fast · cheap OpenRouter models")

    key = load_openrouter_key()
    models = fetch_models(key)
    benchmarks = fetch_benchmarks(key)
    candidates = select_candidates(
        models,
        benchmarks,
        min_intelligence=args.min_intelligence,
        max_output_price=args.max_output_price,
        limit=args.limit,
    )
    price_label = "any" if args.max_output_price <= 0 else f"≤${args.max_output_price:g}/M out"
    say(
        faint(
            f"models {len(models)} · AA {len(benchmarks)} · floor {args.min_intelligence:g} · "
            f"price {price_label} · ≤{FRESHNESS_DAYS}d · paid · candidates {len(candidates)}"
        )
    )

    if args.dry_run:
        if args.json:
            print(
                json.dumps(
                    [
                        {
                            "model": c.model_id,
                            "intelligence_index": c.intelligence_index,
                            "output_usd_per_mtok": c.output_usd_per_mtok,
                            "name": c.name,
                        }
                        for c in candidates
                    ],
                    ensure_ascii=False,
                    indent=2,
                )
            )
        else:
            print_candidates(candidates)
            maybe_pick_and_set(candidate_fzf_rows(candidates), as_json=False)
        return 0 if candidates else 1

    if not candidates:
        die("no candidates matched; try lowering --min-intelligence or raising --max-output-price")

    run_id = str(uuid.uuid4())
    say(strong(f"probing {len(candidates)} model(s) × {args.rounds} round(s) (jobs={args.jobs})"))
    say(faint(f"run_id {run_id}"))
    rows = run_probes(
        candidates,
        prompt=args.prompt,
        timeout=args.timeout,
        rounds=args.rounds,
        jobs=args.jobs,
        sidecar=path,
        run_id=run_id,
    )
    print_ranked(rows, as_json=args.json)
    ok_n = sum(1 for _, _, ok_flag, _ in rows if ok_flag)
    ok(f"appended {len(candidates) * args.rounds} probe(s) → {path} ({ok_n}/{len(rows)} models ok)")
    maybe_pick_and_set(ranked_fzf_rows(rows), as_json=args.json)
    return 0 if ok_n else 1


if __name__ == "__main__":
    raise SystemExit(main())

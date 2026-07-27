#!/usr/bin/env python3
"""Claude Code seat and usage report.

Answers one question per person: on a standard seat, what did their Claude Code
usage actually cost the company, and what would the same usage have cost on a
premium seat? Then it looks at the usage pattern behind that number to separate
the part that is structural from the part that has a lever attached.

Three input classes are kept apart on purpose, and every figure in the report
carries the label of the class it came from.

  measured           Claude Code Analytics Admin API,
                     GET /v1/organizations/usage_report/claude_code
                     Per user, per day: tokens by model, estimated cost at API
                     rates, sessions, lines of code, commits, PRs, tool actions.

  operator-supplied  seats.csv. Seat tier per person and, where known, the extra
                     usage actually billed for the period. No Team-plan API
                     exposes billed extra usage, so an owner has to read it out
                     of claude.ai billing settings.

  assumed            pricing.json. Seat prices, API rate card, and the ratio
                     between the premium and standard usage allowance.

  derived            Anything this script computes from the three above. The
                     allowance calibration and the premium counterfactual are
                     both derived, and both are only as good as the billed
                     figures fed in.

Standard library only. Python 3.9 or later.

Usage:
    export ANTHROPIC_ADMIN_KEY=sk-ant-admin...
    python3 claude_usage_report.py --month 2026-06 --seats seats.csv \\
        --out report.md --json report.json --html report.html
"""

from __future__ import annotations

import argparse
import csv
import json
import os
import re
import statistics
import sys
import time
import urllib.error
import urllib.parse
import urllib.request
from collections import defaultdict
from dataclasses import dataclass, field
from datetime import date, datetime, timedelta, timezone
from typing import Any, Dict, Iterable, List, Optional, Sequence, Tuple

API_URL = "https://api.anthropic.com/v1/organizations/usage_report/claude_code"
ANTHROPIC_VERSION = "2023-06-01"
USER_AGENT = "soilytix-claude-usage-report/1.0"
PAGE_LIMIT = 1000

HERE = os.path.dirname(os.path.abspath(__file__))
DEFAULT_PRICING_PATH = os.path.join(HERE, "pricing.json")

MEASURED = "measured"
SUPPLIED = "operator-supplied"
DERIVED = "derived"
ASSUMED = "assumed"

# When the bill accounts for this share or more of the measured usage value, the
# implied allowance collapses towards zero. That almost always means the bill was
# driven by usage this report cannot see, such as Claude on web or desktop, so the
# calibration is not used for the tier estimate.
DEGENERATE_BILL_RATIO = 0.8


# ---------------------------------------------------------------------------
# small helpers
# ---------------------------------------------------------------------------


def eprint(*args: Any) -> None:
    print(*args, file=sys.stderr)


def money(value: Optional[float], places: int = 2) -> str:
    if value is None:
        return "n/a"
    sign = "-" if value < 0 else ""
    return f"{sign}${abs(value):,.{places}f}"


def pct(value: Optional[float], places: int = 0) -> str:
    if value is None:
        return "n/a"
    return f"{value * 100:.{places}f}%"


def thousands(value: Optional[float]) -> str:
    if value is None:
        return "n/a"
    return f"{value:,.0f}"


def daterange(start: date, end: date) -> Iterable[date]:
    day = start
    while day <= end:
        yield day
        day += timedelta(days=1)


def week_start(day: date) -> date:
    """Monday of the ISO week containing day."""
    return day - timedelta(days=day.weekday())


def safe_div(numerator: float, denominator: float) -> Optional[float]:
    if denominator == 0:
        return None
    return numerator / denominator


def days_in_month(year: int, month: int) -> int:
    first = date(year, month, 1)
    next_first = date(year + (month == 12), (month % 12) + 1, 1)
    return (next_first - first).days


def seat_period_factor(start: date, end: date) -> float:
    """Share of a seat's billing period that the report window covers.

    Seats are priced per calendar month while the report window is arbitrary,
    so charging a whole month of seat fee against a fortnight of usage would
    bias every comparison towards the cheaper seat. Each calendar month the
    window touches contributes the fraction of its own days that fall inside
    the window, which gives exactly 1.0 for a whole month.
    """
    covered: Dict[Tuple[int, int], int] = defaultdict(int)
    for day in daterange(start, end):
        covered[(day.year, day.month)] += 1
    return sum(count / days_in_month(y, m) for (y, m), count in covered.items())


# ---------------------------------------------------------------------------
# configuration
# ---------------------------------------------------------------------------


class Pricing:
    def __init__(self, raw: Dict[str, Any]):
        self.raw = raw
        self.as_of: str = raw.get("as_of", "unknown")
        self.currency: str = raw.get("currency", "USD")
        self.seats: Dict[str, Dict[str, float]] = raw["seats"]
        self.models: Dict[str, Dict[str, Any]] = raw["models"]
        self.cache_multipliers: Dict[str, float] = raw.get(
            "cache_multipliers", {"read": 0.1, "write_5m": 1.25}
        )
        self.substitution_target: str = raw.get("substitution_target", "claude-sonnet-5")
        mult = raw.get("allowance", {}).get("session_multiplier_vs_pro", {})
        self.standard_multiplier: float = float(mult.get("standard", 1.25))
        self.premium_multiplier: float = float(mult.get("premium", 6.25))

    def seat_price(self, tier: str, billing: str) -> Optional[float]:
        entry = self.seats.get(tier)
        if not entry:
            return None
        return float(entry[billing])

    def default_premium_ratio(self) -> float:
        if self.standard_multiplier <= 0:
            return 5.0
        return self.premium_multiplier / self.standard_multiplier

    def resolve(self, model_id: str) -> Optional[Tuple[str, Dict[str, Any]]]:
        """Match an API model id against the rate card by longest prefix."""
        if model_id in self.models:
            return model_id, self.models[model_id]
        best: Optional[Tuple[str, Dict[str, Any]]] = None
        for key, entry in self.models.items():
            if model_id.startswith(key):
                if best is None or len(key) > len(best[0]):
                    best = (key, entry)
        return best

    def tier_of(self, model_id: str) -> str:
        resolved = self.resolve(model_id)
        if resolved:
            return str(resolved[1].get("tier", "unknown"))
        for name in ("fable", "mythos", "opus", "sonnet", "haiku"):
            if name in model_id:
                return "fable" if name == "mythos" else name
        return "unknown"


def load_pricing(path: str) -> Pricing:
    with open(path, "r", encoding="utf-8") as handle:
        return Pricing(json.load(handle))


@dataclass
class SeatRecord:
    email: str
    seat: Optional[str]
    billed_extra_usage: Optional[float]
    note: str = ""


def load_seats(path: Optional[str], default_seat: Optional[str]) -> Dict[str, SeatRecord]:
    """Read the operator-supplied roster.

    Columns, case-insensitive, only `email` is required:
        email, seat, billed_extra_usage_usd, note

    Lines whose first cell starts with `#` are treated as comments.
    """
    seats: Dict[str, SeatRecord] = {}
    if not path:
        return seats
    with open(path, "r", encoding="utf-8-sig", newline="") as handle:
        lines = [line for line in handle if not line.lstrip().startswith("#")]
        reader = csv.DictReader(lines)
        if not reader.fieldnames:
            raise SystemExit(f"{path}: empty CSV, expected at least an 'email' column")
        lookup = {name.strip().lower(): name for name in reader.fieldnames}
        if "email" not in lookup:
            raise SystemExit(f"{path}: missing required 'email' column")

        def cell(row: Dict[str, str], key: str) -> str:
            source = lookup.get(key)
            if source is None:
                return ""
            return (row.get(source) or "").strip()

        for row in reader:
            email = cell(row, "email").lower()
            if not email:
                continue
            seat = cell(row, "seat").lower() or default_seat
            if seat and seat not in ("standard", "premium"):
                raise SystemExit(
                    f"{path}: unknown seat '{seat}' for {email}, expected standard or premium"
                )
            billed_raw = cell(row, "billed_extra_usage_usd").replace("$", "").replace(",", "")
            billed: Optional[float] = None
            if billed_raw:
                try:
                    billed = float(billed_raw)
                except ValueError:
                    raise SystemExit(
                        f"{path}: cannot read billed_extra_usage_usd '{billed_raw}' for {email}"
                    )
            seats[email] = SeatRecord(email, seat, billed, cell(row, "note"))
    return seats


# ---------------------------------------------------------------------------
# fetch
# ---------------------------------------------------------------------------


def http_get(url: str, api_key: str, attempts: int = 5) -> Dict[str, Any]:
    request = urllib.request.Request(
        url,
        headers={
            "x-api-key": api_key,
            "anthropic-version": ANTHROPIC_VERSION,
            "accept": "application/json",
            "user-agent": USER_AGENT,
        },
    )
    delay = 2.0
    last_error: Optional[str] = None
    for attempt in range(1, attempts + 1):
        try:
            with urllib.request.urlopen(request, timeout=60) as response:
                return json.loads(response.read().decode("utf-8"))
        except urllib.error.HTTPError as exc:
            body = exc.read().decode("utf-8", "replace")[:600]
            if exc.code in (401, 403):
                raise SystemExit(
                    f"HTTP {exc.code} from the Admin API.\n{body}\n\n"
                    "The Claude Code Analytics endpoint needs an Admin API key "
                    "(sk-ant-admin...). Console organisations create one under "
                    "Console > Settings; Claude Enterprise organisations create a "
                    "scoped key in claude.ai. If your organisation is on a Team "
                    "plan and cannot create one, this report cannot be produced "
                    "from the API and the usage figures have to come from the "
                    "claude.ai usage screen instead."
                )
            if exc.code == 404:
                raise SystemExit(
                    f"HTTP 404 from {url}.\n{body}\n\n"
                    "Either the endpoint is not enabled for this organisation or "
                    "the account type has no Claude Code analytics."
                )
            if exc.code == 429 or exc.code >= 500:
                last_error = f"HTTP {exc.code}: {body}"
                if attempt < attempts:
                    eprint(f"  {last_error} (retry {attempt}/{attempts - 1} in {delay:.0f}s)")
                    time.sleep(delay)
                    delay *= 2
                    continue
            raise SystemExit(f"HTTP {exc.code} from the Admin API.\n{body}")
        except urllib.error.URLError as exc:
            last_error = f"network error: {exc.reason}"
            if attempt < attempts:
                eprint(f"  {last_error} (retry {attempt}/{attempts - 1} in {delay:.0f}s)")
                time.sleep(delay)
                delay *= 2
                continue
            raise SystemExit(last_error)
    raise SystemExit(last_error or "request failed")


def fetch_day(api_key: str, day: date) -> List[Dict[str, Any]]:
    records: List[Dict[str, Any]] = []
    params = {"starting_at": day.isoformat(), "limit": str(PAGE_LIMIT)}
    page: Optional[str] = None
    while True:
        query = dict(params)
        if page:
            query["page"] = page
        payload = http_get(f"{API_URL}?{urllib.parse.urlencode(query)}", api_key)
        records.extend(payload.get("data") or [])
        if not payload.get("has_more"):
            break
        page = payload.get("next_page")
        if not page:
            break
    return records


def fetch_range(
    api_key: Optional[str],
    start: date,
    end: date,
    cache_path: Optional[str],
    offline: bool,
) -> Tuple[Dict[str, List[Dict[str, Any]]], List[str]]:
    """Return ({iso date: [records]}, missing days), reading and writing the cache.

    Missing days are returned rather than only logged. A gap makes every total
    and the allowance calibration understate reality, so the report has to say
    so rather than present partial data as complete.
    """
    cache: Dict[str, List[Dict[str, Any]]] = {}
    if cache_path and os.path.exists(cache_path):
        with open(cache_path, "r", encoding="utf-8") as handle:
            cache = json.load(handle).get("days", {})

    result: Dict[str, List[Dict[str, Any]]] = {}
    missing: List[str] = []
    fetched = 0
    for day in daterange(start, end):
        key = day.isoformat()
        if key in cache:
            result[key] = cache[key]
            continue
        if offline:
            eprint(f"  {key}: missing from cache, skipped (--offline)")
            missing.append(key)
            continue
        if not api_key:
            raise SystemExit("No API key available and no cached data for " + key)
        eprint(f"  fetching {key}")
        result[key] = fetch_day(api_key, day)
        cache[key] = result[key]
        fetched += 1
        time.sleep(0.2)

    if cache_path and fetched:
        with open(cache_path, "w", encoding="utf-8") as handle:
            json.dump({"days": cache}, handle)
        eprint(f"  cache written to {cache_path}")
    return result, missing


# ---------------------------------------------------------------------------
# aggregation
# ---------------------------------------------------------------------------


@dataclass
class Tokens:
    input: float = 0.0
    output: float = 0.0
    cache_read: float = 0.0
    cache_creation: float = 0.0

    def add(self, other: Dict[str, Any]) -> None:
        self.input += float(other.get("input") or 0)
        self.output += float(other.get("output") or 0)
        self.cache_read += float(other.get("cache_read") or 0)
        self.cache_creation += float(other.get("cache_creation") or 0)

    @property
    def total(self) -> float:
        return self.input + self.output + self.cache_read + self.cache_creation

    def as_dict(self) -> Dict[str, float]:
        return {
            "input": self.input,
            "output": self.output,
            "cache_read": self.cache_read,
            "cache_creation": self.cache_creation,
        }


@dataclass
class ModelUsage:
    model: str
    tokens: Tokens = field(default_factory=Tokens)
    cost: float = 0.0


@dataclass
class Actor:
    key: str
    kind: str  # user_actor | api_actor
    customer_type: str = ""
    subscription_type: Optional[str] = None
    daily_cost: Dict[str, float] = field(default_factory=lambda: defaultdict(float))
    models: Dict[str, ModelUsage] = field(default_factory=dict)
    tokens: Tokens = field(default_factory=Tokens)
    cost: float = 0.0
    sessions: float = 0.0
    lines_added: float = 0.0
    lines_removed: float = 0.0
    commits: float = 0.0
    pull_requests: float = 0.0
    accepted: float = 0.0
    rejected: float = 0.0
    terminals: Dict[str, int] = field(default_factory=lambda: defaultdict(int))
    active_days: set = field(default_factory=set)

    def ingest(self, record: Dict[str, Any], day: str) -> None:
        self.customer_type = record.get("customer_type") or self.customer_type
        self.subscription_type = record.get("subscription_type") or self.subscription_type

        core = record.get("core_metrics") or {}
        self.sessions += float(core.get("num_sessions") or 0)
        loc = core.get("lines_of_code") or {}
        self.lines_added += float(loc.get("added") or 0)
        self.lines_removed += float(loc.get("removed") or 0)
        self.commits += float(core.get("commits_by_claude_code") or 0)
        self.pull_requests += float(core.get("pull_requests_by_claude_code") or 0)

        for action in (record.get("tool_actions") or {}).values():
            if isinstance(action, dict):
                self.accepted += float(action.get("accepted") or 0)
                self.rejected += float(action.get("rejected") or 0)

        terminal = record.get("terminal_type")
        if terminal:
            self.terminals[terminal] += 1

        day_cost = 0.0
        for entry in record.get("model_breakdown") or []:
            model = entry.get("model") or "unknown"
            usage = self.models.setdefault(model, ModelUsage(model))
            token_block = entry.get("tokens") or {}
            usage.tokens.add(token_block)
            self.tokens.add(token_block)
            amount = float((entry.get("estimated_cost") or {}).get("amount") or 0) / 100.0
            usage.cost += amount
            day_cost += amount

        self.cost += day_cost
        self.daily_cost[day] += day_cost
        if day_cost > 0 or core.get("num_sessions"):
            self.active_days.add(day)

    @property
    def reject_rate(self) -> Optional[float]:
        return safe_div(self.rejected, self.accepted + self.rejected)

    @property
    def cache_read_share(self) -> Optional[float]:
        return safe_div(self.tokens.cache_read, self.tokens.cache_read + self.tokens.input)

    def tier_costs(self, pricing: Pricing) -> Dict[str, float]:
        out: Dict[str, float] = defaultdict(float)
        for usage in self.models.values():
            out[pricing.tier_of(usage.model)] += usage.cost
        return dict(out)


def aggregate(days: Dict[str, List[Dict[str, Any]]]) -> Dict[str, Actor]:
    actors: Dict[str, Actor] = {}
    for day, records in sorted(days.items()):
        for record in records:
            actor_block = record.get("actor") or {}
            kind = actor_block.get("type") or "unknown"
            if kind == "user_actor":
                key = (actor_block.get("email_address") or "unknown").lower()
            else:
                key = f"api-key:{actor_block.get('api_key_name') or 'unknown'}"
            actor = actors.get(key)
            if actor is None:
                actor = Actor(key=key, kind=kind)
                actors[key] = actor
            actor.ingest(record, day)
    return actors


# ---------------------------------------------------------------------------
# weekly buckets and allowance calibration
# ---------------------------------------------------------------------------


@dataclass
class WeekBucket:
    start: date
    days_in_period: int
    value: float = 0.0

    @property
    def fraction(self) -> float:
        return self.days_in_period / 7.0


def build_weeks(start: date, end: date) -> List[WeekBucket]:
    counts: Dict[date, int] = defaultdict(int)
    for day in daterange(start, end):
        counts[week_start(day)] += 1
    return [WeekBucket(w, counts[w]) for w in sorted(counts)]


def weekly_values(actor: Actor, start: date, end: date) -> List[WeekBucket]:
    weeks = {bucket.start: bucket for bucket in build_weeks(start, end)}
    for day_iso, amount in actor.daily_cost.items():
        day = date.fromisoformat(day_iso)
        bucket = weeks.get(week_start(day))
        if bucket is not None:
            bucket.value += amount
    return [weeks[key] for key in sorted(weeks)]


def overage(weeks: Sequence[WeekBucket], weekly_allowance: float) -> float:
    """Extra usage implied by a weekly allowance, summed over the period."""
    return sum(max(0.0, w.value - weekly_allowance * w.fraction) for w in weeks)


def calibrate_weekly_allowance(
    weeks: Sequence[WeekBucket], billed: float
) -> Optional[float]:
    """Solve overage(weeks, A) == billed for A.

    overage is continuous and non-increasing in A, so bisection converges.
    Returns None when the observation cannot pin an allowance down, which is the
    case whenever nothing was billed: any allowance at or above peak weekly usage
    explains a zero bill equally well.
    """
    if not weeks or billed <= 0:
        return None
    total = overage(weeks, 0.0)
    if billed >= total:
        # Billed at least as much as the whole measured usage. Either the
        # allowance is zero or usage this script cannot see drove the bill.
        return 0.0
    high = max((w.value / w.fraction) for w in weeks if w.fraction > 0)
    low = 0.0
    for _ in range(120):
        mid = (low + high) / 2.0
        if overage(weeks, mid) > billed:
            low = mid
        else:
            high = mid
    return (low + high) / 2.0


def peak_weekly_rate(weeks: Sequence[WeekBucket]) -> float:
    """Lowest weekly allowance consistent with a zero bill."""
    if not weeks:
        return 0.0
    return max((w.value / w.fraction) for w in weeks if w.fraction > 0)


# ---------------------------------------------------------------------------
# optimisation levers
# ---------------------------------------------------------------------------


@dataclass
class Lever:
    name: str
    amount: Optional[float]
    basis: str
    confidence: str


def model_routing_lever(
    actor: Actor, pricing: Pricing, share: float
) -> Tuple[Optional[float], Dict[str, Any]]:
    """Cost delta from moving a share of top-tier work to the substitution model.

    Priced from the rate card, not from the API cost figure, so it is an assumed
    counterfactual rather than a measurement. Cache reads and cache writes are
    left where they are; only fresh input and output tokens move.
    """
    target = pricing.resolve(pricing.substitution_target)
    if not target:
        return None, {"error": f"substitution target {pricing.substitution_target} not in rate card"}
    target_rates = target[1]

    current = 0.0
    replacement = 0.0
    moved_tokens = 0.0
    models_touched: List[str] = []
    for usage in actor.models.values():
        if pricing.tier_of(usage.model) not in ("opus", "fable"):
            continue
        resolved = pricing.resolve(usage.model)
        if not resolved:
            continue
        rates = resolved[1]
        moving_in = usage.tokens.input * share
        moving_out = usage.tokens.output * share
        if moving_in + moving_out <= 0:
            continue
        models_touched.append(usage.model)
        moved_tokens += moving_in + moving_out
        current += (moving_in * float(rates["input"]) + moving_out * float(rates["output"])) / 1e6
        replacement += (
            moving_in * float(target_rates["input"]) + moving_out * float(target_rates["output"])
        ) / 1e6

    if moved_tokens <= 0:
        return None, {"models": [], "moved_tokens": 0.0}
    return current - replacement, {
        "models": sorted(models_touched),
        "moved_tokens": moved_tokens,
        "share": share,
        "target": pricing.substitution_target,
        "current_cost_of_moved_tokens": current,
        "replacement_cost": replacement,
    }


def cache_lever(
    actor: Actor, pricing: Pricing, benchmark: Optional[float]
) -> Tuple[Optional[float], Dict[str, Any]]:
    """Value of bringing a low cache-read share up to the team benchmark.

    Mechanism: tokens re-sent as fresh input instead of served from cache are
    billed at full input rate rather than the cache-read multiplier. The figure
    is an upper bound on what better session hygiene could recover, and part of
    the gap is not under the user's control.
    """
    share = actor.cache_read_share
    if benchmark is None or share is None or share >= benchmark:
        return None, {"share": share, "benchmark": benchmark}
    context_total = actor.tokens.input + actor.tokens.cache_read
    if context_total <= 0:
        return None, {"share": share, "benchmark": benchmark}
    movable = context_total * (benchmark - share)

    weighted_input_rate = weighted_rate(actor, pricing, "input")
    if weighted_input_rate is None:
        return None, {"share": share, "benchmark": benchmark, "error": "no rate card match"}
    read_multiplier = float(pricing.cache_multipliers.get("read", 0.1))
    saving = movable * weighted_input_rate * (1.0 - read_multiplier) / 1e6
    return saving, {
        "share": share,
        "benchmark": benchmark,
        "movable_tokens": movable,
        "weighted_input_rate": weighted_input_rate,
    }


def weighted_rate(actor: Actor, pricing: Pricing, kind: str) -> Optional[float]:
    """Token-weighted rate across the models this actor used."""
    numerator = 0.0
    denominator = 0.0
    for usage in actor.models.values():
        resolved = pricing.resolve(usage.model)
        if not resolved:
            continue
        weight = usage.tokens.input if kind == "input" else usage.tokens.output
        numerator += weight * float(resolved[1][kind])
        denominator += weight
    if denominator == 0:
        return None
    return numerator / denominator


def rework_lever(actor: Actor, pricing: Pricing) -> Tuple[Optional[float], Dict[str, Any]]:
    """Upper bound on output spend that produced rejected edits.

    Assumes rejected tool actions consumed output tokens in the same proportion
    as their share of all tool actions. That over-attributes, because rejected
    edits are usually smaller than accepted ones, so treat it as a ceiling.
    """
    rate = actor.reject_rate
    if not rate:
        return None, {"reject_rate": rate}
    output_rate = weighted_rate(actor, pricing, "output")
    if output_rate is None:
        return None, {"reject_rate": rate, "error": "no rate card match"}
    output_cost = actor.tokens.output * output_rate / 1e6
    return output_cost * rate, {
        "reject_rate": rate,
        "output_cost": output_cost,
        "rejected": actor.rejected,
        "accepted": actor.accepted,
    }


# ---------------------------------------------------------------------------
# per-person analysis
# ---------------------------------------------------------------------------


@dataclass
class PersonAnalysis:
    email: str
    actor: Actor
    seat: Optional[str]
    billed: Optional[float]
    weeks: List[WeekBucket]
    value: float
    # False for pay-as-you-go API actors, who have no seat and no included
    # allowance. Their usage bills at API rates from the first token, so every
    # seat figure is meaningless for them and their calibration would corrupt
    # the tier median for people who do hold seats.
    seat_applicable: bool = True
    seat_price: Optional[float] = None
    calibrated_allowance: Optional[float] = None
    calibration_reliable: bool = True
    allowance_source: str = "none"
    allowance_used: Optional[float] = None
    counterfactual_seat: Optional[str] = None
    counterfactual_extra: Optional[float] = None
    counterfactual_total: Optional[float] = None
    current_total: Optional[float] = None
    delta: Optional[float] = None
    hard_bound_saving: Optional[float] = None
    verdict: str = ""
    verdict_basis: str = ""
    levers: List[Lever] = field(default_factory=list)
    lever_detail: Dict[str, Any] = field(default_factory=dict)
    structural_floor: Optional[float] = None
    modelled_floor: Optional[float] = None
    flags: List[str] = field(default_factory=list)


def analyse(
    actors: Dict[str, Actor],
    seats: Dict[str, SeatRecord],
    pricing: Pricing,
    start: date,
    end: date,
    billing: str,
    premium_ratio: float,
    substitution_share: float,
    default_seat: Optional[str],
) -> Tuple[List[PersonAnalysis], List[Actor], Dict[str, Any]]:
    people: List[PersonAnalysis] = []
    other: List[Actor] = []

    for key, actor in sorted(actors.items(), key=lambda kv: -kv[1].cost):
        if actor.kind != "user_actor":
            other.append(actor)
            continue
        record = seats.get(key)
        seat = record.seat if record else default_seat
        billed = record.billed_extra_usage if record else None
        weeks = weekly_values(actor, start, end)
        person = PersonAnalysis(
            email=key,
            actor=actor,
            seat=seat,
            billed=billed,
            weeks=weeks,
            value=actor.cost,
        )
        if actor.customer_type == "api":
            person.seat_applicable = False
            person.flags.append(
                "customer_type is api, so this usage bills at API rates from the first "
                "token with no seat allowance. Excluded from the seat comparison and "
                "from the tier calibration; the usage pattern below still applies."
            )
        if person.seat_applicable and seat is None:
            person.flags.append("no seat tier supplied, seat comparison skipped")
        if person.seat_applicable and billed is None:
            person.flags.append("no billed extra usage supplied, comparison is bounded only")
        person.calibrated_allowance = (
            calibrate_weekly_allowance(weeks, billed)
            if billed is not None and person.seat_applicable
            else None
        )
        if person.seat_applicable and billed is not None and billed == 0:
            person.flags.append(
                f"nothing billed, so the weekly allowance is only bounded below at "
                f"{money(peak_weekly_rate(weeks))} per week"
            )
        if billed and person.seat_applicable:
            if actor.cost <= 0:
                person.calibration_reliable = False
                person.flags.append(
                    "billed for extra usage with no measured Claude Code usage, so the "
                    "whole bill comes from activity this report cannot see"
                )
            elif billed / actor.cost >= DEGENERATE_BILL_RATIO:
                person.calibration_reliable = False
                person.flags.append(
                    f"the bill of {money(billed)} is {pct(billed / actor.cost)} of the "
                    f"{money(actor.cost)} of measured usage, which drives the implied "
                    f"allowance towards zero. Usually this means Claude on web or desktop "
                    f"produced most of the bill. Excluded from the tier calibration."
                )
        people.append(person)

    # Tier-level allowance, taken as the median of the people the data can pin down.
    tier_samples: Dict[str, List[float]] = defaultdict(list)
    excluded_samples = 0
    for person in people:
        if not person.seat_applicable:
            continue
        if not (person.seat and person.calibrated_allowance is not None and person.billed):
            continue
        if not person.calibration_reliable:
            excluded_samples += 1
            continue
        tier_samples[person.seat].append(person.calibrated_allowance)

    tier_allowance: Dict[str, Optional[float]] = {}
    allowance_basis: Dict[str, str] = {}
    for tier in ("standard", "premium"):
        samples = tier_samples.get(tier) or []
        if samples:
            tier_allowance[tier] = statistics.median(samples)
            allowance_basis[tier] = f"median of {len(samples)} calibrated user(s) on this tier"
        else:
            tier_allowance[tier] = None
            allowance_basis[tier] = "no calibration sample on this tier"

    # Both tiers must be present, and the denominator non-zero. A calibrated
    # allowance of exactly zero is a real result, not a missing tier, so it is
    # tested separately rather than folded into a truthiness check.
    empirical_ratio: Optional[float] = None
    standard_allowance = tier_allowance["standard"]
    premium_allowance = tier_allowance["premium"]
    both_calibrated = standard_allowance is not None and premium_allowance is not None
    if both_calibrated and standard_allowance:
        empirical_ratio = premium_allowance / standard_allowance

    # Fill the missing tier from the other one using the ratio assumption.
    if tier_allowance["premium"] is None and tier_allowance["standard"] is not None:
        tier_allowance["premium"] = tier_allowance["standard"] * premium_ratio
        allowance_basis["premium"] = (
            f"standard allowance scaled by the assumed premium ratio of {premium_ratio:g}"
        )
    if tier_allowance["standard"] is None and tier_allowance["premium"] is not None:
        tier_allowance["standard"] = tier_allowance["premium"] / premium_ratio
        allowance_basis["standard"] = (
            f"premium allowance divided by the assumed premium ratio of {premium_ratio:g}"
        )

    # Team benchmark for the cache lever: median cache-read share across people
    # with meaningful volume.
    shares = [
        p.actor.cache_read_share
        for p in people
        if p.actor.cache_read_share is not None and p.actor.tokens.total > 1_000_000
    ]
    cache_benchmark = statistics.median(shares) if len(shares) >= 3 else None

    # Seat fees are per calendar month; the window may be shorter or longer.
    factor = seat_period_factor(start, end)

    def seat_cost(tier: Optional[str]) -> Optional[float]:
        if not tier:
            return None
        base = pricing.seat_price(tier, billing)
        return None if base is None else base * factor

    price_standard = seat_cost("standard")
    price_premium = seat_cost("premium")
    seat_delta = None
    if price_standard is not None and price_premium is not None:
        seat_delta = price_premium - price_standard

    for person in people:
        if not person.seat_applicable:
            person.verdict, person.verdict_basis = decide(person, seat_delta)
            attach_levers(person, pricing, substitution_share, cache_benchmark)
            continue

        person.seat_price = seat_cost(person.seat)
        if person.seat_price is not None and person.billed is not None:
            person.current_total = person.seat_price + person.billed

        if person.seat == "standard":
            person.counterfactual_seat = "premium"
        elif person.seat == "premium":
            person.counterfactual_seat = "standard"

        # Assumption-free bound. Moving up can never cost less than the seat
        # price delta, so the whole saving is capped by what was actually billed.
        if person.seat == "standard" and person.billed is not None and seat_delta is not None:
            person.hard_bound_saving = person.billed - seat_delta

        target_allowance = (
            tier_allowance.get(person.counterfactual_seat)
            if person.counterfactual_seat
            else None
        )
        person.allowance_used = target_allowance
        person.allowance_source = (
            allowance_basis.get(person.counterfactual_seat, "none")
            if person.counterfactual_seat
            else "none"
        )
        if target_allowance is not None:
            person.counterfactual_extra = overage(person.weeks, target_allowance)
            target_price = seat_cost(person.counterfactual_seat)
            if target_price is not None:
                person.counterfactual_total = target_price + person.counterfactual_extra
                if person.current_total is not None:
                    person.delta = person.current_total - person.counterfactual_total

        person.verdict, person.verdict_basis = decide(person, seat_delta)

        attach_levers(person, pricing, substitution_share, cache_benchmark)

    context = {
        "tier_allowance": tier_allowance,
        "allowance_basis": allowance_basis,
        "empirical_ratio": empirical_ratio,
        "premium_ratio": premium_ratio,
        "cache_benchmark": cache_benchmark,
        "excluded_calibration_samples": excluded_samples,
        "seat_delta": seat_delta,
        "price_standard": price_standard,
        "price_premium": price_premium,
        "seat_period_factor": factor,
        "both_tiers_calibrated": both_calibrated,
        "substitution_share": substitution_share,
    }
    return people, other, context


def attach_levers(
    person: PersonAnalysis,
    pricing: Pricing,
    substitution_share: float,
    cache_benchmark: Optional[float],
) -> None:
    """Compute optimisation levers and the two usage floors.

    Runs for everyone, including actors outside the seat model. An API customer
    has no seat decision to make but the same cache, model-routing, and rework
    levers still apply to their spend.
    """
    routing, routing_detail = model_routing_lever(person.actor, pricing, substitution_share)
    cache_saving, cache_detail = cache_lever(person.actor, pricing, cache_benchmark)
    rework, rework_detail = rework_lever(person.actor, pricing)
    person.levers = [
        Lever(
            f"Route {pct(substitution_share)} of Opus-tier work to "
            f"{pricing.substitution_target}",
            routing,
            "rate card applied to measured tokens",
            "assumed counterfactual, trades capability for cost",
        ),
        Lever(
            "Raise cache-read share to the team median",
            cache_saving,
            "measured token mix, cache-read multiplier from the rate card",
            "upper bound, part of the gap is not user-controllable",
        ),
        Lever(
            "Remove output spend behind rejected edits",
            rework,
            "measured reject rate applied to output cost",
            "ceiling, rejected edits are usually smaller than accepted ones",
        ),
    ]
    person.lever_detail = {
        "model_routing": routing_detail,
        "cache": cache_detail,
        "rework": rework_detail,
    }

    # Habitual baseline: the median weekly run rate carried across the period.
    # Rates are normalised to a full week so a part week at the period edge does
    # not distort the median, then scaled back by the period length.
    rates = [w.value / w.fraction for w in person.weeks if w.value > 0 and w.fraction > 0]
    if rates:
        weeks_in_period = sum(w.fraction for w in person.weeks)
        person.structural_floor = statistics.median(rates) * weeks_in_period
    lever_total = sum(l.amount for l in person.levers if l.amount)
    person.modelled_floor = max(0.0, person.value - lever_total)


def unavoidable_range(
    person: PersonAnalysis,
) -> Tuple[Optional[float], Optional[float]]:
    """Bracket the usage that is not going to respond to a lever.

    Two independent estimates, deliberately not reconciled. The habitual baseline
    is what the person consumes in an ordinary week, with the spikes taken out.
    The lever floor is what is left if every optimisation lands in full. They
    approach the same quantity from opposite directions, so the pair is reported
    as a range rather than averaged into one false point estimate.
    """
    candidates = [
        value
        for value in (person.structural_floor, person.modelled_floor)
        if value is not None
    ]
    if not candidates:
        return None, None
    ceiling = person.value
    return min(min(candidates), ceiling), min(max(candidates), ceiling)


def decide(person: PersonAnalysis, seat_delta: Optional[float]) -> Tuple[str, str]:
    """Verdict plus the strongest evidence class behind it."""
    if not person.seat_applicable:
        return (
            "outside the seat model",
            "pay-as-you-go API usage, billed at API rates from the first token with no "
            "seat allowance to compare against",
        )

    if person.seat is None:
        return "no seat supplied", "seat tier missing from the roster"

    if person.seat == "standard":
        if person.billed is None:
            return (
                "undecidable",
                "billed extra usage not supplied, so the comparison has no anchor",
            )
        if seat_delta is not None and person.billed <= seat_delta:
            return (
                "stay on standard",
                f"billed extra usage of {money(person.billed)} is at or below the "
                f"{money(seat_delta)} seat price gap, so a premium seat costs more "
                f"whatever its allowance turns out to be",
            )
        if person.delta is None:
            return (
                "premium may pay off",
                f"billed extra usage of {money(person.billed)} exceeds the "
                f"{money(seat_delta)} seat price gap, upper bound on the saving is "
                f"{money(person.hard_bound_saving)}, but no allowance calibration is "
                f"available to estimate the residual extra usage",
            )
        if person.delta > 0:
            return "move to premium", f"modelled saving of {money(person.delta)} for the period"
        return "stay on standard", f"modelled premium cost is {money(-person.delta)} higher"

    # Premium seat, checked in the other direction. delta is current minus
    # counterfactual, so a positive delta means the standard seat would be cheaper.
    #
    # delta goes unset for two unrelated reasons, and they need different
    # answers: no billed figure to anchor the current cost, or no calibrated
    # standard allowance to model the counterfactual. Test the anchor first, the
    # same order the standard branch uses, so the report names the input the
    # operator actually has to supply.
    if person.billed is None:
        return (
            "undecidable",
            "billed extra usage not supplied, so the comparison has no anchor",
        )
    if person.delta is None:
        return "no comparison", "no allowance calibration available for the standard tier"
    if person.delta > 0:
        return "consider standard", f"modelled saving of {money(person.delta)} for the period"
    return "stay on premium", f"standard would cost {money(-person.delta)} more"


# ---------------------------------------------------------------------------
# rendering
# ---------------------------------------------------------------------------


def render_markdown(
    people: List[PersonAnalysis],
    other: List[Actor],
    context: Dict[str, Any],
    pricing: Pricing,
    start: date,
    end: date,
    billing: str,
    seats_path: Optional[str],
) -> str:
    out: List[str] = []
    add = out.append
    period = f"{start.isoformat()} to {end.isoformat()}"
    generated = datetime.now(timezone.utc).strftime("%Y-%m-%d %H:%M UTC")

    add("# Claude Code seat and usage report")
    add("")
    add(f"Period: {period} ({(end - start).days + 1} days, {len(build_weeks(start, end))} weekly windows)")
    add(f"Generated: {generated}")
    add(f"Seat billing basis: {billing}")
    add(f"Rate card and seat prices as of: {pricing.as_of}")
    add("")

    missing_days = context.get("missing_days") or []
    if missing_days:
        total_days = context.get("days_in_period") or (end - start).days + 1
        shown = ", ".join(missing_days[:8])
        if len(missing_days) > 8:
            shown += f", and {len(missing_days) - 8} more"
        add(
            f"> **Incomplete data.** {len(missing_days)} of {total_days} days are absent "
            f"from the cache and contributed nothing: {shown}. Every usage total below "
            f"is understated, and the allowance calibration is fitted against a bill that "
            f"covers days the usage figures do not. Re-run without `--offline` before "
            f"using any of these numbers."
        )
        add("")

    factor = context.get("seat_period_factor")
    if factor is not None and abs(factor - 1.0) > 0.001:
        add(
            f"> **Part-period seat pricing.** This window covers {factor:.2f} of a "
            f"calendar month, so seat fees are prorated by that factor. Billed extra "
            f"usage supplied in the roster has to cover the same window, otherwise the "
            f"two sides of the comparison are measuring different spans."
        )
        add("")

    # --- scope -------------------------------------------------------------
    add("## Scope and provenance")
    add("")
    add("Every figure below belongs to one of four classes. Read the class before")
    add("acting on the number.")
    add("")
    add("| Class | What it is | Source |")
    add("| --- | --- | --- |")
    add(
        "| measured | Tokens, sessions, code metrics, and the API-rate value of the "
        "tokens consumed | Claude Code Analytics Admin API |"
    )
    add(
        f"| operator-supplied | Seat tier and the extra usage actually billed | "
        f"{seats_path or 'not supplied'}, read out of claude.ai billing |"
    )
    add(
        "| assumed | Seat prices, API rate card, premium to standard allowance ratio | "
        "pricing.json |"
    )
    add("| derived | Allowance calibration, premium counterfactual, optimisation levers | this script |")
    add("")
    add("What the measured data does not cover:")
    add("")
    add("- Claude usage on web, desktop, mobile, and Cowork. That usage draws on the")
    add("  same per-person limit as Claude Code, so it contributes to a bill this")
    add("  report cannot see. Any person whose bill is driven mostly by non-Claude-Code")
    add("  usage will calibrate to an allowance that is too low.")
    add("- Claude Code on Bedrock, Vertex, Foundry, and Claude Platform on AWS.")
    add("- The last hour of activity, which the API withholds for consistency.")
    add("")

    # --- summary -----------------------------------------------------------
    total_value = sum(p.value for p in people)
    billed_known = [p for p in people if p.billed is not None]
    total_billed = sum(p.billed or 0.0 for p in billed_known)
    total_seats = sum(p.seat_price or 0.0 for p in people if p.seat_price is not None)
    movers = [p for p in people if p.verdict == "move to premium"]
    downgrades = [p for p in people if p.verdict == "consider standard"]

    add("## Organisation summary")
    add("")
    add("| Figure | Value | Class |")
    add("| --- | --- | --- |")
    add(f"| People with Claude Code activity | {len(people)} | {MEASURED} |")
    add(
        f"| Standard seats / premium seats | "
        f"{sum(1 for p in people if p.seat == 'standard' and p.seat_applicable)} / "
        f"{sum(1 for p in people if p.seat == 'premium' and p.seat_applicable)} | "
        f"{SUPPLIED} |"
    )
    add(f"| Seat cost for the period | {money(total_seats)} | {ASSUMED} |")
    add(f"| Extra usage actually billed | {money(total_billed)} | {SUPPLIED} |")
    add(f"| API-rate value of measured usage | {money(total_value)} | {MEASURED} |")
    if context["seat_delta"] is not None:
        add(
            f"| Premium minus standard seat price | {money(context['seat_delta'])} "
            f"per person for this period | {ASSUMED} |"
        )
    ranges = [unavoidable_range(p) for p in people]
    floor_low = sum(low for low, _ in ranges if low is not None)
    floor_high = sum(high for _, high in ranges if high is not None)
    add(
        f"| Unavoidable share of that usage | {money(floor_low)} to {money(floor_high)} | "
        f"{DERIVED} |"
    )
    add(f"| Recommended standard to premium moves | {len(movers)} | {DERIVED} |")
    add(f"| Premium seats worth reviewing | {len(downgrades)} | {DERIVED} |")
    add("")
    add(
        "Unavoidable usage is bracketed by two estimates that approach it from "
        "opposite directions: the habitual weekly run rate with spikes removed, and "
        "what remains once every lever in this report lands in full. The gap between "
        f"{money(floor_high)} and the {money(total_value)} total is the part worth "
        "working on."
    )
    add("")
    if len(billed_known) < len(people):
        add(
            f"> {len(people) - len(billed_known)} of {len(people)} people have no billed "
            f"extra usage supplied. For those, only the assumption-free bound is available."
        )
        add("")

    # --- seat decision -----------------------------------------------------
    add("## Seat decision")
    add("")
    add("The columns split into what is known and what is modelled.")
    add("")
    add("- Usage value: API-rate value of the tokens the person consumed. Measured.")
    add("- Billed extra: what the company was actually charged beyond the seat. Supplied.")
    add("- Max saving: billed extra minus the seat price gap. This is the ceiling on")
    add("  any saving from moving to premium, and it holds without any assumption")
    add("  about allowances, because a premium seat costs the gap whether or not the")
    add("  person ever exceeds its allowance.")
    add("- Modelled extra: extra usage the same weekly pattern would have produced on")
    add("  the other seat, using the calibrated allowance. Derived.")
    add("")

    standard_people = [p for p in people if p.seat == "standard" and p.seat_applicable]
    if standard_people:
        add("### Standard seats")
        add("")
        add(
            "| Person | Usage value | Billed extra | Current total | Max saving | "
            "Modelled premium extra | Premium total | Delta | Verdict |"
        )
        add("| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | --- |")
        for person in sorted(standard_people, key=lambda p: -(p.billed or 0)):
            add(
                f"| {person.email} | {money(person.value)} | {money(person.billed)} | "
                f"{money(person.current_total)} | {money(person.hard_bound_saving)} | "
                f"{money(person.counterfactual_extra)} | {money(person.counterfactual_total)} | "
                f"{money(person.delta)} | {person.verdict} |"
            )
        add("")
        add("Delta is positive when the premium seat is cheaper for the period.")
        add("")

    premium_people = [p for p in people if p.seat == "premium" and p.seat_applicable]
    if premium_people:
        add("### Premium seats, checked in the other direction")
        add("")
        add(
            "| Person | Usage value | Billed extra | Current total | "
            "Modelled standard extra | Standard total | Delta | Verdict |"
        )
        add("| --- | ---: | ---: | ---: | ---: | ---: | ---: | --- |")
        for person in sorted(premium_people, key=lambda p: -p.value):
            add(
                f"| {person.email} | {money(person.value)} | {money(person.billed)} | "
                f"{money(person.current_total)} | {money(person.counterfactual_extra)} | "
                f"{money(person.counterfactual_total)} | {money(person.delta)} | "
                f"{person.verdict} |"
            )
        add("")
        add("Delta is positive when the standard seat would be cheaper for the period.")
        add("")

    unassigned = [p for p in people if p.seat is None and p.seat_applicable]
    if unassigned:
        add("### No seat tier supplied")
        add("")
        add("| Person | Usage value | Sessions |")
        add("| --- | ---: | ---: |")
        for person in sorted(unassigned, key=lambda p: -p.value):
            add(f"| {person.email} | {money(person.value)} | {thousands(person.actor.sessions)} |")
        add("")
        add("Add these to the roster CSV to bring them into the comparison.")
        add("")

    # --- allowance model ---------------------------------------------------
    add("## How the allowance was calibrated")
    add("")
    add("Anthropic publishes seat limits as session and weekly caps, not as a token")
    add("or currency allowance, so the allowance has to be recovered from behaviour.")
    add("For each person with a non-zero bill, this script solves for the weekly")
    add("allowance A that makes the modelled overage equal the bill:")
    add("")
    add("```")
    add("sum over weeks of max(0, weekly_usage_value - A * days_in_week / 7) = billed_extra")
    add("```")
    add("")
    add("The function is non-increasing in A, so a bisection finds the unique solution.")
    add("Weekly rather than monthly windows matter here: limits reset weekly, so a")
    add("person can be billed for a heavy week while their monthly total looks modest.")
    add("")
    add("| Tier | Calibrated weekly allowance | Basis |")
    add("| --- | ---: | --- |")
    for tier in ("standard", "premium"):
        value = context["tier_allowance"].get(tier)
        add(f"| {tier} | {money(value)} | {context['allowance_basis'].get(tier, 'n/a')} |")
    add("")
    if context["excluded_calibration_samples"]:
        add(
            f"> {context['excluded_calibration_samples']} person(s) were excluded from the "
            f"calibration because their bill accounted for "
            f"{pct(DEGENERATE_BILL_RATIO)} or more of their measured Claude Code usage. "
            f"A bill that large relative to what this report can see is normally driven by "
            f"Claude on web or desktop, and fitting an allowance to it would understate the "
            f"allowance for everyone else. Their own rows still show the fitted number, "
            f"marked unreliable."
        )
        add("")
    if context["empirical_ratio"] is not None:
        add(
            f"Observed premium to standard ratio: {context['empirical_ratio']:.2f}. "
            f"Assumed ratio used where a tier had no sample: {context['premium_ratio']:g}."
        )
        add("")
        if abs(context["empirical_ratio"] - context["premium_ratio"]) > 1.0:
            add(
                "> The observed and assumed ratios disagree by more than 1.0. The assumed "
                "ratio comes from the published per-session multipliers (6.25 against 1.25), "
                "which may not carry over to weekly allowances. Prefer the observed ratio "
                "once the sample covers more than a few people."
            )
            add("")
    elif context.get("both_tiers_calibrated"):
        add(
            f"Both tiers calibrated, but the standard allowance came out at zero, so no "
            f"ratio can be formed from it. The assumed ratio of "
            f"{context['premium_ratio']:g} is used instead."
        )
        add("")
    else:
        add(
            f"No tier had a calibration sample on both sides, so the premium to standard "
            f"ratio of {context['premium_ratio']:g} is carried straight from the published "
            f"per-session multipliers "
            f"({pricing.premium_multiplier:g} against {pricing.standard_multiplier:g} "
            f"relative to Pro). That is the weakest assumption in this report."
        )
        add("")

    # --- usage patterns ----------------------------------------------------
    add("## Usage patterns and where the levers are")
    add("")
    if context["cache_benchmark"] is not None:
        add(f"Team median cache-read share: {pct(context['cache_benchmark'], 1)}.")
    else:
        add(
            "Team median cache-read share not computed: fewer than three people have "
            "enough volume to form a benchmark."
        )
    add("")
    add(
        "| Person | Value | Sessions | Value / session | Active days | Peak week share | "
        "Cache-read share | Reject rate | Opus-tier cost share |"
    )
    add("| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |")
    for person in sorted(people, key=lambda p: -p.value):
        actor = person.actor
        tiers = actor.tier_costs(pricing)
        top_tier_cost = tiers.get("opus", 0.0) + tiers.get("fable", 0.0)
        peak = max((w.value for w in person.weeks), default=0.0)
        add(
            f"| {person.email} | {money(person.value)} | {thousands(actor.sessions)} | "
            f"{money(safe_div(person.value, actor.sessions))} | {len(actor.active_days)} | "
            f"{pct(safe_div(peak, person.value))} | {pct(actor.cache_read_share, 1)} | "
            f"{pct(actor.reject_rate, 1)} | {pct(safe_div(top_tier_cost, person.value))} |"
        )
    add("")
    add("Reading the columns:")
    add("")
    add("- Peak week share: how concentrated the month was. A high share with a modest")
    add("  total is the signature of a bill driven by one heavy week rather than by")
    add("  sustained volume. Spreading that work changes the bill without changing the")
    add("  amount of work done.")
    add("- Cache-read share: cache reads as a fraction of all context tokens. A low")
    add("  share means context is being re-sent at full input price. Frequent restarts,")
    add("  a churning CLAUDE.md, and switching models mid-session all push it down.")
    add("- Reject rate: rejected tool actions as a fraction of all tool actions. Output")
    add("  tokens behind a rejected edit were paid for and then discarded.")
    add("- Opus-tier cost share: how much of the spend sits on the most expensive models.")
    add("")

    # --- per person --------------------------------------------------------
    add("## Per person detail")
    add("")
    for person in sorted(people, key=lambda p: -p.value):
        actor = person.actor
        add(f"### {person.email}")
        add("")
        add(f"Seat: {person.seat or 'not supplied'}. Verdict: {person.verdict}.")
        add("")
        add(f"Basis: {person.verdict_basis}.")
        add("")
        add("| Measure | Value |")
        add("| --- | ---: |")
        add(f"| Usage value at API rates [{MEASURED}] | {money(person.value)} |")
        add(f"| Extra usage billed [{SUPPLIED}] | {money(person.billed)} |")
        add(f"| Sessions [{MEASURED}] | {thousands(actor.sessions)} |")
        add(f"| Active days [{MEASURED}] | {len(actor.active_days)} |")
        add(f"| Lines added / removed [{MEASURED}] | {thousands(actor.lines_added)} / {thousands(actor.lines_removed)} |")
        add(f"| Commits / pull requests [{MEASURED}] | {thousands(actor.commits)} / {thousands(actor.pull_requests)} |")
        add(f"| Tool actions accepted / rejected [{MEASURED}] | {thousands(actor.accepted)} / {thousands(actor.rejected)} |")
        add(f"| Total tokens [{MEASURED}] | {thousands(actor.tokens.total)} |")
        if person.calibrated_allowance is not None:
            suffix = "" if person.calibration_reliable else ", unreliable"
            add(
                f"| Calibrated weekly allowance [{DERIVED}{suffix}] | "
                f"{money(person.calibrated_allowance)} |"
            )
        low, high = unavoidable_range(person)
        if low is not None:
            add(
                f"| Unavoidable usage, indicative range [{DERIVED}] | "
                f"{money(low)} to {money(high)} |"
            )
        if person.structural_floor is not None:
            add(
                f"| ... habitual baseline, median weekly run rate [{DERIVED}] | "
                f"{money(person.structural_floor)} |"
            )
        if person.modelled_floor is not None:
            add(
                f"| ... value left after every lever lands [{DERIVED}] | "
                f"{money(person.modelled_floor)} |"
            )
        add("")

        add("Weekly usage value:")
        add("")
        add("| Week starting | Days in period | Usage value |")
        add("| --- | ---: | ---: |")
        for week in person.weeks:
            add(f"| {week.start.isoformat()} | {week.days_in_period} | {money(week.value)} |")
        add("")

        models = sorted(actor.models.values(), key=lambda m: -m.cost)
        if models:
            add("Model mix:")
            add("")
            add("| Model | Cost | Share | Input | Output | Cache read | Cache write |")
            add("| --- | ---: | ---: | ---: | ---: | ---: | ---: |")
            for usage in models:
                add(
                    f"| {usage.model} | {money(usage.cost)} | "
                    f"{pct(safe_div(usage.cost, person.value))} | "
                    f"{thousands(usage.tokens.input)} | {thousands(usage.tokens.output)} | "
                    f"{thousands(usage.tokens.cache_read)} | "
                    f"{thousands(usage.tokens.cache_creation)} |"
                )
            add("")

        levers = [l for l in person.levers if l.amount and l.amount > 0.005]
        if levers:
            add("Levers, largest first. These are indicative, not committed savings:")
            add("")
            add("| Lever | Indicative value | Basis | Confidence |")
            add("| --- | ---: | --- | --- |")
            for lever in sorted(levers, key=lambda l: -(l.amount or 0)):
                add(f"| {lever.name} | {money(lever.amount)} | {lever.basis} | {lever.confidence} |")
            add("")
        else:
            add("No lever clears the reporting threshold for this person.")
            add("")

        if actor.terminals:
            top = sorted(actor.terminals.items(), key=lambda kv: -kv[1])[:3]
            add("Environments: " + ", ".join(f"{name} ({count} days)" for name, count in top) + ".")
            add("")

        if person.flags:
            add("Caveats for this person:")
            add("")
            for flag in person.flags:
                add(f"- {flag}")
            add("")

    # --- api key usage -----------------------------------------------------
    non_seat_people = [p for p in people if not p.seat_applicable]
    if other or non_seat_people:
        add("## Usage outside the seat model")
        add("")
        add("API keys, and named users whose account is pay-as-you-go rather than a")
        add("subscription seat. This usage bills at API rates from the first token, so")
        add("there is no allowance to exceed and no seat decision to make. These rows are")
        add("excluded from the seat tables, from the seat counts, and from the tier")
        add("allowance calibration. Their usage patterns and levers still appear below,")
        add("because those apply to any spend.")
        add("")
        add("| Actor | Type | Usage value | Sessions |")
        add("| --- | --- | ---: | ---: |")
        for person in sorted(non_seat_people, key=lambda p: -p.value):
            add(
                f"| {person.email} | user, customer_type api | {money(person.value)} | "
                f"{thousands(person.actor.sessions)} |"
            )
        for actor in sorted(other, key=lambda a: -a.cost):
            add(
                f"| {actor.key} | {actor.kind} | {money(actor.cost)} | "
                f"{thousands(actor.sessions)} |"
            )
        add("")

    # --- assumptions -------------------------------------------------------
    add("## Assumptions and open points")
    add("")
    add("Assumptions that change the numbers if wrong:")
    add("")
    add(
        f"1. Seat prices of {money(context['price_standard'])} standard and "
        f"{money(context['price_premium'])} premium per person for this period on "
        f"{billing} billing, prorated by {context.get('seat_period_factor', 1.0):.2f} of "
        f"a calendar month, as of {pricing.as_of}."
    )
    add(
        "2. Extra usage is billed at standard API rates, so the API-rate value the "
        "analytics endpoint reports is the right basis for modelling a bill."
    )
    add(
        f"3. The premium allowance is {context['premium_ratio']:g} times the standard "
        f"allowance. Taken from the published per-session multipliers, which are a "
        f"proxy for the weekly caps that actually drive billing."
    )
    add(
        "4. Weekly windows are fixed Monday to Sunday. The real reset is rolling from "
        "the start of a session, so weeks near a period boundary are approximate."
    )
    add(
        "5. A person's whole bill comes from Claude Code. Where someone also uses "
        "Claude on web or desktop heavily, their calibrated allowance is understated "
        "and their modelled premium extra is overstated."
    )
    add("")
    add("Open points to resolve before this report drives a billing change:")
    add("")
    add(
        "- Billed extra usage is entered by hand. There is no Team-plan API for it, "
        "so the figures are only as good as the read-out from claude.ai billing."
    )
    add(
        "- One month is a short sample for a per-person allowance. Run the same report "
        "over two or three periods before moving anyone between seats."
    )
    add(
        "- A seat change alters behaviour. Someone who currently self-limits to avoid "
        "extra usage will use more on a premium seat, which the counterfactual does "
        "not model."
    )
    add("")

    return "\n".join(out) + "\n"


def render_json(
    people: List[PersonAnalysis],
    other: List[Actor],
    context: Dict[str, Any],
    pricing: Pricing,
    start: date,
    end: date,
    billing: str,
) -> Dict[str, Any]:
    def person_dict(person: PersonAnalysis) -> Dict[str, Any]:
        actor = person.actor
        return {
            "email": person.email,
            "seat": person.seat,
            "measured": {
                "usage_value_usd": person.value,
                "tokens": actor.tokens.as_dict(),
                "sessions": actor.sessions,
                "active_days": len(actor.active_days),
                "lines_added": actor.lines_added,
                "lines_removed": actor.lines_removed,
                "commits": actor.commits,
                "pull_requests": actor.pull_requests,
                "tool_actions": {"accepted": actor.accepted, "rejected": actor.rejected},
                "cache_read_share": actor.cache_read_share,
                "reject_rate": actor.reject_rate,
                "model_breakdown": [
                    {"model": m.model, "cost_usd": m.cost, "tokens": m.tokens.as_dict()}
                    for m in sorted(actor.models.values(), key=lambda m: -m.cost)
                ],
                "weekly": [
                    {
                        "week_start": w.start.isoformat(),
                        "days_in_period": w.days_in_period,
                        "value_usd": w.value,
                    }
                    for w in person.weeks
                ],
                "terminals": dict(actor.terminals),
                "customer_type": actor.customer_type,
                "subscription_type": actor.subscription_type,
            },
            "operator_supplied": {"billed_extra_usage_usd": person.billed},
            "seat_applicable": person.seat_applicable,
            "derived": {
                "calibrated_weekly_allowance_usd": person.calibrated_allowance,
                "calibration_reliable": person.calibration_reliable,
                "allowance_used_usd": person.allowance_used,
                "allowance_source": person.allowance_source,
                "counterfactual_seat": person.counterfactual_seat,
                "counterfactual_extra_usd": person.counterfactual_extra,
                "counterfactual_total_usd": person.counterfactual_total,
                "current_total_usd": person.current_total,
                "delta_usd": person.delta,
                "hard_bound_max_saving_usd": person.hard_bound_saving,
                "structural_floor_usd": person.structural_floor,
                "modelled_floor_usd": person.modelled_floor,
                "unavoidable_range_usd": list(unavoidable_range(person)),
                "verdict": person.verdict,
                "verdict_basis": person.verdict_basis,
                "levers": [
                    {
                        "name": l.name,
                        "value_usd": l.amount,
                        "basis": l.basis,
                        "confidence": l.confidence,
                    }
                    for l in person.levers
                ],
                "lever_detail": person.lever_detail,
            },
            "flags": person.flags,
        }

    return {
        "schema": "soilytix.claude-usage-report/1",
        "generated_at": datetime.now(timezone.utc).isoformat(),
        "period": {"start": start.isoformat(), "end": end.isoformat()},
        "billing_basis": billing,
        "pricing_as_of": pricing.as_of,
        "context": {
            key: value for key, value in context.items() if key != "allowance_basis"
        },
        "allowance_basis": context["allowance_basis"],
        "people": [person_dict(p) for p in sorted(people, key=lambda p: -p.value)],
        "non_seat_actors": [
            {
                "actor": a.key,
                "type": a.kind,
                "usage_value_usd": a.cost,
                "sessions": a.sessions,
            }
            for a in sorted(other, key=lambda a: -a.cost)
        ],
    }


HTML_TEMPLATE = """<!doctype html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>Claude Code seat and usage report</title>
<style>
  :root {{
    --bone: #F5F3EF;
    --obsidian: #29332E;
    --lime: #8EDE3D;
    --mint: #1AB172;
    --lime-ink: #4A7A0F;
    --mint-deep: #118B61;
    --accent-soft: #E3EFE0;
    --warn: #EE7931;
    --rule: color-mix(in srgb, var(--obsidian) 14%, transparent);
    --muted: color-mix(in srgb, var(--obsidian) 62%, transparent);
    --surface: color-mix(in srgb, var(--bone) 60%, white);
  }}
  * {{ box-sizing: border-box; }}
  body {{
    margin: 0;
    padding: 3rem 1.5rem 6rem;
    background: var(--bone);
    color: var(--obsidian);
    font-family: Inter, Aptos, -apple-system, BlinkMacSystemFont, "Segoe UI", sans-serif;
    font-size: 15px;
    line-height: 1.55;
    -webkit-font-smoothing: antialiased;
  }}
  main {{ max-width: 66rem; margin: 0 auto; }}
  h1 {{ font-size: 1.9rem; margin: 0 0 .4rem; color: var(--lime-ink); letter-spacing: -0.015em; }}
  h2 {{
    font-size: 1.15rem; margin: 3rem 0 .9rem; color: var(--lime-ink);
    padding-top: .9rem; border-top: 1px solid var(--rule);
  }}
  h3 {{ font-size: .98rem; margin: 1.8rem 0 .6rem; }}
  p {{ margin: .5rem 0; }}
  .meta {{ color: var(--muted); font-size: .85rem; margin-bottom: 2rem; }}
  .meta span::after {{ content: "  ·  "; }}
  .meta span:last-child::after {{ content: ""; }}
  .cards {{ display: grid; gap: .75rem; grid-template-columns: repeat(auto-fit, minmax(11rem, 1fr)); margin: 1rem 0 .5rem; }}
  .card {{
    background: var(--surface); border: 1px solid var(--rule);
    border-radius: 10px; padding: .85rem .95rem;
  }}
  .card .k {{ font-size: .72rem; text-transform: uppercase; letter-spacing: .06em; color: var(--muted); }}
  .card .v {{ font-size: 1.35rem; font-weight: 600; margin-top: .25rem; }}
  .card.accent .v {{ color: var(--mint-deep); }}
  .scroll {{ overflow-x: auto; margin: 1rem 0; }}
  table {{ border-collapse: collapse; width: 100%; font-size: .84rem; min-width: 34rem; }}
  th, td {{ text-align: left; padding: .5rem .7rem; border-bottom: 1px solid var(--rule); white-space: nowrap; }}
  th {{
    font-size: .72rem; text-transform: uppercase; letter-spacing: .05em;
    color: var(--muted); font-weight: 600;
  }}
  td.n, th.n {{ text-align: right; font-variant-numeric: tabular-nums; }}
  tbody tr:hover {{ background: color-mix(in srgb, var(--accent-soft) 45%, transparent); }}
  .note, .risk {{
    border-radius: 8px; padding: .8rem 1rem; margin: 1rem 0; font-size: .87rem;
  }}
  .note {{
    background: color-mix(in srgb, var(--accent-soft) 65%, transparent);
    border-left: 3px solid var(--mint);
  }}
  .risk {{
    background: color-mix(in srgb, var(--warn) 12%, transparent);
    border-left: 3px solid var(--warn);
  }}
  .tag {{
    display: inline-block; font-size: .68rem; text-transform: uppercase;
    letter-spacing: .05em; padding: .12rem .45rem; border-radius: 999px;
    border: 1px solid var(--rule); color: var(--muted);
  }}
  .v-move {{ color: var(--mint-deep); font-weight: 600; }}
  .v-hold {{ color: var(--muted); }}
  .v-warn {{ color: var(--warn); font-weight: 600; }}
  ul {{ margin: .5rem 0 .5rem 1.1rem; padding: 0; }}
  li {{ margin: .25rem 0; }}
  @media (prefers-color-scheme: dark) {{
    :root {{
      --bone: #1B211E;
      --obsidian: #EDF1EE;
      --lime-ink: #A9E86A;
      --mint-deep: #4FD3A0;
      --accent-soft: #24352C;
      --surface: color-mix(in srgb, var(--bone) 70%, white 6%);
      --rule: color-mix(in srgb, var(--obsidian) 18%, transparent);
      --muted: color-mix(in srgb, var(--obsidian) 60%, transparent);
    }}
  }}
</style>
</head>
<body>
<main>
<h1>Claude Code seat and usage report</h1>
<div class="meta">
  <span>{period}</span><span>generated {generated}</span>
  <span>{billing} billing</span><span>rates as of {as_of}</span>
</div>
{body}
</main>
</body>
</html>
"""


def render_html(
    people: List[PersonAnalysis],
    context: Dict[str, Any],
    pricing: Pricing,
    start: date,
    end: date,
    billing: str,
) -> str:
    from html import escape

    parts: List[str] = []
    add = parts.append

    total_value = sum(p.value for p in people)
    total_billed = sum(p.billed or 0.0 for p in people if p.billed is not None)
    total_seats = sum(p.seat_price or 0.0 for p in people if p.seat_price is not None)
    movers = [p for p in people if p.verdict == "move to premium"]
    net = sum(p.delta or 0.0 for p in movers)

    missing_days = context.get("missing_days") or []
    if missing_days:
        total_days = context.get("days_in_period") or len(missing_days)
        add(
            f'<div class="risk"><strong>Incomplete data.</strong> '
            f"{len(missing_days)} of {total_days} days are absent from the cache. "
            f"Every total below is understated. Re-run without offline mode before "
            f"using these numbers.</div>"
        )

    add('<div class="cards">')
    for label, value, accent in (
        ("People", str(len(people)), False),
        ("Seat cost", money(total_seats, 0), False),
        ("Billed extra usage", money(total_billed), False),
        ("Usage value at API rates", money(total_value), False),
        ("Seat moves indicated", str(len(movers)), True),
        ("Modelled period saving", money(net), True),
    ):
        add(f'<div class="card{" accent" if accent else ""}"><div class="k">{escape(label)}</div>'
            f'<div class="v">{escape(value)}</div></div>')
    add("</div>")
    add(
        '<div class="note">Usage value is measured. Billed extra usage is supplied by an '
        "operator from claude.ai billing. Seat moves and the modelled saving are derived "
        "from a calibrated allowance, and carry the assumptions listed at the end.</div>"
    )

    def verdict_class(verdict: str) -> str:
        if verdict in ("move to premium", "consider standard"):
            return "v-move"
        if verdict in ("undecidable", "no comparison", "no seat supplied", "premium may pay off"):
            return "v-warn"
        return "v-hold"

    standard_people = [p for p in people if p.seat == "standard" and p.seat_applicable]
    if standard_people:
        add("<h2>Standard seats</h2>")
        add('<div class="scroll"><table><thead><tr>')
        for header in (
            "Person", "Usage value", "Billed extra", "Current total", "Max saving",
            "Modelled premium extra", "Premium total", "Delta", "Verdict",
        ):
            css = ' class="n"' if header not in ("Person", "Verdict") else ""
            add(f"<th{css}>{escape(header)}</th>")
        add("</tr></thead><tbody>")
        for person in sorted(standard_people, key=lambda p: -(p.billed or 0)):
            add(
                f"<tr><td>{escape(person.email)}</td>"
                f'<td class="n">{money(person.value)}</td>'
                f'<td class="n">{money(person.billed)}</td>'
                f'<td class="n">{money(person.current_total)}</td>'
                f'<td class="n">{money(person.hard_bound_saving)}</td>'
                f'<td class="n">{money(person.counterfactual_extra)}</td>'
                f'<td class="n">{money(person.counterfactual_total)}</td>'
                f'<td class="n">{money(person.delta)}</td>'
                f'<td class="{verdict_class(person.verdict)}">{escape(person.verdict)}</td></tr>'
            )
        add("</tbody></table></div>")

    premium_people = [p for p in people if p.seat == "premium" and p.seat_applicable]
    if premium_people:
        add("<h2>Premium seats</h2>")
        add('<div class="scroll"><table><thead><tr>')
        for header in (
            "Person", "Usage value", "Billed extra", "Current total",
            "Modelled standard extra", "Standard total", "Delta", "Verdict",
        ):
            css = ' class="n"' if header not in ("Person", "Verdict") else ""
            add(f"<th{css}>{escape(header)}</th>")
        add("</tr></thead><tbody>")
        for person in sorted(premium_people, key=lambda p: -p.value):
            add(
                f"<tr><td>{escape(person.email)}</td>"
                f'<td class="n">{money(person.value)}</td>'
                f'<td class="n">{money(person.billed)}</td>'
                f'<td class="n">{money(person.current_total)}</td>'
                f'<td class="n">{money(person.counterfactual_extra)}</td>'
                f'<td class="n">{money(person.counterfactual_total)}</td>'
                f'<td class="n">{money(person.delta)}</td>'
                f'<td class="{verdict_class(person.verdict)}">{escape(person.verdict)}</td></tr>'
            )
        add("</tbody></table></div>")
        add(
            '<div class="note">Delta is positive when the standard seat would be '
            "cheaper for the period.</div>"
        )

    add("<h2>Usage patterns</h2>")
    add('<div class="scroll"><table><thead><tr>')
    for header in (
        "Person", "Value", "Sessions", "Value / session", "Peak week share",
        "Cache-read share", "Reject rate", "Opus-tier share",
    ):
        css = ' class="n"' if header != "Person" else ""
        add(f"<th{css}>{escape(header)}</th>")
    add("</tr></thead><tbody>")
    for person in sorted(people, key=lambda p: -p.value):
        actor = person.actor
        tiers = actor.tier_costs(pricing)
        top = tiers.get("opus", 0.0) + tiers.get("fable", 0.0)
        peak = max((w.value for w in person.weeks), default=0.0)
        add(
            f"<tr><td>{escape(person.email)}</td>"
            f'<td class="n">{money(person.value)}</td>'
            f'<td class="n">{thousands(actor.sessions)}</td>'
            f'<td class="n">{money(safe_div(person.value, actor.sessions))}</td>'
            f'<td class="n">{pct(safe_div(peak, person.value))}</td>'
            f'<td class="n">{pct(actor.cache_read_share, 1)}</td>'
            f'<td class="n">{pct(actor.reject_rate, 1)}</td>'
            f'<td class="n">{pct(safe_div(top, person.value))}</td></tr>'
        )
    add("</tbody></table></div>")

    add("<h2>Levers</h2>")
    add('<div class="scroll"><table><thead><tr><th>Person</th><th>Lever</th>'
        '<th class="n">Indicative value</th><th>Confidence</th></tr></thead><tbody>')
    rows = 0
    for person in sorted(people, key=lambda p: -p.value):
        for lever in sorted(person.levers, key=lambda l: -(l.amount or 0)):
            if not lever.amount or lever.amount <= 0.005:
                continue
            rows += 1
            add(
                f"<tr><td>{escape(person.email)}</td><td>{escape(lever.name)}</td>"
                f'<td class="n">{money(lever.amount)}</td>'
                f"<td><span class=\"tag\">{escape(lever.confidence)}</span></td></tr>"
            )
    if not rows:
        add('<tr><td colspan="4">No lever clears the reporting threshold.</td></tr>')
    add("</tbody></table></div>")
    add(
        '<div class="risk">Lever values are indicative, not committed savings. Model '
        "routing trades capability for cost, the cache figure is an upper bound, and "
        "the rework figure is a ceiling.</div>"
    )

    add("<h2>Assumptions</h2>")
    add("<ul>")
    add(
        f"<li>Seat prices {money(context['price_standard'])} standard and "
        f"{money(context['price_premium'])} premium per person for this period, "
        f"{billing} billing, prorated by "
        f"{context.get('seat_period_factor', 1.0):.2f} of a calendar month, as of "
        f"{escape(pricing.as_of)}.</li>"
    )
    add("<li>Extra usage bills at standard API rates.</li>")
    add(
        f"<li>Premium allowance is {context['premium_ratio']:g} times standard, from "
        "the published per-session multipliers.</li>"
    )
    add("<li>Weekly windows are fixed Monday to Sunday; the real reset is rolling.</li>")
    add(
        "<li>Claude usage on web, desktop, and Cowork shares the same limit but is not "
        "measured here.</li>"
    )
    add("</ul>")

    return HTML_TEMPLATE.format(
        period=f"{start.isoformat()} to {end.isoformat()}",
        generated=datetime.now(timezone.utc).strftime("%Y-%m-%d %H:%M UTC"),
        billing=billing,
        as_of=pricing.as_of,
        body="\n".join(parts),
    )


# ---------------------------------------------------------------------------
# entry point
# ---------------------------------------------------------------------------


def resolve_period(args: argparse.Namespace) -> Tuple[date, date]:
    if args.month:
        if not re.fullmatch(r"\d{4}-\d{2}", args.month):
            raise SystemExit("--month expects YYYY-MM")
        year, month = (int(part) for part in args.month.split("-"))
        start = date(year, month, 1)
        end = date(year + (month == 12), (month % 12) + 1, 1) - timedelta(days=1)
        today = datetime.now(timezone.utc).date()
        if end >= today:
            end = today - timedelta(days=1)
        if end < start:
            raise SystemExit(f"--month {args.month} has no completed days yet")
        return start, end
    if not args.start:
        raise SystemExit("supply either --month YYYY-MM or --start YYYY-MM-DD")
    start = date.fromisoformat(args.start)
    end = (
        date.fromisoformat(args.end)
        if args.end
        else datetime.now(timezone.utc).date() - timedelta(days=1)
    )
    if end < start:
        raise SystemExit("--end is before --start")
    return start, end


def main(argv: Optional[List[str]] = None) -> int:
    parser = argparse.ArgumentParser(
        description="Claude Code seat and usage report",
        formatter_class=argparse.RawDescriptionHelpFormatter,
        epilog=(
            "Examples:\n"
            "  python3 claude_usage_report.py --month 2026-06 --seats seats.csv\n"
            "  python3 claude_usage_report.py --start 2026-06-01 --end 2026-06-30 \\\n"
            "      --seats seats.csv --out report.md --html report.html --json report.json\n"
        ),
    )
    period = parser.add_argument_group("period")
    period.add_argument("--month", help="billing month as YYYY-MM, aligns with the billing reset")
    period.add_argument("--start", help="first day, YYYY-MM-DD")
    period.add_argument("--end", help="last day, YYYY-MM-DD, defaults to yesterday UTC")

    inputs = parser.add_argument_group("inputs")
    inputs.add_argument("--seats", help="roster CSV: email, seat, billed_extra_usage_usd, note")
    inputs.add_argument(
        "--default-seat",
        choices=("standard", "premium"),
        help="seat tier for people absent from the roster",
    )
    inputs.add_argument("--pricing", default=DEFAULT_PRICING_PATH, help="rate card JSON")
    inputs.add_argument(
        "--api-key-env",
        default="ANTHROPIC_ADMIN_KEY",
        help="environment variable holding the Admin API key",
    )
    inputs.add_argument("--cache", help="path to a raw response cache, read and written")
    inputs.add_argument(
        "--offline", action="store_true", help="use the cache only, make no API calls"
    )

    model = parser.add_argument_group("model")
    model.add_argument(
        "--billing", choices=("monthly", "annual"), default="monthly", help="seat billing basis"
    )
    model.add_argument(
        "--premium-ratio",
        type=float,
        help="premium allowance divided by standard allowance, defaults to the pricing file",
    )
    model.add_argument(
        "--substitution-share",
        type=float,
        default=0.25,
        help="share of Opus-tier work priced against the substitution model, default 0.25",
    )

    outputs = parser.add_argument_group("outputs")
    outputs.add_argument("--out", help="markdown output path, defaults to stdout")
    outputs.add_argument("--json", dest="json_out", help="machine-readable output path")
    outputs.add_argument("--html", dest="html_out", help="self-contained HTML output path")

    args = parser.parse_args(argv)

    start, end = resolve_period(args)
    pricing = load_pricing(args.pricing)
    premium_ratio = (
        args.premium_ratio if args.premium_ratio is not None else pricing.default_premium_ratio()
    )
    if premium_ratio <= 0:
        raise SystemExit("--premium-ratio must be positive")
    if not 0.0 < args.substitution_share <= 1.0:
        raise SystemExit("--substitution-share must be between 0 and 1")

    if args.offline and not args.cache:
        raise SystemExit("--offline needs --cache, there is nothing else to read from")

    seats = load_seats(args.seats, args.default_seat)
    api_key = os.environ.get(args.api_key_env)
    if not api_key and not args.offline:
        raise SystemExit(
            f"{args.api_key_env} is not set. Export an Admin API key (sk-ant-admin...) "
            f"or run with --offline against a cache."
        )

    eprint(f"Period {start} to {end}")
    days, missing_days = fetch_range(api_key, start, end, args.cache, args.offline)
    if missing_days:
        eprint(
            f"WARNING: {len(missing_days)} of {(end - start).days + 1} days are absent "
            f"from the cache. Every total below understates reality."
        )
    actors = aggregate(days)
    if not actors:
        eprint(
            "No Claude Code activity returned for this period. If that is unexpected, "
            "check the period and whether the cache actually holds these days."
        )

    people, other, context = analyse(
        actors,
        seats,
        pricing,
        start,
        end,
        args.billing,
        premium_ratio,
        args.substitution_share,
        args.default_seat,
    )
    context["missing_days"] = missing_days
    context["days_in_period"] = (end - start).days + 1

    markdown = render_markdown(
        people, other, context, pricing, start, end, args.billing, args.seats
    )
    if args.out:
        with open(args.out, "w", encoding="utf-8") as handle:
            handle.write(markdown)
        eprint(f"Markdown written to {args.out}")
    else:
        print(markdown)

    if args.json_out:
        payload = render_json(people, other, context, pricing, start, end, args.billing)
        with open(args.json_out, "w", encoding="utf-8") as handle:
            json.dump(payload, handle, indent=2)
        eprint(f"JSON written to {args.json_out}")

    if args.html_out:
        with open(args.html_out, "w", encoding="utf-8") as handle:
            handle.write(render_html(people, context, pricing, start, end, args.billing))
        eprint(f"HTML written to {args.html_out}")

    return 0


if __name__ == "__main__":
    sys.exit(main())

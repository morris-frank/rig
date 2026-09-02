#!/usr/bin/env python3
"""mintfactory — mint adjective-noun keys as a 3×4 terminal grid.

Each call samples 12 usable keys from cached word lists (dariusk/corpora),
rejecting pairs via a small deterministic rule + ref-set filter.

Examples:

    mintfactory
    mintfactory --stats
    mintfactory --refresh
    mintfactory -n 24
"""

from __future__ import annotations

import argparse
import json
import re
import secrets
import sys
import urllib.error
import urllib.request
from pathlib import Path

COUNT = 12
COLS = 3  # 4 rows × 3 cols when count == 12 (higher than wide)
CACHE_DIR = Path.home() / ".cache" / "mintfactory"
ADJS_URL = "https://raw.githubusercontent.com/dariusk/corpora/master/data/words/adjs.json"
NOUNS_URL = "https://raw.githubusercontent.com/dariusk/corpora/master/data/words/nouns.json"
WORD_RE = re.compile(r"^[a-z]{3,12}$")
SUFFIXES = (
    "ingly",
    "ation",
    "ments",
    "ness",
    "ment",
    "tion",
    "able",
    "ible",
    "ously",
    "ally",
    "ing",
    "ers",
    "ies",
    "ied",
    "ely",
    "ly",
    "ed",
    "er",
    "es",
    "s",
)

# Never use on either side (corpora is not curated for name-keys).
WORD_BLOCKLIST: frozenset[str] = frozenset(
    {
        "anus",
        "genitals",
        "halfbreed",
        "nazi",
        "negro",
        "penis",
        "rape",
        "rapist",
        "retard",
        "retarded",
        "slut",
        "vagina",
        "whore",
    }
)

# Curated membership sets. A word may land in several; tag-pair edges reject.
REF_SETS: dict[str, frozenset[str]] = {
    "body": frozenset(
        {
            "blood",
            "bone",
            "brain",
            "breast",
            "corpse",
            "flesh",
            "gut",
            "guts",
            "heart",
            "liver",
            "lung",
            "skin",
            "skull",
            "spine",
            "throat",
            "tongue",
            "tooth",
            "vein",
        }
    ),
    "violence": frozenset(
        {
            "bloody",
            "brutal",
            "cruel",
            "deadly",
            "fatal",
            "fierce",
            "gory",
            "grim",
            "lethal",
            "murderous",
            "savage",
            "violent",
            "warlike",
        }
    ),
    "death": frozenset(
        {
            "dead",
            "death",
            "dying",
            "fatal",
            "funeral",
            "grave",
            "kill",
            "killer",
            "mortal",
            "tomb",
        }
    ),
    "disease": frozenset(
        {
            "cancer",
            "disease",
            "fever",
            "ill",
            "infection",
            "plague",
            "poison",
            "sick",
            "toxic",
            "virus",
        }
    ),
    "excretion": frozenset(
        {
            "dung",
            "feces",
            "filth",
            "foul",
            "mucus",
            "pus",
            "sewage",
            "slime",
            "urine",
            "vomit",
        }
    ),
    "intimate": frozenset(
        {
            "aroused",
            "erotic",
            "lust",
            "lustful",
            "nude",
            "sensual",
            "sexy",
            "sexual",
        }
    ),
    "child": frozenset(
        {
            "baby",
            "child",
            "infant",
            "kid",
            "little",
            "toddler",
            "young",
            "youth",
        }
    ),
    "slur_adjacent": frozenset(
        {
            "idiot",
            "imbecile",
            "moron",
            "stupid",
        }
    ),
}

# Reject when an adj tag and a noun tag form one of these unordered pairs.
FORBIDDEN_TAG_PAIRS: frozenset[frozenset[str]] = frozenset(
    {
        frozenset({"body", "violence"}),
        frozenset({"body", "death"}),
        frozenset({"body", "disease"}),
        frozenset({"body", "excretion"}),
        frozenset({"child", "violence"}),
        frozenset({"child", "death"}),
        frozenset({"child", "intimate"}),
        frozenset({"child", "disease"}),
        frozenset({"intimate", "violence"}),
        frozenset({"intimate", "excretion"}),
        frozenset({"death", "intimate"}),
        frozenset({"slur_adjacent", "child"}),
        frozenset({"violence", "excretion"}),
    }
)

# Tags that poison a key on either side alone (not just in combination).
SOLO_REJECT_TAGS: frozenset[str] = frozenset({"excretion", "intimate", "slur_adjacent"})

# Exact pair overrides (adj-noun), lowercase. Tiny seed; grow as needed.
FORBIDDEN_EXACT: frozenset[str] = frozenset(
    {
        "hot-dog",
        "cold-war",
        "busy-body",
        "green-house",
    }
)


def die(msg: str, code: int = 1) -> None:
    print(f"mintfactory: {msg}", file=sys.stderr)
    raise SystemExit(code)


def normalize_word(raw: str) -> str | None:
    word = raw.strip().lower().replace(" ", "").replace("-", "").replace("'", "")
    if not WORD_RE.match(word) or word in WORD_BLOCKLIST:
        return None
    return word


def fetch_json(url: str) -> object:
    req = urllib.request.Request(url, headers={"User-Agent": "mintfactory/1.0"})
    try:
        with urllib.request.urlopen(req, timeout=30) as resp:
            return json.loads(resp.read().decode("utf-8"))
    except urllib.error.URLError as exc:
        die(f"fetch failed ({url}): {exc}")
    except json.JSONDecodeError as exc:
        die(f"bad JSON from {url}: {exc}")
    raise AssertionError("unreachable")


def words_from_corpora(payload: object, key: str) -> list[str]:
    if not isinstance(payload, dict):
        die(f"unexpected corpora payload for {key}")
    items = payload.get(key)
    if not isinstance(items, list):
        die(f"corpora missing list under '{key}'")
    out: list[str] = []
    seen: set[str] = set()
    for item in items:
        if not isinstance(item, str):
            continue
        word = normalize_word(item)
        if word is None or word in seen:
            continue
        seen.add(word)
        out.append(word)
    if len(out) < 50:
        die(f"too few usable words after filter for {key}: {len(out)}")
    return sorted(out)


def load_word_list(
    name: str,
    url: str,
    json_key: str,
    cache_dir: Path,
    *,
    refresh: bool,
) -> list[str]:
    path = cache_dir / f"{name}.txt"
    if refresh or not path.is_file():
        cache_dir.mkdir(parents=True, exist_ok=True)
        words = words_from_corpora(fetch_json(url), json_key)
        path.write_text("\n".join(words) + "\n", encoding="utf-8")
    else:
        words = []
        for line in path.read_text(encoding="utf-8").splitlines():
            line = line.strip()
            if not line or line.startswith("#"):
                continue
            word = normalize_word(line)
            if word is not None:
                words.append(word)
        if len(words) < 50:
            # Corrupt / empty cache → refetch once.
            return load_word_list(name, url, json_key, cache_dir, refresh=True)
    return words


def stem(word: str) -> str:
    """Strip a trailing English-ish suffix once. Basic, deterministic."""
    if len(word) < 5:
        return word
    for suf in SUFFIXES:
        if word.endswith(suf) and len(word) - len(suf) >= 3:
            return word[: -len(suf)]
    return word


def tags_for(word: str) -> frozenset[str]:
    return frozenset(tag for tag, members in REF_SETS.items() if word in members)


def is_forbidden(adj: str, noun: str) -> bool:
    if f"{adj}-{noun}" in FORBIDDEN_EXACT:
        return True

    if adj == noun:
        return True

    # Containment (avoid short false positives).
    if len(adj) >= 4 and adj in noun:
        return True
    if len(noun) >= 4 and noun in adj:
        return True

    # Shared prefix / stem collision.
    prefix = 0
    for a, b in zip(adj, noun):
        if a != b:
            break
        prefix += 1
    if prefix >= 4:
        return True
    if stem(adj) == stem(noun) and len(stem(adj)) >= 4:
        return True

    # Ref-set tag edges.
    adj_tags = tags_for(adj)
    noun_tags = tags_for(noun)
    if (adj_tags | noun_tags) & SOLO_REJECT_TAGS:
        return True
    if adj_tags and noun_tags:
        for a in adj_tags:
            for n in noun_tags:
                if frozenset({a, n}) in FORBIDDEN_TAG_PAIRS:
                    return True
        # Same heavy tag on both sides.
        if adj_tags & noun_tags & {"violence", "death", "disease"}:
            return True

    return False


def mint_keys(adjs: list[str], nouns: list[str], n: int) -> list[str]:
    if n <= 0:
        die("count must be positive")
    keys: list[str] = []
    seen: set[str] = set()
    # Bound attempts so a pathological filter cannot hang.
    budget = max(5000, n * 200)
    attempts = 0
    while len(keys) < n and attempts < budget:
        attempts += 1
        adj = secrets.choice(adjs)
        noun = secrets.choice(nouns)
        if is_forbidden(adj, noun):
            continue
        key = f"{adj}-{noun}"
        if key in seen:
            continue
        seen.add(key)
        keys.append(key)
    if len(keys) < n:
        die(f"only minted {len(keys)}/{n} keys after {attempts} draws")
    return keys


def format_grid(keys: list[str], cols: int = COLS) -> str:
    if not keys:
        return ""
    width = max(len(k) for k in keys)
    lines: list[str] = []
    for i in range(0, len(keys), cols):
        row = keys[i : i + cols]
        lines.append("  ".join(k.ljust(width) for k in row).rstrip())
    return "\n".join(lines)


def count_usable(adjs: list[str], nouns: list[str]) -> tuple[int, int, int]:
    raw = len(adjs) * len(nouns)
    usable = sum(1 for a in adjs for n in nouns if not is_forbidden(a, n))
    return len(adjs), len(nouns), usable


def parse_args(argv: list[str] | None = None) -> argparse.Namespace:
    p = argparse.ArgumentParser(
        prog="mintfactory",
        description="Mint adjective-noun keys in a 3×4 terminal grid.",
    )
    p.add_argument(
        "-n",
        "--count",
        type=int,
        default=COUNT,
        help=f"how many keys to mint (default {COUNT})",
    )
    p.add_argument(
        "--stats",
        action="store_true",
        help="print list sizes and usable-pair capacity, then exit",
    )
    p.add_argument(
        "--refresh",
        action="store_true",
        help="refetch word lists into the cache before minting",
    )
    p.add_argument(
        "--cache-dir",
        type=Path,
        default=CACHE_DIR,
        help=f"word-list cache directory (default {CACHE_DIR})",
    )
    return p.parse_args(argv)


def main(argv: list[str] | None = None) -> int:
    args = parse_args(argv)
    cache_dir = args.cache_dir.expanduser()

    adjs = load_word_list("adjectives", ADJS_URL, "adjs", cache_dir, refresh=args.refresh)
    nouns = load_word_list("nouns", NOUNS_URL, "nouns", cache_dir, refresh=args.refresh)

    if args.stats:
        n_adj, n_noun, usable = count_usable(adjs, nouns)
        raw = n_adj * n_noun
        print(f"Adjectives: {n_adj:,}")
        print(f"Nouns:      {n_noun:,}")
        print(f"Raw pairs:  {raw:,}")
        print(f"Rejected:   {raw - usable:,}")
        print(f"Usable:     {usable:,}")
        print(f"Cache:      {cache_dir}")
        return 0

    keys = mint_keys(adjs, nouns, args.count)
    print(format_grid(keys, cols=COLS))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())

#!/usr/bin/env python3
"""notion-import-csv — infer Notion schema from CSV columns and create a database."""

from __future__ import annotations

import os
import re
import time
from pathlib import Path
import ui


pd = None


def require_pandas():
    global pd
    if pd is None:
        try:
            import pandas as pandas_module
        except ModuleNotFoundError as exc:
            ui.die(f"Missing dependency: {exc.name}")
        pd = pandas_module
    return pd


MULTI_HINTS = {
    "subcategory",
    "differentiators",
    "sources",
    "deployment_modes",
    "governance_features",
    "integrations",
    "key_features",
    "knowledge_representation",
    "memory_scope",
    "memory_write_trigger",
    "protocol_support",
    "retrieval_strategy",
    "runtime_context_injection",
    "storage_backend",
    "supported_llm_interfaces",
    "context_creation_mode",
}

SELECT_HINTS = {
    "category",
    "context_model",
    "context_authority_model",
    "automatic_memory_generation",
    "collaboration_model",
    "cost_model",
    "license",
    "match_status",
    "maturity_level",
}

BOOL_HINTS = {"self_hostable", "chatgpt_plus_compatible", "claude_desktop_compatible", "supports_shared_team_memory"}

URL_HINTS = {"url", "website", "github_repo"}


def split_multi(v):
    return [x.strip() for x in re.split(r"\s*;\s*|\n+", str(v)) if x.strip()]


def clean_option(v):
    return str(v).strip()[:100]


def infer_type(col, values):
    lc = col.lower()
    vals = [str(v).strip() for v in values if str(v).strip()]

    if lc in {"name", "tool_name", "title"}:
        return "title"

    if lc in URL_HINTS or lc.endswith("_url") or lc.endswith("_repo"):
        return "url"

    if lc in BOOL_HINTS or lc.endswith("_matched"):
        return "checkbox"

    if vals and all(v.lower() in {"true", "false", "yes", "no", "1", "0"} for v in vals):
        return "checkbox"

    if vals and all(re.fullmatch(r"-?\d+(\.\d+)?", v) for v in vals):
        return "number"

    if lc in MULTI_HINTS:
        return "multi_select"

    if lc in SELECT_HINTS:
        return "select"

    if any(";" in v or "\n" in v for v in vals):
        avg_items = sum(len(split_multi(v)) for v in vals) / max(len(vals), 1)
        if avg_items > 1.2:
            return "multi_select"

    unique = set(vals)
    if vals and len(unique) <= min(30, max(3, len(vals) // 2)) and max(map(len, vals)) <= 100:
        return "select"

    return "rich_text"


def prop_schema(t, values):
    if t == "title":
        return {"title": {}}

    if t in {"select", "multi_select"}:
        opts = []
        seen = set()

        for v in values:
            parts = split_multi(v) if t == "multi_select" else [v]
            for p in parts:
                name = clean_option(p)
                if name and name not in seen:
                    seen.add(name)
                    opts.append({"name": name})

        return {t: {"options": opts[:100]}}

    return {t: {}}


def prop_value(t, value):
    pandas = require_pandas()
    value = "" if pd.isna(value) else str(value).strip()

    if t == "title":
        return {"title": [{"type": "text", "text": {"content": value[:2000] or "Untitled"}}]}

    if t == "rich_text":
        return {"rich_text": [{"type": "text", "text": {"content": value[:2000]}}] if value else []}

    if t == "url":
        return {"url": value or None}

    if t == "number":
        try:
            return {"number": float(value) if value else None}
        except ValueError:
            return {"number": None}

    if t == "checkbox":
        return {"checkbox": value.lower() in {"true", "1", "yes", "y"}}

    if t == "select":
        return {"select": {"name": clean_option(value)} if value else None}

    if t == "multi_select":
        return {"multi_select": [{"name": clean_option(x)} for x in split_multi(value)[:100]]}

    return {"rich_text": []}


def parse_args():
    p = ui.parser(
        prog="notion-import-csv",
        banner_command="notion-import-csv",
        banner_subtitle="Infer Notion schema from CSV columns",
        description="Create a Notion database from CSV with inferred property types.",
    )
    p.add_argument("csv_path")
    p.add_argument("--db-title", default=None)
    p.add_argument("--rate-sleep", type=float, default=0.35)
    p.add_argument("--dry-run", action="store_true")
    return p.parse_args()


def main():
    args = parse_args()
    if ui.should_show_banner():
        ui.print_banner("notion-import-csv", "Infer Notion schema from CSV columns")
    pandas = require_pandas()

    csv_path = Path(args.csv_path)
    db_title = args.db_title or csv_path.stem.replace("_", " ").replace("-", " ").title()

    df = pandas.read_csv(csv_path).fillna("")

    inferred = {col: infer_type(col, df[col].tolist()) for col in df.columns}

    title_cols = [c for c, t in inferred.items() if t == "title"]
    title_col = (
        "name"
        if "name" in df.columns
        else (
            "tool_name"
            if "tool_name" in df.columns
            else "title" if "title" in df.columns else title_cols[0] if title_cols else df.columns[0]
        )
    )

    inferred = {col: ("title" if col == title_col else ("rich_text" if t == "title" else t)) for col, t in inferred.items()}

    if args.dry_run:
        for col, t in inferred.items():
            ui.say(f"{col}: {t}")
        return

    token = os.environ.get("NOTION_TOKEN")
    if not token:
        ui.die("Missing NOTION_TOKEN")

    try:
        from notion_client import Client
    except ModuleNotFoundError as exc:
        ui.die(f"Missing dependency: {exc.name}")

    notion = Client(auth=token)

    properties = {col: prop_schema(inferred[col], df[col].tolist()) for col in df.columns}

    db = notion.databases.create(
        parent={"type": "workspace", "workspace": True},
        title=[{"type": "text", "text": {"content": db_title}}],
        properties=properties,
    )

    for _, row in df.iterrows():
        notion.pages.create(
            parent={"database_id": db["id"]},
            properties={col: prop_value(inferred[col], row[col]) for col in df.columns},
        )
        time.sleep(args.rate_sleep)

    ui.ok(f"Created Notion database: {db['url']}")


if __name__ == "__main__":
    main()

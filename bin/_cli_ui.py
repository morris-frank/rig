#!/usr/bin/env python3
"""Stable import shim for the shared CLI UI helper."""

from __future__ import annotations

import importlib.util
from pathlib import Path


_IMPL_PATH = Path(__file__).with_name(".cli_ui.py")
_SPEC = importlib.util.spec_from_file_location("_cli_ui_impl", _IMPL_PATH)
if _SPEC is None or _SPEC.loader is None:
    raise ImportError(f"Could not load shared CLI UI helper from {_IMPL_PATH}")

_MODULE = importlib.util.module_from_spec(_SPEC)
_SPEC.loader.exec_module(_MODULE)


for _name in dir(_MODULE):
    if _name.startswith("__") and _name not in {"__doc__", "__all__"}:
        continue
    globals()[_name] = getattr(_MODULE, _name)


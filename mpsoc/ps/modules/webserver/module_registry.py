"""Shared discovery of installed/source module descriptors."""

from __future__ import annotations

import json
import os
from pathlib import Path


def descriptor_roots() -> list[Path]:
    roots: list[Path] = []
    env = os.environ.get("MPSOC_MODULE_DESCRIPTOR_DIRS", "")
    for item in env.split(os.pathsep):
        if item:
            roots.append(Path(item))
    roots.append(Path("/usr/share/mpsoc/modules"))
    env_contracts = os.environ.get("MPSOC_CONTRACTS_DIR", "")
    if env_contracts:
        roots.append(Path(env_contracts))
    parents = list(Path(__file__).resolve().parents)
    for parent in parents:
        candidate = parent / "contracts"
        if candidate.is_dir():
            roots.append(candidate)
            break
    else:
        for parent in parents:
            candidate = parent / "modules"
            if candidate.is_dir() and any(candidate.glob("*/module.json")):
                roots.append(candidate)
                break
    return roots


def discover_descriptors() -> list[tuple[dict, Path]]:
    found: list[tuple[dict, Path]] = []
    seen: set[str] = set()
    for root in descriptor_roots():
        if not root.is_dir():
            continue
        for meta_path in sorted(root.glob("*/module.json")):
            try:
                meta = json.loads(meta_path.read_text())
            except (OSError, json.JSONDecodeError):
                continue
            name = meta.get("name")
            if not name or name in seen:
                continue
            seen.add(name)
            found.append((meta, meta_path.parent))
    return found


def list_descriptors() -> list[dict]:
    return [meta for meta, _module_dir in discover_descriptors()]


def select_module_descriptor(name: str | None = None) -> dict:
    target = name or os.environ.get("MPSOC_MODULE_NAME")
    descriptors = list_descriptors()
    if target:
        for meta in descriptors:
            if meta.get("name") == target:
                return meta
        raise RuntimeError(f"module descriptor not found: {target}")
    if not descriptors:
        raise RuntimeError("no module descriptors found")
    return descriptors[0]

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
    env_ps = os.environ.get("MPSOC_PS_MODULES_DIR", "")
    if env_ps:
        roots.append(Path(env_ps))
    roots.append(Path("/usr/share/mpsoc/modules"))
    repo_mpsoc = Path(__file__).resolve().parents[2]
    roots.append(repo_mpsoc / "ps" / "modules")
    return roots


def list_descriptors() -> list[dict]:
    found: list[dict] = []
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
            found.append(meta)
    return found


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

#!/usr/bin/env python3
"""Write/read/verify the my_module AXI-Lite registers."""

from __future__ import annotations

import sys
from pathlib import Path

_THIS_DIR = Path(__file__).resolve().parent
_MODULE_PYTHON = _THIS_DIR.parents[0] / "python"
_COMMON_TESTS = _THIS_DIR.parents[2] / "common" / "tests"
for _path in (_MODULE_PYTHON, _COMMON_TESTS):
    if _path.is_dir() and str(_path) not in sys.path:
        sys.path.insert(0, str(_path))

import my_module  # noqa: E402
from module_test_cli import run_module_test_cli  # noqa: E402


def main(argv: list[str] | None = None) -> int:
    return run_module_test_cli(my_module, argv)


if __name__ == "__main__":
    raise SystemExit(main())

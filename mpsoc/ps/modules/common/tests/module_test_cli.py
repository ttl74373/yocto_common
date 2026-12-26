"""Shared CLI for module register write/read/verify tests.

A module's ``sw/tests/test_<name>.py`` only needs to load its adapter module and
call :func:`run_module_test_cli`.
"""

from __future__ import annotations

import argparse
import sys
from types import ModuleType



def load_generic_adapter(module_name: str, search_from: str | None = None):
    """Return a standard adapter built directly from contracts/<name>/module.json."""
    import sys
    from pathlib import Path

    common_python = Path(__file__).resolve().parents[1] / "python"
    if common_python.is_dir() and str(common_python) not in sys.path:
        sys.path.insert(0, str(common_python))
    import mpsoc_module

    descriptor = mpsoc_module.load_module_descriptor(
        module_name, search_from=search_from
    )
    return mpsoc_module.build_module_adapter(descriptor)

def _parse_int(adapter: ModuleType, text: str) -> int:
    return int(adapter.parse_register_value(text))


def run_module_test_cli(
    adapter: ModuleType,
    argv: list[str] | None = None,
) -> int:
    parser = argparse.ArgumentParser(description=adapter.__doc__)
    parser.add_argument(
        "--device-tree",
        default=adapter.DEFAULT_DT_ROOT,
        help=f"device tree root (default: {adapter.DEFAULT_DT_ROOT})",
    )
    parser.add_argument(
        "--base",
        type=lambda text: _parse_int(adapter, text),
        default=None,
        help="override AXI-Lite register base address (e.g. 0x80020000)",
    )
    parser.add_argument(
        "--count",
        type=int,
        default=None,
        help=f"number of 32-bit registers (default: {adapter.DEFAULT_REG_COUNT})",
    )
    parser.add_argument(
        "--no-restore",
        action="store_true",
        help="leave test patterns in the writable registers",
    )
    parser.add_argument(
        "--uio-dev",
        default=None,
        help="explicit UIO device path (e.g. /dev/uio0); default: find by name",
    )
    parser.add_argument(
        "--devmem",
        action="store_true",
        help="use /dev/mem instead of the UIO device (debug fallback)",
    )
    parser.add_argument(
        "--simulate",
        action="store_true",
        help="use an in-memory register block instead of hardware",
    )
    args = parser.parse_args(argv)

    try:
        bank, info = adapter.make_register_bank(
            base_override=args.base,
            dt_root=args.device_tree,
            count=args.count,
            simulate=args.simulate,
            use_uio=not args.devmem,
            uio_device=args.uio_dev,
        )
    except (adapter.RegisterError, ValueError) as exc:
        print(f"FAIL: {exc}", file=sys.stderr)
        return 1

    try:
        if info.node_path is not None:
            print(f"device tree node: {info.node_path}")
        print(
            f"base={adapter.format_hex(info.base)} count={bank.count} "
            f"backend={bank.backend_name} "
            f"(reg0 magic={adapter.format_hex(adapter.MAGIC)})"
        )
        failures = adapter.selftest(bank, restore=not args.no_restore)
    except adapter.RegisterError as exc:
        print(f"FAIL: {exc}", file=sys.stderr)
        return 1
    finally:
        bank.close()

    if failures:
        for failure in failures:
            print(f"FAIL: {failure}", file=sys.stderr)
        print("RESULT: FAIL")
        return 1
    counter_note = (
        ", including counter"
        if getattr(adapter, "COUNTER_INDEX", None) is not None
        else ""
    )
    print(
        f"PASS: AXI-Lite register block verified ({bank.count} registers{counter_note})"
    )
    print("RESULT: PASS")
    return 0

#!/usr/bin/env python3
"""Write/read/verify the my_module AXI-Lite registers.

The register base is discovered from the Linux device tree (or overridden
with --base). Run on the target board after booting the matching PL bitstream.
"""

from __future__ import annotations

import argparse
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "python"))

from my_module import (
    DEFAULT_DT_ROOT,
    DEFAULT_REG_COUNT,
    MAGIC,
    RegisterError,
    format_hex,
    make_register_bank,
    parse_register_value,
    selftest,
)


def _parse_int(text: str) -> int:
    return int(parse_register_value(text))


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument(
        "--device-tree",
        default=DEFAULT_DT_ROOT,
        help=f"device tree root (default: {DEFAULT_DT_ROOT})",
    )
    parser.add_argument(
        "--base",
        type=_parse_int,
        default=None,
        help="override AXI-Lite register base address (e.g. 0x80020000)",
    )
    parser.add_argument(
        "--count",
        type=int,
        default=None,
        help=f"number of 32-bit registers (default: {DEFAULT_REG_COUNT})",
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
        bank, info = make_register_bank(
            base_override=args.base,
            dt_root=args.device_tree,
            count=args.count,
            simulate=args.simulate,
            use_uio=not args.devmem,
            uio_device=args.uio_dev,
        )
    except (RegisterError, ValueError) as exc:
        print(f"FAIL: {exc}", file=sys.stderr)
        return 1

    try:
        if info.node_path is not None:
            print(f"device tree node: {info.node_path}")
        print(
            f"base={format_hex(info.base)} count={bank.count} "
            f"backend={bank.backend_name} (reg0 magic={format_hex(MAGIC)})"
        )
        failures = selftest(bank, restore=not args.no_restore)
    except RegisterError as exc:
        print(f"FAIL: {exc}", file=sys.stderr)
        return 1
    finally:
        bank.close()

    if failures:
        for failure in failures:
            print(f"FAIL: {failure}", file=sys.stderr)
        print("RESULT: FAIL")
        return 1
    print(f"PASS: AXI-Lite register block verified ({bank.count} registers, including counter)")
    print("RESULT: PASS")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())

"""Lightweight module adapter for the reference my_module register block.

The shared DT/UIO/register implementation lives in
``mpsoc/ps/modules/common/python/mpsoc_module.py``. This file only binds the
module descriptor and exports the expected adapter API.
"""

from __future__ import annotations

import sys
from pathlib import Path

_COMMON_PYTHON = (
    Path(__file__).resolve().parents[3] / "common" / "python"
)
if _COMMON_PYTHON.is_dir() and str(_COMMON_PYTHON) not in sys.path:
    sys.path.insert(0, str(_COMMON_PYTHON))

import mpsoc_module as _common  # noqa: E402


def load_module_descriptor() -> dict:
    return _common.load_module_descriptor(
        Path(__file__).stem, search_from=Path(__file__)
    )


MODULE_DESCRIPTOR = load_module_descriptor()
SPEC = _common.ModuleSpec.from_descriptor(MODULE_DESCRIPTOR)
MODULE_NAME = SPEC.name
MODULE_VERSION = SPEC.version
DEFAULT_DT_ROOT = _common.DEFAULT_DT_ROOT
DEFAULT_UIO_SYSFS = _common.DEFAULT_UIO_SYSFS
DEFAULT_DEV_ROOT = _common.DEFAULT_DEV_ROOT
DEFAULT_REG_COUNT = SPEC.default_reg_count
MAGIC = SPEC.magic
COUNTER_INDEX = SPEC.counter_index
UIO_NAMES = SPEC.uio_names
COMPATIBLE_PREFIXES = SPEC.compatible_prefixes
NODE_NAME_PREFIXES = SPEC.node_name_prefixes
_REGISTERS = SPEC.registers

RegisterError = _common.RegisterError
DeviceTreeRegisterBlock = _common.DeviceTreeRegisterBlock
AxiLiteBackend = _common.AxiLiteBackend
DevMemBackend = _common.DevMemBackend
UioBackend = _common.UioBackend
UioDevice = _common.UioDevice
RegisterBank = _common.RegisterBank
format_hex = _common.format_hex
parse_register_value = _common.parse_register_value


class SimulatedBackend(_common.SimulatedBackend):
    def __init__(self, count: int = DEFAULT_REG_COUNT):
        super().__init__(SPEC, count)


def register_name(index: int) -> str:
    return SPEC.register_name(index)


def register_kind(index: int) -> str:
    return SPEC.register_kind(index)


def find_device_tree_node(dt_root: str = DEFAULT_DT_ROOT) -> Path | None:
    return _common.find_device_tree_node(dt_root, SPEC)


def discover_register_block(
    dt_root: str = DEFAULT_DT_ROOT,
    *,
    base_override: int | None = None,
    size_override: int | None = None,
    count: int | None = None,
) -> DeviceTreeRegisterBlock:
    return _common.discover_register_block(
        dt_root,
        SPEC,
        base_override=base_override,
        size_override=size_override,
        count=count,
    )


def find_uio_device(
    sysfs_root: str = DEFAULT_UIO_SYSFS,
    dev_root: str = DEFAULT_DEV_ROOT,
) -> UioDevice | None:
    return _common.find_uio_device(sysfs_root, dev_root, SPEC)


def make_register_bank(
    *,
    base_override: int | None = None,
    dt_root: str = DEFAULT_DT_ROOT,
    count: int | None = None,
    simulate: bool = False,
    use_uio: bool = True,
    uio_device: str | None = None,
    uio_sysfs: str = DEFAULT_UIO_SYSFS,
    dev_root: str = DEFAULT_DEV_ROOT,
) -> tuple[RegisterBank, DeviceTreeRegisterBlock]:
    return _common.make_register_bank(
        SPEC,
        base_override=base_override,
        dt_root=dt_root,
        count=count,
        simulate=simulate,
        use_uio=use_uio,
        uio_device=uio_device,
        uio_sysfs=uio_sysfs,
        dev_root=dev_root,
    )


def selftest(
    bank: RegisterBank,
    *,
    restore: bool = True,
    patterns: tuple[int, ...] = (0xA5A5A5A5, 0x5A5A5A5A, 0x00FF00FF, 0xFFFFFFFF),
) -> list[str]:
    return _common.selftest(bank, SPEC, restore=restore, patterns=patterns)


def selftest_counter(
    bank: RegisterBank,
    load_value: int = 0x10000000,
) -> list[str]:
    return _common.selftest_counter(bank, SPEC, load_value=load_value)

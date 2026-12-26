"""Shared Python runtime for MPSOC AXI4-Lite register modules.

Module libraries (for example ``my_module.py``) load their ``module.json``
contract, build a :class:`ModuleSpec`, and re-export thin wrappers around this
runtime. The shared implementation owns device-tree discovery, UIO/devmem
mapping, register banking, simulation, and selftest helpers.
"""

from __future__ import annotations

import json
import mmap
import os
import struct
from dataclasses import dataclass
from pathlib import Path
from typing import Protocol, Sequence

DEFAULT_DT_ROOT = "/proc/device-tree"
DEFAULT_UIO_SYSFS = "/sys/class/uio"
DEFAULT_DEV_ROOT = "/dev"
LEGACY_UIO_NAMES = ("mpsoc_axi_regs",)
LEGACY_NODE_NAME_PREFIXES = ("mpsoc_axi_regs",)
LEGACY_COMPATIBLE_PREFIXES = ("xlnx,mpsoc-axi-regs",)


def load_module_descriptor(
    module_name: str,
    *,
    search_from: str | os.PathLike[str] | None = None,
) -> dict:
    """Load ``contracts/<module>/module.json`` from source or installed paths."""
    script_path = Path(search_from).resolve() if search_from else Path(__file__).resolve()
    candidates = [
        Path(os.environ["MPSOC_MODULE_DESCRIPTOR"])
        if os.environ.get("MPSOC_MODULE_DESCRIPTOR")
        else None,
    ]
    for parent in script_path.parents:
        contract_candidate = parent / "contracts" / module_name / "module.json"
        if contract_candidate.is_file():
            candidates.append(contract_candidate)
            break
    for env_name in ("MPSOC_CONTRACTS_DIR", "MPSOC_MODULES_DIR"):
        if os.environ.get(env_name):
            candidates.append(Path(os.environ[env_name]) / module_name / "module.json")
    candidates.extend(
        [
            script_path.parents[2] / "module.json"
            if len(script_path.parents) > 2
            else None,
            script_path.with_name("module.json"),
            Path("/usr/share/mpsoc/modules") / module_name / "module.json",
        ]
    )
    for candidate in candidates:
        if candidate is not None and candidate.is_file():
            return json.loads(candidate.read_text())
    raise RuntimeError(f"module descriptor not found for {module_name}")


@dataclass(frozen=True)
class ModuleSpec:
    name: str
    version: str
    descriptor: dict
    registers: dict[int, dict]
    default_reg_count: int
    magic: int
    counter_index: int | None
    uio_names: tuple[str, ...]
    compatible_prefixes: tuple[str, ...]
    node_name_prefixes: tuple[str, ...]

    @classmethod
    def from_descriptor(cls, descriptor: dict) -> "ModuleSpec":
        interface = descriptor["interface"]
        registers = {reg["index"]: reg for reg in descriptor["registers"]}
        id_reg = next(
            (reg for reg in descriptor["registers"] if reg.get("kind") == "id"),
            None,
        )
        counter_reg = next(
            (reg for reg in descriptor["registers"] if reg.get("kind") == "counter"),
            None,
        )
        compatible_prefix = interface["compatible"].rsplit("-", 1)[0]
        uio_name = interface["uio_name"]
        return cls(
            name=str(descriptor["name"]),
            version=str(descriptor.get("version", "")),
            descriptor=descriptor,
            registers=registers,
            default_reg_count=int(interface["register_count"]),
            magic=int(id_reg.get("reset", "0"), 0) if id_reg else 0,
            counter_index=counter_reg["index"] if counter_reg else None,
            uio_names=(uio_name, *LEGACY_UIO_NAMES),
            compatible_prefixes=(compatible_prefix, *LEGACY_COMPATIBLE_PREFIXES),
            node_name_prefixes=(uio_name, *LEGACY_NODE_NAME_PREFIXES),
        )

    @classmethod
    def from_module_name(cls, module_name: str) -> "ModuleSpec":
        return cls.from_descriptor(load_module_descriptor(module_name))

    def register_name(self, index: int) -> str:
        reg = self.registers.get(index)
        if reg is not None:
            return reg["name"]
        return "ID" if index == 0 else f"REG{index}"

    def register_kind(self, index: int) -> str:
        reg = self.registers.get(index)
        if reg is not None:
            return reg["kind"]
        return "id" if index == 0 else "register"


class RegisterError(RuntimeError):
    """Raised when the AXI-Lite register block cannot be accessed."""


@dataclass(frozen=True)
class DeviceTreeRegisterBlock:
    base: int
    size: int
    count: int
    node_path: Path | None = None
    compatible: tuple[str, ...] = ()


class AxiLiteBackend(Protocol):
    def read(self, index: int) -> int: ...

    def write(self, index: int, value: int) -> None: ...

    def close(self) -> None: ...


def format_hex(value: int) -> str:
    return f"0x{value & 0xFFFFFFFF:08x}"


def parse_register_value(text: str | int) -> int:
    if isinstance(text, bool):
        raise ValueError("register value must be an integer")
    if isinstance(text, int):
        value = text
    elif isinstance(text, str):
        stripped = text.strip()
        if not stripped:
            raise ValueError("register value is empty")
        try:
            value = int(stripped, 0)
        except ValueError as exc:
            raise ValueError(f"invalid register value: {text!r}") from exc
    else:
        raise ValueError("register value must be an integer or string")
    if not 0 <= value <= 0xFFFFFFFF:
        raise ValueError(f"register value out of range: {value}")
    return value


def _read_cells(path: Path, default: int | None = None) -> int | None:
    try:
        raw = path.read_bytes()
    except OSError:
        return default
    if not raw:
        return default
    return int.from_bytes(raw, "big")


def _read_strings(path: Path) -> tuple[str, ...]:
    try:
        raw = path.read_bytes()
    except OSError:
        return ()
    return tuple(
        item.decode("ascii", errors="replace")
        for item in raw.rstrip(b"\x00").split(b"\x00")
        if item
    )


def _node_matches(node_dir: Path, name: str, spec: ModuleSpec) -> bool:
    node_name = name.split("@", 1)[0]
    if node_name in spec.node_name_prefixes:
        return True
    for compatible in _read_strings(node_dir / "compatible"):
        if any(compatible.startswith(prefix) for prefix in spec.compatible_prefixes):
            return True
    return False


def find_device_tree_node(
    dt_root: str | os.PathLike[str],
    spec: ModuleSpec,
) -> Path | None:
    root = Path(dt_root)
    if not root.is_dir():
        return None
    for dirpath, dirnames, _filenames in os.walk(root):
        dirnames.sort()
        for dirname in dirnames:
            candidate = Path(dirpath) / dirname
            if _node_matches(candidate, dirname, spec):
                return candidate
    return None


def _parse_reg_property(node_dir: Path) -> tuple[int, int]:
    try:
        raw = (node_dir / "reg").read_bytes()
    except OSError as exc:
        raise RegisterError(f"cannot read reg property on {node_dir}: {exc}") from exc
    if len(raw) == 0 or len(raw) % 4 != 0:
        raise RegisterError(f"malformed reg property on {node_dir}")
    cells = list(struct.unpack(f">{len(raw) // 4}I", raw))

    parent = node_dir.parent
    address_cells = _read_cells(parent / "#address-cells", 2) or 2
    size_cells = _read_cells(parent / "#size-cells", 2) or 2
    if len(cells) < address_cells + size_cells:
        raise RegisterError(
            f"malformed reg property on {node_dir}: {len(cells)} cells, "
            f"expected at least {address_cells + size_cells}"
        )

    base = 0
    for cell in cells[:address_cells]:
        base = (base << 32) | cell
    size = 0
    for cell in cells[address_cells:address_cells + size_cells]:
        size = (size << 32) | cell
    return base, size


def discover_register_block(
    dt_root: str | os.PathLike[str],
    spec: ModuleSpec,
    *,
    base_override: int | None = None,
    size_override: int | None = None,
    count: int | None = None,
) -> DeviceTreeRegisterBlock:
    if count is not None and count < 1:
        raise RegisterError("register count must be at least 1")

    node = find_device_tree_node(dt_root, spec)
    base = base_override
    size = size_override
    compatible: tuple[str, ...] = ()
    if node is not None:
        parsed_base, parsed_size = _parse_reg_property(node)
        if base is None:
            base = parsed_base
        if size is None:
            size = parsed_size
        compatible = _read_strings(node / "compatible")

    if base is None:
        raise RegisterError(
            f"{spec.name} not found in the device tree; pass --base "
            "or load a device tree/XSA containing the PL register block"
        )
    if size is None or size == 0:
        size = 0x1000

    if count is None:
        count = spec.default_reg_count
        if node is not None:
            prop = _read_cells(node / "xlnx,num-regs")
            if prop is not None and 1 <= prop <= 1024:
                count = prop

    return DeviceTreeRegisterBlock(
        base=base,
        size=size,
        count=count,
        node_path=node,
        compatible=compatible,
    )


@dataclass(frozen=True)
class UioDevice:
    name: str
    path: Path
    map_size: int | None = None


def _read_uio_map_size(entry: Path) -> int | None:
    try:
        text = (entry / "maps" / "map0" / "size").read_text().strip()
    except OSError:
        return None
    try:
        value = int(text, 0)
    except ValueError:
        return None
    return value if value > 0 else None


def find_uio_device(
    sysfs_root: str | os.PathLike[str],
    dev_root: str | os.PathLike[str],
    spec: ModuleSpec,
) -> UioDevice | None:
    root = Path(sysfs_root)
    if not root.is_dir():
        return None
    for entry in sorted(root.glob("uio*")):
        try:
            name = (entry / "name").read_text().strip()
        except OSError:
            continue
        if not any(
            name == prefix or name.startswith(prefix) for prefix in spec.uio_names
        ):
            continue
        dev_path = Path(dev_root) / entry.name
        if not dev_path.exists():
            continue
        return UioDevice(name=name, path=dev_path, map_size=_read_uio_map_size(entry))
    return None


class DevMemBackend:
    """mmap /dev/mem backend for accessing an AXI-Lite register block."""

    def __init__(self, base: int, size: int = 0x1000):
        self.name = "devmem"
        self.base = base
        self.size = size
        self._fd: int | None = None
        self._map: mmap.mmap | None = None

        page_size = os.sysconf("SC_PAGE_SIZE")
        if base % page_size != 0:
            raise RegisterError(f"register base 0x{base:x} is not page aligned")
        map_size = max(size, page_size)
        try:
            self._fd = os.open("/dev/mem", os.O_RDWR | os.O_SYNC)
            self._map = mmap.mmap(
                self._fd,
                map_size,
                flags=mmap.MAP_SHARED,
                prot=mmap.PROT_READ | mmap.PROT_WRITE,
                offset=base,
            )
        except OSError as exc:
            if self._fd is not None:
                os.close(self._fd)
                self._fd = None
            raise RegisterError(
                f"cannot map AXI-Lite registers at 0x{base:x} via /dev/mem: {exc}"
            ) from exc

    def _check_offset(self, index: int) -> int:
        offset = index * 4
        if offset < 0 or offset + 4 > self.size:
            raise RegisterError(f"register index {index} is out of range")
        return offset

    def read(self, index: int) -> int:
        assert self._map is not None
        offset = self._check_offset(index)
        return struct.unpack_from("<I", self._map, offset)[0]

    def write(self, index: int, value: int) -> None:
        assert self._map is not None
        offset = self._check_offset(index)
        struct.pack_into("<I", self._map, offset, value & 0xFFFFFFFF)

    def close(self) -> None:
        if self._map is not None:
            self._map.close()
            self._map = None
        if self._fd is not None:
            os.close(self._fd)
            self._fd = None

    def __enter__(self) -> "DevMemBackend":
        return self

    def __exit__(self, *_exc: object) -> None:
        self.close()


class UioBackend:
    """mmap a UIO device (/dev/uioN) map0 for register access."""

    def __init__(self, dev_path: str | os.PathLike[str], size: int = 0x1000):
        self.dev_path = Path(dev_path)
        self.name = f"uio:{self.dev_path}"
        self.size = size
        self._fd: int | None = None
        self._map: mmap.mmap | None = None

        page_size = os.sysconf("SC_PAGE_SIZE")
        map_size = max(size, page_size)
        try:
            self._fd = os.open(str(self.dev_path), os.O_RDWR | os.O_SYNC)
            self._map = mmap.mmap(
                self._fd,
                map_size,
                flags=mmap.MAP_SHARED,
                prot=mmap.PROT_READ | mmap.PROT_WRITE,
                offset=0,
            )
        except OSError as exc:
            if self._fd is not None:
                os.close(self._fd)
                self._fd = None
            raise RegisterError(
                f"cannot map UIO device {self.dev_path}: {exc}"
            ) from exc

    def _check_offset(self, index: int) -> int:
        offset = index * 4
        if offset < 0 or offset + 4 > self.size:
            raise RegisterError(f"register index {index} is out of range")
        return offset

    def read(self, index: int) -> int:
        assert self._map is not None
        offset = self._check_offset(index)
        return struct.unpack_from("<I", self._map, offset)[0]

    def write(self, index: int, value: int) -> None:
        assert self._map is not None
        offset = self._check_offset(index)
        struct.pack_into("<I", self._map, offset, value & 0xFFFFFFFF)

    def close(self) -> None:
        if self._map is not None:
            self._map.close()
            self._map = None
        if self._fd is not None:
            os.close(self._fd)
            self._fd = None

    def __enter__(self) -> "UioBackend":
        return self

    def __exit__(self, *_exc: object) -> None:
        self.close()


class SimulatedBackend:
    """In-memory register block for host-side testing and GUI demos."""

    def __init__(self, spec: ModuleSpec, count: int | None = None):
        count = count or spec.default_reg_count
        if count < 1:
            raise RegisterError("register count must be at least 1")
        self.spec = spec
        self.name = "simulated"
        self._regs = [0] * count
        self._regs[0] = spec.magic
        self._counter = 0

    def read(self, index: int) -> int:
        if not 0 <= index < len(self._regs):
            raise RegisterError(f"register index {index} is out of range")
        if self.spec.counter_index is not None and index == self.spec.counter_index:
            value = self._counter & 0xFFFFFFFF
            self._counter = (self._counter + 1) & 0xFFFFFFFF
            return value
        return self._regs[index]

    def write(self, index: int, value: int) -> None:
        if not 0 <= index < len(self._regs):
            raise RegisterError(f"register index {index} is out of range")
        if index == 0:
            return
        if self.spec.counter_index is not None and index == self.spec.counter_index:
            self._counter = value & 0xFFFFFFFF
            return
        self._regs[index] = value & 0xFFFFFFFF

    def close(self) -> None:
        return None

    def __enter__(self) -> "SimulatedBackend":
        return self

    def __exit__(self, *_exc: object) -> None:
        self.close()


class RegisterBank:
    def __init__(self, backend: AxiLiteBackend, base: int, count: int):
        if count < 1:
            raise RegisterError("register count must be at least 1")
        self.backend = backend
        self.base = base
        self.count = count
        self.backend_name = getattr(backend, "name", type(backend).__name__)

    def read(self, index: int) -> int:
        if not 0 <= index < self.count:
            raise RegisterError(f"register index {index} is out of range")
        return self.backend.read(index) & 0xFFFFFFFF

    def write(self, index: int, value: int) -> int:
        if not 0 <= index < self.count:
            raise RegisterError(f"register index {index} is out of range")
        if index == 0:
            raise RegisterError("register 0 is the read-only block identifier")
        value &= 0xFFFFFFFF
        self.backend.write(index, value)
        return self.read(index)

    def read_all(self) -> list[tuple[int, int, bool]]:
        result: list[tuple[int, int, bool]] = []
        for index in range(self.count):
            result.append((index, self.read(index), index != 0))
        return result

    def close(self) -> None:
        self.backend.close()


def make_register_bank(
    spec: ModuleSpec,
    *,
    base_override: int | None = None,
    dt_root: str | os.PathLike[str] = DEFAULT_DT_ROOT,
    count: int | None = None,
    simulate: bool = False,
    use_uio: bool = True,
    uio_device: str | os.PathLike[str] | None = None,
    uio_sysfs: str | os.PathLike[str] = DEFAULT_UIO_SYSFS,
    dev_root: str | os.PathLike[str] = DEFAULT_DEV_ROOT,
) -> tuple[RegisterBank, DeviceTreeRegisterBlock]:
    if simulate:
        count = count or spec.default_reg_count
        base = base_override if base_override is not None else 0x80020000
        info = DeviceTreeRegisterBlock(base=base, size=0x1000, count=count)
        return RegisterBank(SimulatedBackend(spec, count), base, count), info

    info = discover_register_block(
        dt_root, spec, base_override=base_override, count=count
    )
    if use_uio:
        uio: UioDevice | None = None
        if uio_device is not None:
            path = Path(uio_device)
            if not path.exists():
                raise RegisterError(f"UIO device not found: {path}")
            uio = UioDevice(name=path.name, path=path)
        else:
            uio = find_uio_device(uio_sysfs, dev_root, spec)
        if uio is not None:
            size = max(uio.map_size or 0, info.size)
            backend = UioBackend(uio.path, size)
            return RegisterBank(backend, info.base, info.count), info

    backend = DevMemBackend(info.base, info.size)
    return RegisterBank(backend, info.base, info.count), info


def selftest(
    bank: RegisterBank,
    spec: ModuleSpec,
    *,
    restore: bool = True,
    patterns: Sequence[int] = (0xA5A5A5A5, 0x5A5A5A5A, 0x00FF00FF, 0xFFFFFFFF),
) -> list[str]:
    """Write/read/verify writable registers; returns failure messages."""
    failures: list[str] = []
    magic = bank.read(0)
    if magic != spec.magic:
        failures.append(
            f"magic mismatch: read {format_hex(magic)}, expected {format_hex(spec.magic)}"
        )

    saved: dict[int, int] = {}
    for index in range(1, bank.count):
        if spec.counter_index is None or index != spec.counter_index:
            saved[index] = bank.read(index)
    counter_saved = (
        bank.read(spec.counter_index)
        if spec.counter_index is not None and bank.count > spec.counter_index
        else None
    )

    try:
        for index in range(1, bank.count):
            if spec.counter_index is not None and index == spec.counter_index:
                continue
            for base_pattern in patterns:
                expected = (base_pattern ^ (index * 0x01010101)) & 0xFFFFFFFF
                got = bank.write(index, expected)
                if got != expected:
                    failures.append(
                        f"reg[{index}]: wrote {format_hex(expected)}, read {format_hex(got)}"
                    )
                    break
        if spec.counter_index is not None and bank.count > spec.counter_index:
            failures.extend(selftest_counter(bank, spec))
    finally:
        if restore:
            for index, value in saved.items():
                try:
                    bank.write(index, value)
                except RegisterError as exc:
                    failures.append(f"restore reg[{index}] failed: {exc}")
            if spec.counter_index is not None and counter_saved is not None:
                try:
                    bank.write(spec.counter_index, counter_saved)
                except RegisterError as exc:
                    failures.append(f"restore counter failed: {exc}")
    return failures


def selftest_counter(
    bank: RegisterBank,
    spec: ModuleSpec,
    load_value: int = 0x10000000,
) -> list[str]:
    """Load the counter and verify it reads back near the load value and increments."""
    failures: list[str] = []
    if spec.counter_index is None:
        return failures
    bank.write(spec.counter_index, load_value)
    first = bank.read(spec.counter_index)
    second = bank.read(spec.counter_index)
    delta = (first - load_value) & 0xFFFFFFFF
    step = (second - first) & 0xFFFFFFFF
    if delta > 0x80000000:
        failures.append(
            f"counter: loaded {format_hex(load_value)}, read {format_hex(first)}"
        )
    if step == 0 or step > 0x80000000:
        failures.append(
            f"counter not incrementing: {format_hex(first)} -> {format_hex(second)}"
        )
    return failures


def build_module_adapter(descriptor: dict):
    """Build the standard adapter API for a module from its descriptor.

    Modules with custom Python behavior can still ship sw/python/<name>.py. For
    standard register modules the webserver/test CLI can use this adapter
    directly, with no module-specific Python file.
    """
    import types

    spec = ModuleSpec.from_descriptor(descriptor)
    adapter = types.ModuleType(spec.name)
    adapter.__doc__ = (
        f"Generic adapter for the {spec.name} AXI-Lite register block."
    )
    adapter.MODULE_DESCRIPTOR = descriptor
    adapter.SPEC = spec
    adapter.MODULE_NAME = spec.name
    adapter.MODULE_VERSION = spec.version
    adapter.DEFAULT_DT_ROOT = DEFAULT_DT_ROOT
    adapter.DEFAULT_UIO_SYSFS = DEFAULT_UIO_SYSFS
    adapter.DEFAULT_DEV_ROOT = DEFAULT_DEV_ROOT
    adapter.DEFAULT_REG_COUNT = spec.default_reg_count
    adapter.MAGIC = spec.magic
    adapter.COUNTER_INDEX = spec.counter_index
    adapter.UIO_NAMES = spec.uio_names
    adapter.COMPATIBLE_PREFIXES = spec.compatible_prefixes
    adapter.NODE_NAME_PREFIXES = spec.node_name_prefixes
    adapter._REGISTERS = spec.registers
    adapter.RegisterError = RegisterError
    adapter.DeviceTreeRegisterBlock = DeviceTreeRegisterBlock
    adapter.AxiLiteBackend = AxiLiteBackend
    adapter.DevMemBackend = DevMemBackend
    adapter.UioBackend = UioBackend
    adapter.UioDevice = UioDevice
    adapter.RegisterBank = RegisterBank
    adapter.format_hex = format_hex
    adapter.parse_register_value = parse_register_value
    adapter.register_name = spec.register_name
    adapter.register_kind = spec.register_kind

    class BoundSimulatedBackend(SimulatedBackend):
        def __init__(self, count: int | None = None):
            super().__init__(spec, count)

    BoundSimulatedBackend.__name__ = "SimulatedBackend"
    adapter.SimulatedBackend = BoundSimulatedBackend

    def load_module_descriptor() -> dict:
        return descriptor

    def find_device_tree_node(dt_root: str = DEFAULT_DT_ROOT):
        return find_device_tree_node_for_spec(dt_root, spec)

    def discover_register_block(
        dt_root: str = DEFAULT_DT_ROOT,
        *,
        base_override: int | None = None,
        size_override: int | None = None,
        count: int | None = None,
    ):
        return discover_register_block_for_spec(
            dt_root,
            spec,
            base_override=base_override,
            size_override=size_override,
            count=count,
        )

    def find_uio_device(
        sysfs_root: str = DEFAULT_UIO_SYSFS,
        dev_root: str = DEFAULT_DEV_ROOT,
    ):
        return find_uio_device_for_spec(sysfs_root, dev_root, spec)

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
    ):
        return make_register_bank_for_spec(
            spec,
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
        patterns: tuple[int, ...] = (
            0xA5A5A5A5,
            0x5A5A5A5A,
            0x00FF00FF,
            0xFFFFFFFF,
        ),
    ) -> list[str]:
        return selftest_for_spec(bank, spec, restore=restore, patterns=patterns)

    def selftest_counter(
        bank: RegisterBank,
        load_value: int = 0x10000000,
    ) -> list[str]:
        return selftest_counter_for_spec(bank, spec, load_value=load_value)

    adapter.load_module_descriptor = load_module_descriptor
    adapter.find_device_tree_node = find_device_tree_node
    adapter.discover_register_block = discover_register_block
    adapter.find_uio_device = find_uio_device
    adapter.make_register_bank = make_register_bank
    adapter.selftest = selftest
    adapter.selftest_counter = selftest_counter
    return adapter


# Internal aliases used by build_module_adapter to avoid closure/name clashes.
find_device_tree_node_for_spec = find_device_tree_node
discover_register_block_for_spec = discover_register_block
find_uio_device_for_spec = find_uio_device
make_register_bank_for_spec = make_register_bank
selftest_for_spec = selftest
selftest_counter_for_spec = selftest_counter

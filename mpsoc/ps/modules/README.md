# Creating a new module (using `my_module` as the reference)

A module name is the shared key across the split PL/PS tree:

```text
mpsoc/
  contracts/<name>/                 # cross PL/PS contract (module.json + generated .dtso)
    module.json
    <name>.dtso
    README.md
  pl/modules/<name>/                # PL side (optional)
    README.md
    rtl/<name>.vhd
    sim/tb_<name>.vhd
    sim/run_ghdl.sh
  ps/modules/<name>/                # PS side (optional)
    README.md
    sw/python/<name>.py             # thin adapter over ps/modules/common/python/mpsoc_module.py
    sw/cpp/include/<name>.hpp       # thin adapter over ps/modules/common/cpp/mpsoc_module.hpp
    sw/cpp/<name>.cpp
    sw/apps/<name>_cli.cpp          # thin app over ps/modules/common/apps/module_cli.cpp
    sw/tests/test_<name>.py         # thin test over ps/modules/common/tests/module_test_cli.py
    sw/web/                         # optional module-owned webserver pages/assets
    scripts/<name>.sh               # optional host helper
```

## What each file is for and how it fits together

### Contract: `mpsoc/contracts/<name>/`

| File | Purpose | Consumed / used by |
| --- | --- | --- |
| `module.json` | Single source of truth for the module's logical interface: `name`, `version`, `owner`, `description`, `interface` (compatible, UIO name, register count), `registers` (index/offset/access/kind/reset), and optional `ui` metadata. | `module_meta.py` validation/rendering; Python `ModuleSpec`; webserver `module_registry.py` + `mpsoc_webserver.py`; `systems.sh` version requirements; human/tool metadata. |
| `<name>.dtso` | Generated device-tree overlay containing the node name/address, `compatible`, `reg`, `xlnx,num-regs`, and `linux,uio-name`. Generated from `module.json` + board base/size by `module_meta.py render-dt`; never hand-edit. | `device-tree.bbappend` compiles it to `<name>.dtbo` and overlays it into the board DTB; Linux exposes `/proc/device-tree/.../<name>@...`, binds `uio_pdrv_genirq`, and creates `/dev/uioN` + `/sys/class/uio/uioN/name`. |
| `README.md` | Human-readable module contract, register map, addressing/interface notes, and links to the PL/PS sides and shared infrastructure. | Checked as a required contract file by `module_meta.py`; read by developers and reviewers. |

### PL side: `mpsoc/pl/modules/<name>/`

| File | Purpose | Consumed / used by |
| --- | --- | --- |
| `README.md` | PL-side overview: RTL behavior, register/counter details, simulation instructions. | Developers; linked from the contract README. |
| `rtl/<name>.vhd` | Reusable AXI4-Lite slave implementation. VHDL constants `NUM_REGS`, `REG_COUNTER_INDEX`, `REG_MAGIC`, and `FREQ_HZ` must agree with `contracts/<name>/module.json` and the board clock. | `module_meta.py validate` checks constants; `syn_par.tcl` adds the file to Vivado sources and creates a `<name>_0` block-design instance; the generated bitstream exposes the registers on AXI-Lite. |
| `sim/tb_<name>.vhd` | GHDL testbench exercising magic ID, read/write/readback, byte strobes, read-only register behavior, counter load/increment, and out-of-range reads. | `sim/run_ghdl.sh`; `module_test <name>`; `ci <target>`. |
| `sim/run_ghdl.sh` | Builds/runs the testbench with GHDL (optional `--wave` VCD). | `module_test <name>`, `ci <target>`. |
| `sim/README.md` | Simulation notes (how to run, what is checked). | Developers. |

### PS side: `mpsoc/ps/modules/<name>/`

| File | Purpose | Consumed / used by |
| --- | --- | --- |
| `README.md` | PS-side overview: adapters, libraries, tests, app, web UI, host helper, and shared-common links. | Developers. |
| `sw/python/<name>.py` (optional) | Custom Python adapter, only needed when a module has behavior beyond the standard register block. For standard modules the webserver/test CLI build the adapter directly from `contracts/<name>/module.json` via `mpsoc_module.build_module_adapter()`; no module Python file is required. If present, it is loaded by module name and must expose the standard adapter API (`MODULE_NAME`, `DEFAULT_REG_COUNT`, `MAGIC`, `COUNTER_INDEX`, `register_name/kind`, DT/UIO discovery, `make_register_bank`, `selftest`, etc.) by delegating to `ps/modules/common/python/mpsoc_module.py`. | Webserver `mpsoc_webserver.py` (custom adapter if present, otherwise generic adapter); `module_test_cli.py`; Python consumers. |
| `sw/cpp/include/<name>.hpp` | Thin C++ public header: includes `mpsoc_module.hpp` and generated `<name>_contract.hpp`, then declares `module_config()` and wrapper types/functions (`RegisterBlock`, `AxiLiteMap`, DT/UIO discovery, selftest). | Module app (`<name>_cli.cpp`), system apps that include `<name>.hpp`, and module tests/builds. |
| `sw/cpp/include/<name>_contract.hpp` | Generated from `contracts/<name>/module.json` by `module_meta.py render-cpp` (also regenerated during `module_test`/Yocto builds). Contains module constants (`kName`, prefixes, `kDefaultRegCount`, `kRegMagic`, `kHasCounter`, `kCounterIndex`); never edit by hand. | Included by `<name>.hpp`; consumed by `<name>.cpp` `ModuleConfig`; validated against `module.json` by `module_meta.py`. |
| `sw/cpp/<name>.cpp` | Thin C++ adapter: defines one `mpsoc::ModuleConfig` from the generated contract constants/prefix arrays and forwards to shared `mpsoc_module.cpp`. No manual constants to keep in sync. | Compiled with the module app and system apps; `module_test`/`ci` compile checks; generic `mpsoc-module-apps` recipe. |
| `sw/apps/<name>_cli.cpp` | Thin demo CLI; parses no options itself, only calls `mpsoc::module_cli::run(argc, argv, mpsoc::<name>::module_config(), "<name>")`. | Installed as `/usr/bin/<name>` by the module recipe; run from the host with `module <name> <target> [args]` or `<name>` on the board. |
| `sw/tests/test_<name>.py` (optional) | Thin register test CLI; loads a custom adapter or uses `load_generic_adapter()` and calls common `run_module_test_cli`. Supports `--simulate` host testing and hardware/UIO/devmem options. | `module_test <name>` runs any `sw/tests/test_*.py` with `--simulate`; generic `mpsoc-modules` package installs it and `/usr/bin/test-<name>` on target. |
| `sw/web/app.js` | Optional module-owned UI behavior. Registers `init`, `onRefresh`, and `onWrite` hooks with `window.MpsocUI`; uses shared API helpers (`ctx.refresh()`, `ctx.writeRegister()`, `ctx.parseValue()`, `ctx.apiFetch()`). | `mpsoc_webserver.py` injects the script into `/modules/<name>/`; generic shell calls module hooks on refresh/write. |
| `sw/web/style.css` | Optional module-owned CSS (can use shared CSS variables/classes such as `--accent`, `.panel`, `.info-grid`, `.btn`). | Injected as `/modules/<name>/ui/style.css` by the webserver when declared in `module.json` `ui.styles`. |
| `sw/web/pages/<id>.html` | Optional module-owned page/section fragment. Referenced from `module.json` `ui.pages[].fragment`; injected into a `data-module-page="<id>"` section of the shared module page shell. | `mpsoc_webserver.py` renders it into `/modules/<name>/`; shared `app.js` handles tab switching. |
| `scripts/<name>.sh` | Optional host SSH helper defining `mpsoc_<name>_run`; normally a one-liner calling `mpsoc_module_ssh_run <name> "<label>" "$@"` from `ps/modules/common/scripts/module_helpers.sh`. | `modules.sh` sources it for enabled modules; `main.sh` exposes `module <name> <target> [args]` (and optional explicit wrapper). |

### Shared PS infrastructure: `mpsoc/ps/modules/common/`

Module directories contain module-specific contracts/adapters only; the reusable
plumbing lives here:

| Path | Purpose | How modules use it |
| --- | --- | --- |
| `python/mpsoc_module.py` | Python runtime: `load_module_descriptor`, `ModuleSpec` (register map, magic, counter index, compatible/node/UIO prefixes), device-tree node/reg discovery, `UioBackend`/`DevMemBackend`/`SimulatedBackend`, `RegisterBank`, `make_register_bank`, `selftest`, `selftest_counter`, hex/value parsing. | `<name>.py` imports it, creates `ModuleSpec.from_descriptor(...)`, and exposes wrappers bound to that spec. |
| `cpp/include/mpsoc_module.hpp`, `cpp/mpsoc_module.cpp` | C++ runtime: `ModuleConfig`, `RegisterBlock`, device-tree discovery, UIO device scan, `AxiLiteMap` (UIO/devmem mmap/read/write), `selftest_register_block`, `parse_u64`. | `<name>.hpp/.cpp` define one `ModuleConfig` and forward to these functions; module/system apps link `mpsoc_module.cpp`. |
| `apps/include/module_cli.hpp`, `apps/module_cli.cpp` | Generic module CLI (`--device-tree`, `--base`, `--load`, `--iterations`, `--delay-ms`, `--devmem`, `--help`), magic check, counter load/read loop, PASS/FAIL output. | `<name>_cli.cpp` calls `mpsoc::module_cli::run(...)` with the module config/name. |
| `tests/module_test_cli.py` | Generic register test CLI (`--base`, `--count`, `--device-tree`, `--uio-dev`, `--devmem`, `--simulate`); reports node/base/backend/magic and runs selftest. | `test_<name>.py` calls `run_module_test_cli(adapter)`. |
| `scripts/module_helpers.sh` | Generic SSH execution helper `mpsoc_module_ssh_run <module> <label> <target> [args]`; sourced before module scripts. | Module host scripts are one-liners; `module <name>` dispatch uses it. |
| `web/README.md` | Documentation for the module-owned UI contract and shared `MpsocUI` hooks. | Referenced when adding `sw/web/` pages/assets. |
| `README.md` | Overview of shared infrastructure and how thin module adapters fit over it. | Developers creating new modules. |

### End-to-end flow

1. **Contract** (`contracts/<name>/module.json`) drives:
   - generated DT overlay (`<name>.dtso` -> board DTB -> `/proc/device-tree` + UIO),
   - Python `ModuleSpec` and webserver adapter/UI metadata,
   - C++ adapter constants/config (validated by `module_meta.py`),
   - system composition/version checks.
2. **PL build** (`build_pl` -> `syn_par.tcl`): reads `MPSOC_MODULES`, finds
   `pl/modules/<name>/rtl/<name>.vhd`, creates/connects the AXI-Lite instance,
   assigns its address slot, and embeds the bitstream in the XSA/boot image.
3. **PS build** (`build_ps` -> Yocto): `device-tree.bbappend` compiles enabled
   contract overlays into the DTB; thin recipes package the CLI app, Python
   adapter/tests, contract `module.json`, and module `sw/web/` assets; system
   `IMAGE_INSTALL` includes the packages from `system.conf`.
4. **Runtime**: Linux binds the generic-UIO node (`/dev/uioN`); the CLI app
   uses the C++ shared runtime (UIO with `/dev/mem` fallback); the webserver
   discovers contracts, imports `<name>.py`, builds a `RegisterBank` over the
   shared Python runtime, and serves `/modules/<name>/` plus
   `/api/modules/<name>/...`. Module `sw/web/` scripts/styles/fragments are
   injected/served for that page.
5. **Tests/CI**: `module_test <name>` validates metadata, runs GHDL/PL sim (if
   present), runs the Python test through the shared test CLI, and compiles the
   module + shared C++ libraries/apps. `validate <target>` checks contracts,
   system composition, and board leakage; `ci <target>` runs all host checks.

Only create the side(s) the module needs:

- **PL+PS module**: `pl/modules/<name>/`, `ps/modules/<name>/`, `contracts/<name>/`
- **PL-only accelerator**: `pl/modules/<name>/` + `contracts/<name>/`
- **PS-only component/service**: `ps/modules/<name>/` only

Use `my_module` as the copy/modify template. Keep shared plumbing in
`mpsoc/ps/modules/common/`; do not copy `mpsoc_module.py`, `mpsoc_module.cpp`,
`module_cli.cpp`, or `module_test_cli.py` into the new module.

---

## 1. Pick a name and create the contract

Choose a lowercase module name, for example `demo_module`.

Create `mpsoc/contracts/<name>/module.json` by modifying
`mpsoc/contracts/my_module/module.json`:

- `name`: must match the directory name, Python file/module name, and C++
  adapter/config name (`<name>`).
- `version`, `owner`, `description`: update for the new module.
- `interface`:
  - `compatible`: design-specific compatible string (for example
    `xlnx,<name>-1.0`); the generic compatible stays `generic-uio`.
  - `uio_name`: Linux UIO name; keep it equal to the node-name prefix.
  - `register_count`: must equal `len(registers)`.
- `registers`: copy/update the register map. Register `0` is conventionally the
  read-only magic/ID register; special registers use `kind` (`id`, `counter`,
  `register`). `module_meta.py` checks indices/offsets.
- `ui` (optional): module-owned webserver metadata; see step 5.

Create `mpsoc/contracts/<name>/README.md` with the register map and interface
notes. Then generate the DT overlay:

```bash
python3 mpsoc/ps/common/scripts/module_meta.py render-dt <name> \
  --base 0x80020000 --size 0x10000 \
  --output mpsoc/contracts/<name>/<name>.dtso
```

Physical base/size/clock belong in the board profile (`MPSOC_AXI_LITE_BASE`,
`MPSOC_AXI_LITE_SIZE`, `MPSOC_PL_CLOCK_HZ`) and PL address map, not in the
descriptor.

If the module is PL-backed, add the VHDL constants to match the descriptor:
`NUM_REGS`, `REG_COUNTER_INDEX` (if a counter exists), `REG_MAGIC`, and the
`FREQ_HZ` generic/attribute matching the board PL clock.

---

## 2. PL side (if the module has RTL)

Copy `mpsoc/pl/modules/my_module/` to `mpsoc/pl/modules/<name>/` and rename:

- `rtl/my_module.vhd` -> `rtl/<name>.vhd` (rename VHDL entity/architecture and
  register offsets/behavior as needed).
- `sim/tb_my_module.vhd` -> `sim/tb_<name>.vhd`; update the testbench entity
  reference and expected magic/counter behavior.
- `sim/run_ghdl.sh` -> point at the renamed testbench files.
- `README.md` -> describe the new PL block.

No per-module edits should be needed in the board `syn_par.tcl`: it reads
`MPSOC_MODULES`, discovers `pl/modules/<name>/rtl/<name>.vhd`, creates the
`<name>_0` block-design instance, connects it to the AXI-Lite smartconnect, and
assigns an address slot starting at `MPSOC_AXI_LITE_BASE`.

Run the local simulation before moving on:

```bash
cd mpsoc/pl/modules/<name>/sim
./run_ghdl.sh          # add --wave for VCD
```

---

## 3. PS Python adapter (optional)

For standard register modules, **no Python file is required**: the webserver and
test CLI build an adapter directly from `contracts/<name>/module.json` using
`mpsoc_module.build_module_adapter()`. Only create
`mpsoc/ps/modules/<name>/sw/python/<name>.py` if the module has custom Python
behavior or custom adapter functions. If present, the file stem must equal the
module name and it is loaded instead of the generic adapter.

Pattern when a custom adapter is needed (see
`mpsoc/ps/modules/my_module/sw/python/my_module.py`):

```python
"""Lightweight module adapter for the <name> register block."""
from __future__ import annotations
import sys
from pathlib import Path

_COMMON_PYTHON = Path(__file__).resolve().parents[3] / "common" / "python"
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
# Re-export the shared types/functions and bind wrappers to SPEC exactly like
# mpsoc/ps/modules/my_module/sw/python/my_module.py.
```

Copy the small wrapper functions from `my_module.py`:
`register_name`, `register_kind`, `find_device_tree_node`,
`discover_register_block`, `find_uio_device`, `make_register_bank`, `selftest`,
`selftest_counter`, plus the `SimulatedBackend` binding. Do not reimplement
device-tree parsing, UIO/devmem mapping, or register banking.

The adapter API is consumed by:
- `mpsoc_webserver.py` (custom adapter if present, otherwise generic adapter;
  calls `make_register_bank`, `RegisterBank`, `COUNTER_INDEX`, `MAGIC`,
  `register_name`, `register_kind`, `format_hex`, `parse_register_value`)
- `mpsoc/ps/modules/common/tests/module_test_cli.py`
- system apps that import the Python library.

---

## 4. PS C++ adapter and thin CLI app

### C++ library

Copy the thin adapter pattern from
`mpsoc/ps/modules/my_module/sw/cpp/` into
`mpsoc/ps/modules/<name>/sw/cpp/`.

Do **not** manually define register-count/magic/prefix constants. Generate the
module contract header from `module.json`:

```bash
python3 mpsoc/ps/common/scripts/module_meta.py render-cpp <name> \
  --output mpsoc/ps/modules/<name>/sw/cpp/include/<name>_contract.hpp
```

The generated header provides `kName`, `kNodeNamePrefixes`,
`kCompatiblePrefixes`, `kUioNames`, their counts, `kDefaultRegCount`,
`kRegMagic`, `kHasCounter`, and `kCounterIndex`. `module_test` and the generic
Yocto app recipe also regenerate it during their build.

- `include/<name>.hpp`: include `mpsoc_module.hpp` and
  `<name>_contract.hpp`; expose `module_config()` and thin wrappers for
  `RegisterBlock`, `AxiLiteMap`, discovery/UIO/selftest matching
  `my_module.hpp`.
- `<name>.cpp`: define one `mpsoc::ModuleConfig` using the generated constants
  and arrays, then forward wrappers to `mpsoc::` functions in
  `mpsoc_module.cpp`. No constants are duplicated in the module source.

The shared runtime supplies device-tree discovery, UIO/devmem mmap,
`AxiLiteMap`, and `selftest_register_block`.

### Thin demo app

Replace the body of `mpsoc/ps/modules/<name>/sw/apps/<name>_cli.cpp` with the
generic call:

```cpp
#include "module_cli.hpp"
#include "<name>.hpp"

int main(int argc, char** argv)
{
    return mpsoc::module_cli::run(argc, argv,
                                  mpsoc::<name>::module_config(),
                                  "<name>");
}
```

`module_cli.cpp` provides `--device-tree`, `--base`, `--load`, `--iterations`,
`--delay-ms`, `--devmem`, and `--help`.

---

## 5. Module-owned web page/section (optional)

The shared webserver shell provides the module list (`/modules/`), navigation,
connection status, and the generic register table. A module controls its own
additional pages/sections through `ui` metadata in
`mpsoc/contracts/<name>/module.json` and files under
`mpsoc/ps/modules/<name>/sw/web/`.

Copy the `my_module` pattern:

```text
mpsoc/ps/modules/<name>/sw/web/
  app.js
  style.css
  pages/<page-id>.html
```

Example `module.json` addition:

```json
"ui": {
  "title": "<name> Registers",
  "styles": ["style.css"],
  "scripts": ["app.js"],
  "pages": [
    {
      "id": "dashboard",
      "title": "Dashboard",
      "fragment": "pages/dashboard.html"
    }
  ],
  "default_page": "registers"
}
```

- The server renders `/modules/<name>/` using the shared shell, injects the
  declared fragments into `data-module-page="<id>"` sections, serves module
  assets at `/modules/<name>/ui/<path>`, and exposes generic APIs at
  `/api/modules/<name>/info`, `/api/modules/<name>/registers`, and
  `POST /api/modules/<name>/registers/<index>`.
- Module `app.js` registers hooks against the shared `window.MpsocUI` context:

```javascript
"use strict";
(function () {
  window.MpsocUI.register({
    init(ctx) {
      // bind module-owned buttons/inputs; ctx provides module/apiBase/parseValue/
      // refresh()/writeRegister()/apiFetch()/setMessage()/setStatus()
    },
    onRefresh(ctx, payload) {
      // payload.registers contains the latest register values/metadata
    },
    onWrite(ctx, reg, payload) {
      // react to successful register writes
    },
  });
})();
```

- Module CSS can use the shared variables/classes (`--accent`, `.panel`,
  `.info-grid`, `.btn`, etc.) or add its own styles.
- If no `ui` metadata is provided, the module still gets the generic register
  page automatically; UI is optional.

Remember to update Yocto packaging (step 8) so `module.json` and `sw/web/`
reach `/usr/share/mpsoc/modules/<name>/` on the target.

---

## 6. Thin tests and host helper

### Python test

If the module has a custom Python adapter, create
`mpsoc/ps/modules/<name>/sw/tests/test_<name>.py` as a thin wrapper over the
common CLI, copying the path setup from
`mpsoc/ps/modules/my_module/sw/tests/test_my_module.py`:

For a standard module with no custom Python adapter, skip the `import <name>`
line and use the generic adapter helper instead:

```python
#!/usr/bin/env python3
"""Write/read/verify the <name> AXI-Lite registers."""
from __future__ import annotations
import sys
from pathlib import Path

_THIS_DIR = Path(__file__).resolve().parent
_MODULE_PYTHON = _THIS_DIR.parents[0] / "python"
_COMMON_TESTS = _THIS_DIR.parents[2] / "common" / "tests"
for _path in (_MODULE_PYTHON, _COMMON_TESTS):
    if _path.is_dir() and str(_path) not in sys.path:
        sys.path.insert(0, str(_path))

import <name>  # noqa: E402
from module_test_cli import run_module_test_cli  # noqa: E402

def main(argv: list[str] | None = None) -> int:
    return run_module_test_cli(<name>, argv)

if __name__ == "__main__":
    raise SystemExit(main())
```

Generic (no custom adapter) variant:

```python
from module_test_cli import load_generic_adapter, run_module_test_cli

def main(argv: list[str] | None = None) -> int:
    adapter = load_generic_adapter("<name>", search_from=__file__)
    return run_module_test_cli(adapter, argv)
```

### Host helper (optional)

Create `mpsoc/ps/modules/<name>/scripts/<name>.sh`:

```bash
mpsoc_<name>_run() {
  mpsoc_module_ssh_run <name> "<name> demo" "$@"
}
```

`modules.sh` sources `ps/modules/common/scripts/*.sh` and then each enabled
module's `scripts/*.sh`. The generic dispatcher also supports
`module <name> <target> [args]`; `my_module` keeps its explicit
`mpsoc_my_module_run` wrapper for compatibility.

---

## 7. Add the module to the system composition

Edit the selected system, for example
`mpsoc/systems/mpsoc_demo/system.conf`:

```bash
MPSOC_SYSTEM_MODULES="${MPSOC_SYSTEM_MODULES:-my_module <name>}"
MPSOC_SYSTEM_MODULE_REQUIREMENTS="${MPSOC_SYSTEM_MODULE_REQUIREMENTS:-my_module>=1.0 <name>>=1.0}"
MPSOC_SYSTEM_DT_OVERLAYS="${MPSOC_SYSTEM_DT_OVERLAYS:-my_module/my_module.dtso <name>/<name>.dtso}"
MPSOC_SYSTEM_PACKAGES="${MPSOC_SYSTEM_PACKAGES:-mpsoc-hello mpsoc-module-apps mpsoc-modules mpsoc-webserver}"
MPSOC_SYSTEM_TEST_COMMANDS="${MPSOC_SYSTEM_TEST_COMMANDS:-hello my_module <name>}"
```

Only include packages/overlays/test commands that actually exist for the new
module. `system.conf` drives `MPSOC_MODULES`, which in turn drives:

- PL RTL discovery and generic AXI-Lite block-design instances
- DT overlay compilation and bundling by `device-tree.bbappend`
- host script loading
- system validation and tests.

For multiple PL modules, check the assigned base addresses:
`syn_par.tcl` assigns sequential 64 KiB slots starting at
`MPSOC_AXI_LITE_BASE`; regenerate each module's `.dtso` with the base matching
the PL address map.

---

## 8. Yocto packaging (convention-based, no per-module recipe)

Standard modules need **no per-module recipe**:

- `mpsoc-modules` (in `meta-mpsoc/recipes-apps/mpsoc-modules_1.0.bb`)
  packages for every module in `MPSOC_SYSTEM_MODULES`:
  - `contracts/<name>/module.json` -> `/usr/share/mpsoc/modules/<name>/module.json`
  - optional `sw/python/*.py` -> `/usr/lib/mpsoc-python/`
  - optional `sw/tests/test_<name>.py` -> `/usr/lib/mpsoc-python/test_<name>.py`
    plus `/usr/bin/test-<name>`
  - optional `sw/web/*` -> `/usr/share/mpsoc/modules/<name>/web/`
  - shared Python runtime `common/python/mpsoc_module.py` and
    `common/tests/module_test_cli.py`
- `mpsoc-module-apps` (in
  `meta-mpsoc/recipes-apps/mpsoc-module-apps_1.0.bb`) builds one CLI app for
  every enabled module that has `sw/cpp/<name>.cpp` +
  `sw/apps/<name>_cli.cpp`, regenerates `<name>_contract.hpp` from the contract,
  links the shared C++/CLI runtime, and installs `/usr/bin/<name>`.
- `mpsoc-webserver` installs the generic webserver shell/registry/service and
  `RDEPENDS` on `mpsoc-modules`.

Add `mpsoc-module-apps` and `mpsoc-modules` to `MPSOC_SYSTEM_PACKAGES` in
`system.conf` (already in step 7). A module with nonstandard packaging (for
example a kernel module or extra native library) still gets its own thin recipe;
standard register modules do not.

Module source layouts remain the source of truth; packaging discovers files by
convention from `MPSOC_SYSTEM_MODULES`.

---

## 9. Validate and test

Host checks, in order:

```bash
source setupProj.sh

# 1. Contract + module SW/PL checks
python3 mpsoc/ps/common/scripts/module_meta.py validate <name> \
  --base 0x80020000 --size 0x10000 --clock-hz 99999000
module_test <name>

# 2. System composition + board leakage + CI
validate kr260
ci kr260
```

Then build and test on hardware:

```bash
build_pl kr260
build_ps kr260                  # or build_yocto_project / build_all
# after booting the new image/DTB/bitstream:
module <name> kr260 --help
test-<name>
webserver kr260 --open         # if the module has a webserver adapter/UI
```

For `my_module`, `module <name>` runs `/usr/bin/my_module`, `test-my-module`
runs the shared register test, and `/modules/my_module/` exposes the shared
register table plus the module-owned Counter page.

---

## Minimal checklist

- [ ] Contract: `contracts/<name>/module.json`, generated `<name>.dtso`,
      `README.md`
- [ ] PL: `pl/modules/<name>/rtl/<name>.vhd`, `sim/` (if PL-backed)
- [ ] PS Python: optional `ps/modules/<name>/sw/python/<name>.py` custom
      adapter (generic adapter is automatic from `module.json`)
- [ ] PS C++: `sw/cpp/include/<name>.hpp`, `sw/cpp/<name>.cpp` thin
      `ModuleConfig` adapter + generated `include/<name>_contract.hpp`
- [ ] PS app: `sw/apps/<name>_cli.cpp` calling `mpsoc::module_cli::run`
- [ ] PS test: `sw/tests/test_<name>.py` calling `run_module_test_cli`
- [ ] Web: optional `sw/web/` + `ui` metadata in `module.json`
- [ ] Host helper: optional `scripts/<name>.sh`
- [ ] System: add module/overlay/package/test entries to `system.conf`
- [ ] Yocto: generic `mpsoc-module-apps`/`mpsoc-modules` packages cover the
      standard module; add a thin recipe only for nonstandard SW
- [ ] Validate: `module_test <name>`, `validate kr260`, `ci kr260`

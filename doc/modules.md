# Modules

* A module name is the shared key across split PL/PS source trees and a shared
  PL/PS contract directory.
* `my_module` is the reference example.
* PL-only accelerators and PS-only components/services (for example the
  webserver and DMA helper) are supported without forcing a fake hardware side.

```text
mpsoc/
  contracts/my_module/
    module.json                          # register/interface/UI contract (single source of truth)
    my_module.dtso                       # generated from module.json + board base/size
    README.md                            # cross-boundary module contract/overview
  pl/modules/my_module/
    README.md                            # PL-side overview
    rtl/my_module.vhd                    # VHDL AXI4-Lite block
    sim/tb_my_module.vhd                 # GHDL testbench
    sim/run_ghdl.sh
    sim/README.md
  ps/modules/my_module/
    README.md                            # PS-side overview
    sw/python/my_module.py               # reusable Python library (reads module.json)
    sw/cpp/include/my_module.hpp         # reusable C++ adapter API
    sw/cpp/include/my_module_contract.hpp # generated C++ constants/prefixes
    sw/cpp/my_module.cpp                 # thin ModuleConfig adapter
    sw/tests/test_my_module.py           # unit test
    sw/apps/my_module_cli.cpp            # thin demo app using library
    sw/web/                              # optional module-owned webserver pages/assets
    scripts/my_module.sh                 # host helper
  ps/modules/webserver/                  # PS-only service module
  ps/modules/mpsoc-dma/                  # PS-only kernel helper module
  ps/modules/common/                     # shared PS module infrastructure
    apps/ cpp/ python/ tests/ web/ scripts/
```

The split follows the rest of the repo (`mpsoc/pl/...` and `mpsoc/ps/...`). The
PL and PS sides of a module share the same name; create only the side(s) a
module needs. `contracts/<name>/` describes the PL/PS interface when the module
crosses that boundary.

## Systems and modules

A system composes modules into an application:

```text
mpsoc/systems/mpsoc_demo/
  README.md
  system.conf                # explicit module/overlay/package composition
  sw/app/mpsoc-hello.cpp     # integration self-test app
```

Targets select a system via `MPSOC_SYSTEM` in their profile (KR260 selects
`mpsoc_demo`). `system.conf` sets module composition (`MPSOC_SYSTEM_MODULES`,
`MPSOC_SYSTEM_MODULE_REQUIREMENTS`), DT overlays (`MPSOC_SYSTEM_DT_OVERLAYS`),
Yocto packages (`MPSOC_SYSTEM_PACKAGES`, rendered into `IMAGE_INSTALL`), and
on-board test commands (`MPSOC_SYSTEM_TEST_COMMANDS`). It also carries
`MPSOC_SYSTEM_OWNER`. `MPSOC_SYSTEM_MODULES` defaults `MPSOC_MODULES`; modules
can still be explicitly overridden with `MPSOC_MODULES`.

## Enabling a module

Modules are enabled by the selected system's `system.conf`, or explicitly via
`MPSOC_MODULES`:

```bash
MPSOC_SYSTEM_MODULES="${MPSOC_SYSTEM_MODULES:-my_module}"
```

`mpsoc/ps/common/scripts/modules.sh` provides path helpers
(`mpsoc_pl_modules_dir`, `mpsoc_ps_modules_dir`, `mpsoc_contracts_dir`,
`mpsoc_pl_module_dir`, `mpsoc_ps_module_dir`, `mpsoc_contract_dir`,
`mpsoc_list_modules`, `mpsoc_list_contract_modules`, `mpsoc_module_enabled`)
and loads `ps/modules/<name>/scripts/*.sh` for enabled modules.
`mpsoc/ps/common/scripts/systems.sh` resolves/loads/validates
`systems/<name>/system.conf`. `build_pl` exports
`MPSOC_MODULES`, `MPSOC_PL_MODULES_DIR`, `MPSOC_PS_MODULES_DIR`,
`MPSOC_CONTRACTS_DIR`, and `MPSOC_AXI_LITE_BASE` so board Tcl resolves RTL from
`mpsoc/pl/modules/<name>/rtl/` and creates/connects AXI-Lite module instances by
convention. Yocto recipes stay in `meta-mpsoc` as thin packaging wrappers
referencing `${MPSOC_CONTRACTS_DIR}/<name>/...`,
`${MPSOC_PS_MODULES_DIR}/<name>/...`, and `${MPSOC_SYSTEMS_DIR}/...`.

## Metadata and contracts

* `mpsoc/contracts/<name>/module.json` is the single source of truth for the
  module register map, compatible string, UIO name, register count, ID/reset
  value, owner, and optional webserver `ui` metadata.
* `module_meta.py validate` cross-checks the contract against available PL/PS
  artifacts: VHDL constants (`NUM_REGS`, counter index, magic, `FREQ_HZ` vs
  board clock), Python helper consumption, C++ constants, and the generated DT
  overlay. Capability-based validation allows PL-only or PS-only modules.
* `module_meta.py render-dt <module> --base <base> --size <size> --output ...`
  regenerates `contracts/<name>/<name>.dtso`.
* `module_meta.py render-cpp <module> --output ...` generates the module's C++
  contract header (`kName`, prefixes, register count, magic, counter index) so
  C++ adapter constants are not manually duplicated; `module_test` and the
  generic Yocto app recipe regenerate it during their builds. Physical addresses live in the
  board profile (`MPSOC_AXI_LITE_BASE`/`MPSOC_AXI_LITE_SIZE`); the board clock
  lives in `MPSOC_PL_CLOCK_HZ`; the contract stays address/board-agnostic.
* The shared webserver (`mpsoc/ps/modules/webserver/`) discovers module
  descriptors (`module_registry.py`) in `mpsoc/contracts/` and installed
  `/usr/share/mpsoc/modules`, loads a custom adapter if one exists or builds the
  generic adapter from `module.json`, and serves per-module pages. Module-owned
  UI lives under `ps/modules/<name>/sw/web/`.
* Modules export reusable C++/Python libraries under `sw/cpp/` and `sw/python/`;
  system apps link/compile against those libraries (for example `mpsoc-hello`
  includes `my_module.hpp`) instead of duplicating discovery/register logic.

## Test layers and commands

* Unit: `module_test <module>` — contract validation (when present), GHDL
  simulation (when a PL sim exists), PS Python tests, and C++ compile checks.
* System: `validate <target>` (contracts + composition + board-leakage
  checks), `system_build <system> <target>`, and
  `system_test <system> <target>` (runs `MPSOC_SYSTEM_TEST_COMMANDS`).
* Board: existing `hello`, `module <name> <target>`, `my_module`, `webserver*`,
  and boot checks.
* CI: `ci <target>` runs shell syntax checks, webserver host tests, contract
  module tests, system app compiles, and validation without needing Vivado or
  a board.

## Adding a module (no generator needed)

See the step-by-step guide in
[`mpsoc/ps/modules/README.md`](../mpsoc/ps/modules/README.md), including the
Python/C++/web adapter updates and validation commands.

The standard path requires editing only the module's sources + contract +
system composition:

1. Add PL sources under `mpsoc/pl/modules/<name>/` (for example
   `rtl/<name>.vhd`, optional `sim/`) and/or thin PS adapters under
   `mpsoc/ps/modules/<name>/` reusing `ps/modules/common/` infrastructure
   (optional custom Python `ModuleSpec` adapter -- generic otherwise -- C++
   `ModuleConfig` + generated `<name>_contract.hpp`, shared CLI/test helpers,
   optional `sw/web/` and `scripts/<name>.sh`).
2. Add `mpsoc/contracts/<name>/module.json` for the register/interface (and
   optional UI) contract, plus `README.md`. Generate the overlay and C++ contract
   header:

   ```bash
   python3 mpsoc/ps/common/scripts/module_meta.py render-dt <name> \
     --base <base> --size <size> --output mpsoc/contracts/<name>/<name>.dtso
   python3 mpsoc/ps/common/scripts/module_meta.py render-cpp <name> \
     --output mpsoc/ps/modules/<name>/sw/cpp/include/<name>_contract.hpp
   ```
3. Add `<name>` to `MPSOC_SYSTEM_MODULES` and any requirements/overlay/packages
   to the selected `mpsoc/systems/<name>/system.conf`.
4. Only if the PL block needs a new physical slot, adjust its base address in
   the board profile/PL address map.

By convention no per-module edits should be needed in `syn_par.tcl`,
`device-tree.bbappend`, `main.sh`, per-module host wrappers, or per-module Yocto
recipes: module RTL is discovered from `pl/modules/<name>/rtl/`, the overlay from
`contracts/<name>/<name>.dtso`, host scripts from
`ps/modules/<name>/scripts/`, and webserver integration is generic unless the
module declares `ui` metadata. `mpsoc-modules` packages module
contract/Python/test/web assets and `mpsoc-module-apps` builds standard module
CLI apps from `sw/cpp` + `sw/apps/<name>_cli.cpp`.

Verify in order: `module_test <name>`, `validate <target>`, `ci <target>`, PL
build, Yocto build, boot, then `system_test`.

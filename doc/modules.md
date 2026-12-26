# Modules

* A module is a reusable function that contains both ps and pl sources
* my_module is an example

```text
mpsoc/modules/my_module/
  README.md
  module.json              # single source of truth for registers/interface
  my_module.dtso           # generated from module.json + board base/size
  rtl/my_module.vhd
  sim/
  sw/python/my_module.py   # reusable Python library (reads module.json)
  sw/cpp/include/my_module.hpp  # reusable C++ API/constants
  sw/cpp/my_module.cpp     # reusable C++ library (DT/UIO/mmap/register API)
  sw/tests/test_my_module.py    # unit test
  sw/apps/my_module_cli.cpp          # thin demo app using library
  scripts/my_module.sh
```

## Systems and modules

A system composes modules into an application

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
(`mpsoc_modules_dir`, `mpsoc_module_dir`, `mpsoc_list_modules`,
`mpsoc_module_enabled`) and loads `scripts/*.sh` from each enabled module.
`mpsoc/ps/common/scripts/systems.sh` resolves/loads/validates
`systems/<name>/system.conf`. `build_pl` exports
`MPSOC_MODULES`/`MPSOC_MODULES_DIR` so board Tcl can resolve the enabled
module's `rtl/` sources. Yocto recipes stay in `meta-mpsoc` as thin packaging
wrappers referencing `${MPSOC_MODULES_DIR}/<name>/...` and
`${MPSOC_SYSTEMS_DIR}/...`.

## Metadata and contracts

* `module.json` is the single source of truth for the module register map,
  compatible string, UIO name, register count, ID/reset value, and owner.
* `module_meta.py validate` cross-checks `module.json` against VHDL constants
  (`NUM_REGS`, counter index, magic, `FREQ_HZ` vs board clock), Python helper
  consumption, C++ constants, and the generated DT overlay.
* `module_meta.py render-dt <module> --base <base> --size <size> --output ...`
  regenerates the overlay. Physical addresses live in the board profile
  (`MPSOC_AXI_LITE_BASE`/`MPSOC_AXI_LITE_SIZE`); the board clock lives in
  `MPSOC_PL_CLOCK_HZ`; the module descriptor stays address/board-agnostic.
* The shared webserver (`mpsoc/ps/common/webserver/`) discovers module
  descriptors (`module_registry.py`) and loads the matching module adapter
  instead of hardcoding module metadata. It is maintained as a self-contained
  software module with its own README and architecture/device-tree/Yocto docs
  (see `mpsoc/ps/common/webserver/README.md`).
* Modules export reusable C++/Python libraries under `sw/cpp/` and `sw/python/`;
  system apps link/compile against those libraries (for example `mpsoc-hello`
  includes `my_module.hpp`) instead of duplicating discovery/register logic.

## Test layers and commands

* Unit: `module_test <module>` — metadata validation, GHDL simulation,
  module Python tests, and C++ compile checks.
* System: `validate <target>` (contracts + composition + board-leakage
  checks), `system_build <system> <target>`, and
  `system_test <system> <target>` (runs `MPSOC_SYSTEM_TEST_COMMANDS`).
* Board: existing `hello`, `my_module`, `webserver*`, and boot
  checks.
* CI: `ci <target>` runs shell syntax checks, Python host tests, all
  module tests, system app compiles, and validation without needing Vivado or
  a board.

## Adding a module

1. Copy `mpsoc/modules/my_module/` to `mpsoc/modules/<new_name>/` and rename
   identifiers/files (`module.json`, `rtl/<new_name>.vhd`, `<new_name>.dtso`,
   `sw/cpp/include/<new_name>.hpp`, `sw/cpp/<new_name>.cpp`,
   `sw/python/<new_name>.py`, `sw/apps/<new_name>.cpp`, `sw/tests/test_<new_name>.py`,
   `scripts/<new_name>.sh`).
   Regenerate the overlay with `module_meta.py render-dt`.
2. Add the module name to `MPSOC_SYSTEM_MODULES` (and any version requirement
   to `MPSOC_SYSTEM_MODULE_REQUIREMENTS`) in the selected
   `mpsoc/systems/<name>/system.conf`, plus its package in
   `MPSOC_SYSTEM_PACKAGES` and overlay in `MPSOC_SYSTEM_DT_OVERLAYS`.
3. Wire the new RTL/overlay in the board PL script and `device-tree.bbappend`
   (overlay at `${MPSOC_MODULES_DIR}/<new_name>/<new_name>.dtso`), and add thin
   Yocto recipe(s) for module SW under `meta-mpsoc`.
4. Add module package names to `IMAGE_INSTALL` (or a target fragment) and a
   `main.sh` wrapper for the module host command.
5. Verify in order: `module_test <new_name>`, `validate <target>`,
   `ci <target>`, PL build, Yocto build, boot, then `system_test`.

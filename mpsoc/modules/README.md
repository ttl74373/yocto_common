# Modules

A **module** is a reusable HW + unit-SW product owned end-to-end: RTL,
simulation, `module.json` metadata, reusable C++/Python libraries, tests, and
host helper scripts. Modules are board-agnostic; physical addresses and clocks
come from the board/system configuration.

```text
mpsoc/modules/<module>/
  README.md                 Module overview, register map, usage, copy/modify guide
  module.json               Single source of truth for registers/interface/owner
  <module>.dtso             Generated PL<->PS device-tree overlay metadata
  rtl/<module>.vhd          RTL
  sim/                      GHDL unit simulation
  sw/python/<module>.py     Reusable Python library (reads module.json)
  sw/cpp/include/<module>.hpp  Reusable C++ API/constants
  sw/cpp/<module>.cpp       Reusable C++ library (DT/UIO/mmap/register API)
  sw/tests/test_<module>.py Unit test
  sw/apps/<module>_cli.cpp  Thin demo app using the library
  scripts/<module>.sh       Host helper script
```

## Module contract

- `module.json` is the single source of truth for the register map, compatible
  string, UIO name, register count, ID/reset value, and owner.
- `module_meta.py validate` cross-checks `module.json` against VHDL constants
  (`NUM_REGS`, counter index, magic, `FREQ_HZ` vs board clock), Python helper
  consumption, C++ constants, and the generated DT overlay.
- `module_meta.py render-dt <module> --base <base> --size <size> --output ...`
  regenerates the overlay. Physical addresses live in the board profile
  (`MPSOC_AXI_LITE_BASE`/`MPSOC_AXI_LITE_SIZE`); the board clock lives in
  `MPSOC_PL_CLOCK_HZ`.
- Modules export reusable C++/Python libraries under `sw/cpp/` and `sw/python/`;
  system apps link/compile against those libraries instead of duplicating
  discovery/register logic.

## Reference module

[`my_module/README.md`](my_module/README.md) is the complete copyable example:
VHDL AXI4-Lite register block, DT/UIO overlay, GHDL testbench, C++/Python
libraries, demo app, and webserver integration.

## Enabling a module

Modules are enabled by the selected system's `system.conf` (or explicitly via
`MPSOC_MODULES`). `mpsoc/ps/common/scripts/modules.sh` provides path helpers
and loads `scripts/*.sh` from each enabled module. `build_pl` exports
`MPSOC_MODULES`/`MPSOC_MODULES_DIR` so board Tcl can resolve the enabled
module's `rtl/` sources.

## Test layers

- Unit: `module_test <module>` — metadata validation, GHDL simulation, module
  Python tests, and C++ compile checks.
- System: `validate <target>`, `system_build <system> <target>`, and
  `system_test <system> <target>`.
- CI: `ci <target>` runs shell checks, Python host tests, all module tests,
  system app compiles, and validation without Vivado or a board.

## Adding a module

1. Copy `mpsoc/modules/my_module/` to `mpsoc/modules/<new_name>/` and rename
   identifiers/files (`module.json`, `rtl/<new_name>.vhd`, `<new_name>.dtso`,
   `sw/cpp/include/<new_name>.hpp`, `sw/cpp/<new_name>.cpp`,
   `sw/python/<new_name>.py`, `sw/apps/<new_name>.cpp`,
   `sw/tests/test_<new_name>.py`, `scripts/<new_name>.sh`). Regenerate the
   overlay with `module_meta.py render-dt`.
2. Add the module to `MPSOC_SYSTEM_MODULES` (and any version requirement to
   `MPSOC_SYSTEM_MODULE_REQUIREMENTS`) in the selected
   `mpsoc/systems/<name>/system.conf`, plus its package in
   `MPSOC_SYSTEM_PACKAGES` and overlay in `MPSOC_SYSTEM_DT_OVERLAYS`.
3. Wire the new RTL/overlay in the board PL script and `device-tree.bbappend`,
   and add thin Yocto recipe(s) for module SW under `meta-mpsoc`.
4. Add a `main.sh` wrapper for the module host command.
5. Verify in order: `module_test <new_name>`, `validate <target>`,
   `ci <target>`, PL build, Yocto build, boot, then `system_test`.

See [`doc/modules.md`](../../doc/modules.md) for the full philosophy and
[`doc/architecture.md`](../../doc/architecture.md) for how modules, systems,
and targets fit together.

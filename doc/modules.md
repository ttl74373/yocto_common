# Modules

A module is one product directory under `mpsoc/modules/<name>/` containing both
the PL and PS pieces needed to realize and test it:

```text
mpsoc/modules/my_module/
  README.md
  my_module.dtso
  rtl/my_module.vhd
  sim/
  sw/my_module.cpp
  sw/my_module.py
  sw/test_my_module.py
  scripts/my_module.sh
```

## Systems and modules

A module is one reusable HW + unit-SW product. A larger integration product is a
system under `mpsoc/systems/<name>/` that composes modules and owns integration
apps/tests:

```text
mpsoc/systems/mpsoc_demo/
  README.md
  system.conf                # explicit module/overlay/package composition
  sw/app/mpsoc-hello.cpp     # integration self-test app
```

Targets select a system via `MPSOC_SYSTEM` in their profile (KR260 selects
`mpsoc_demo`). `system.conf` sets module composition (`MPSOC_SYSTEM_MODULES`),
which defaults `MPSOC_MODULES`. Modules can still be explicitly overridden with
`MPSOC_MODULES`.

## Enabling a module

Modules are enabled by the selected system's `system.conf`, or explicitly via
`MPSOC_MODULES`:

```bash
MPSOC_SYSTEM_MODULES="${MPSOC_SYSTEM_MODULES:-my_module}"
```

`mpsoc/ps/common/scripts/modules.sh` provides path helpers
(`mpsoc_modules_dir`, `mpsoc_module_dir`, `mpsoc_list_modules`,
`mpsoc_module_enabled`) and loads `scripts/*.sh` from each enabled module.
`mpsoc/ps/common/scripts/systems.sh` resolves/loads `systems/<name>/system.conf`.
`mpsoc_pl` exports `MPSOC_MODULES`/`MPSOC_MODULES_DIR` so board Tcl can resolve
the enabled module's `rtl/` sources. Yocto recipes stay in `meta-mpsoc` as thin
packaging wrappers referencing `${MPSOC_MODULES_DIR}/<name>/...`.

## Adding a module

1. Copy `mpsoc/modules/my_module/` to `mpsoc/modules/<new_name>/` and rename
   identifiers and files (`rtl/<new_name>.vhd`, `<new_name>.dtso`,
   `sw/<new_name>.cpp`, `sw/<new_name>.py`, `scripts/<new_name>.sh`).
2. Add the module name to `MPSOC_SYSTEM_MODULES` in the selected
   `mpsoc/systems/<name>/system.conf` (or `MPSOC_MODULES` explicitly).
3. Wire the new RTL/overlay in the board PL script and `device-tree.bbappend`
   (overlay at `${MPSOC_MODULES_DIR}/<new_name>/<new_name>.dtso`), and add thin
   Yocto recipe(s) for module SW under `meta-mpsoc`.
4. Add module package names to `IMAGE_INSTALL` (or a target fragment) and a
   `main.sh` wrapper for the module host command.
5. Verify in order: GHDL simulation, host Python tests/C++ compile, PL build,
   Yocto build, boot, then the host helper and webserver.

# Modules

A module is one product directory under `mpsoc/modules/<name>/` containing both
the PL and PS pieces needed to realize and test it:

```text
mpsoc/modules/my_module/
  README.md
  pl/src/my_module.vhd
  pl/dts/my_module.dtso
  pl/sim/
  ps/app/my_module.cpp
  ps/python/my_module.py
  ps/python/test_my_module.py
  ps/scripts/my_module.sh
```

## Enabling a module

Targets explicitly list enabled modules in their profile:

```bash
MPSOC_MODULES="${MPSOC_MODULES:-my_module}"
```

`mpsoc/ps/common/scripts/modules.sh` provides path helpers
(`mpsoc_module_dir`, `mpsoc_module_pl_dir`, `mpsoc_module_ps_dir`) and loads
`ps/scripts/*.sh` from each enabled module. `mpsoc_pl` exports
`MPSOC_MODULES`/`MPSOC_MODULES_DIR` so board Tcl can resolve the first (or
configured) module's PL sources. Yocto recipes stay in `meta-mpsoc` as thin
packaging wrappers referencing `${MPSOC_MODULES_DIR}/<name>/...`.

## Adding a module

1. Copy `mpsoc/modules/my_module/` to `mpsoc/modules/<new_name>/` and rename
   identifiers (VHDL entity, DT node/compatible/uio-name, app, Python helper,
   script).
2. Add the module name to `MPSOC_MODULES` in the target profile.
3. Wire the new RTL/overlay in the board PL script and `device-tree.bbappend`,
   and add thin Yocto recipe(s) for module apps under `meta-mpsoc`.
4. Add module package names to `IMAGE_INSTALL` (or a target fragment) and a
   `main.sh` wrapper for the module host command.
5. Verify in order: GHDL simulation, host Python tests/C++ compile, PL build,
   Yocto build, boot, then the host helper and webserver.

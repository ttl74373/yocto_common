# mpsoc

This directory holds the SoC FPGA design and software. It is organized around
reusable **modules** composed into **systems**, with board-specific **PL** and
**PS** wiring beside them.

```text
mpsoc/
  modules/     Reusable HW + unit-SW products (one directory per module)
  systems/     Integration products composing modules
  pl/          Shared PL conventions + per-board Vivado scripts (XSA output)
  ps/          Shared PS scripts/config/Yocto layer/apps + per-board profiles
```

- [`modules/README.md`](modules/README.md) — module contract (`module.json`,
  RTL/sim/sw layout) and how to add a module.
- [`modules/my_module/README.md`](modules/my_module/README.md) — reference
  module: AXI4-Lite registers, DT/UIO binding, C++/Python libraries, tests.
- [`systems/README.md`](systems/README.md) — system contract (`system.conf`)
  and how to add a system.
- [`systems/mpsoc_demo/README.md`](systems/mpsoc_demo/README.md) — current demo
  system composition.
- [`pl/README.md`](pl/README.md) — shared PL conventions and board PL scripts.
- [`ps/README.md`](ps/README.md) — PS scripts, Yocto layer, shared apps, and
  board profiles.

Targets select a system through `MPSOC_SYSTEM` in their profile; the system's
`system.conf` enables modules, packages, overlays, requirements, and test
commands. See [`doc/architecture.md`](../doc/architecture.md) for the full
model and [`doc/repository_layout.md`](../doc/repository_layout.md) for the
annotated tree.

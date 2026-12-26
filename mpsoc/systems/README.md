# Systems

A **system** composes modules into an integration product. It selects modules
and version requirements, declares DT overlays, Yocto packages, and on-board
test commands, and owns integration apps/services under `sw/app/`. Systems are
board-agnostic; targets select a system via `MPSOC_SYSTEM` in their profile.

```text
mpsoc/systems/<system>/
  README.md          System overview
  system.conf        Explicit module/overlay/package/test composition
  sw/app/            Integration app/service sources
  sw/tests/          System tests (optional)
  doc/               Optional system-specific docs
  rtl/ dt/ scripts/  Optional system-level PL wiring/DT/helpers
```

## System contract (`system.conf`)

`system.conf` is sourced by `mpsoc/ps/common/scripts/systems.sh` and sets:

- `MPSOC_SYSTEM_NAME`, `MPSOC_SYSTEM_OWNER`, `MPSOC_SYSTEM_DESCRIPTION`
- `MPSOC_SYSTEM_MODULES` — enabled modules (defaults `MPSOC_MODULES`)
- `MPSOC_SYSTEM_MODULE_REQUIREMENTS` — version constraints
- `MPSOC_SYSTEM_DT_OVERLAYS` — module DT overlays to bundle
- `MPSOC_SYSTEM_PACKAGES` — Yocto packages rendered into `IMAGE_INSTALL`
- `MPSOC_SYSTEM_TEST_COMMANDS` — on-board test commands

## Current system

[`mpsoc_demo/README.md`](mpsoc_demo/README.md) composes `my_module`, the shared
`mpsoc-dma` helper, the `mpsoc-hello` integration self-test, and the shared
register webserver. Its system-specific docs live in
[`mpsoc_demo/doc/`](mpsoc_demo/doc/).

## Adding a system

1. Create `mpsoc/systems/<name>/system.conf` with the variables above.
2. Add integration app sources under `sw/app/` and tests under `sw/tests/`.
3. Add thin Yocto recipes under `mpsoc/ps/common/meta-mpsoc/` if needed.
4. Select it from a target profile (`MPSOC_SYSTEM=<name>`) and validate with
   `validate <target>` and `system_test <name> <target>`.

See [`doc/modules.md`](../../doc/modules.md) for the module/system philosophy
and [`doc/architecture.md`](../../doc/architecture.md) for the full model.

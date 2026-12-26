# mpsoc_demo system

Integration product for the current MPSOC demo design. It composes:

- `my_module` (AXI-Lite register block + loadable counter)
- Shared AXI DMA helper (`mpsoc-dma`)
- Integration self-test app (`sw/app/mpsoc-hello.cpp`, installed as `mpsoc-hello`)
- Shared register webserver (`mpsoc-webserver`)

Philosophy: a **module** is a reusable HW + unit-SW product under
`mpsoc/modules/<module>/` with its own `module.json` contract, RTL/sim, and
reusable C++/Python libraries. A **system** owns composition and integration:
it selects modules and version requirements, declares DT overlays, Yocto
packages, and on-board test commands, and owns integration apps under `sw/app/`
(such as `mpsoc-hello`, which links against `my_module`'s C++ library).

`system.conf` is the explicit composition manifest consumed by the build and
test scripts (`systems.sh`, `quality.sh`); modules are resolved from
`mpsoc/modules/<name>/`. Board-specific PL build scripts and PS profiles remain
under `mpsoc/pl/<board>/` and `mpsoc/ps/<board>/`.

Useful commands:

```bash
source setupProj.sh
validate kr260
module_test my_module
system_build mpsoc_demo kr260
system_test mpsoc_demo kr260
ci kr260
```

## Documentation

- [`doc/dma.md`](doc/dma.md) — `mpsoc-hello` AXI-Lite/DMA self-test and the
  `mpsoc-dma` kernel module.
- [`doc/webserver.md`](../../../doc/webserver.md) — shared register webserver
  architecture, data flow, device-tree access, and Yocto enablement.
- [`doc/testing.md`](../../../doc/testing.md) — host simulation/checks and
  on-board tests.
- [`doc/modules.md`](../../../doc/modules.md) — module/system philosophy and
  contracts.

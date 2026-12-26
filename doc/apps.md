# Applications

This repo treats PS software and PL RTL as one product. Modules are split
across `mpsoc/pl/modules/<module>/` (RTL, simulation, DT overlay) and
`mpsoc/ps/modules/<module>/` (metadata, reusable `sw/python`/`sw/cpp` libraries,
tests, scripts); images under `mpsoc/ps/images/<image>/` compose those modules
and own integration apps/services used to prove Linux <-> PL connectivity.

- [DMA tests](apps_dma.md) — `mpsoc-hello` AXI-Lite/DMA self-test and the
  `mpsoc-dma` kernel module used for the DMA stream loopback.
- [Webserver](apps_webserver.md) — `mpsoc-webserver` browser GUI and Python
  register helpers for the `my_module` AXI-Lite registers.

Both are packaged by the common `meta-mpsoc` Yocto layer and installed into the
image built by `build_yocto_project <target>`. Integration app sources live under
`mpsoc/ps/images/<image>/sw/app/` (for example `mpsoc-hello` uses the module C++
library from `ps/modules/my_module/sw/cpp`); reusable module SW lives under
`mpsoc/ps/modules/<module>/sw/`. The shared webserver loads the module descriptor
(`module.json`) and adapter dynamically via `module_registry.py`.

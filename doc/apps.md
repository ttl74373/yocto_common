# Applications

This repo ships small PS-side applications used to prove Linux <-> PL
connectivity on the target board.

- [DMA tests](apps_dma.md) — `mpsoc-hello` AXI-Lite/DMA self-test and the
  `mpsoc-dma` kernel module used for the DMA stream loopback.
- [Counter example](tutorials/creating_pl_ps_module_app.md) — `mpsoc-counter`
  C++ app that locates the AXI-Lite block through the device tree and
  loads/reads the free-running counter register.
- [Webserver](apps_webserver.md) — `mpsoc-webserver` browser GUI and Python
  register helpers for the `example_vhdl_module` AXI-Lite registers, including
  the counter debug section.

All are packaged by the common `meta-mpsoc` Yocto layer and installed into the
image built by `mpsoc_yocto_build <target>`.

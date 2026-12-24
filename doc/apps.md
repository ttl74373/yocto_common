# Applications

This repo ships small PS-side applications used to prove Linux <-> PL
connectivity on the target board.

- [DMA tests](apps_dma.md) — `mpsoc-hello` AXI-Lite/DMA self-test and the
  `mpsoc-dma` kernel module used for the DMA stream loopback.
- [Webserver](apps_webserver.md) — `mpsoc-webserver` browser GUI and Python
  register helpers for the `my_module` AXI-Lite registers.

Both are packaged by the common `meta-mpsoc` Yocto layer and installed into the
image built by `mpsoc_yocto_build <target>`. Integration app sources live under
`mpsoc/systems/<system>/sw/app/`; reusable module SW lives under
`mpsoc/modules/<module>/sw/`.

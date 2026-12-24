# mpsoc_demo system

Integration product for the current MPSOC demo design. It composes:

- `my_module` (AXI-Lite register block + loadable counter)
- Shared AXI DMA helper (`mpsoc-dma`)
- Integration self-test app (`sw/app/mpsoc-hello.cpp`, installed as `mpsoc-hello`)
- Shared register webserver (`mpsoc-webserver`)

`system.conf` is the explicit composition manifest consumed by the build
scripts; modules are resolved from `mpsoc/modules/<name>/`. Board-specific PL
build scripts and PS profiles remain under `mpsoc/pl/<board>/` and
`mpsoc/ps/<board>/`.

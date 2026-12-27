# mpsoc_0_top image

Integration image for the current MPSOC demo design. It composes:

- `my_module` (AXI-Lite register block + loadable counter)
- Shared AXI DMA helper (`mpsoc-dma`)
- Integration self-test app (`sw/app/mpsoc-hello.cpp`, installed as `mpsoc-hello`)
- Shared register webserver (`mpsoc-webserver`)

The image is target-agnostic; target-specific wrappers live under the image's
target directories on both the PS and PL sides. The PL side instantiates the
target-agnostic top-level module `mpsoc_0_top` from
`mpsoc/pl/modules/mpsoc_0_top/`.

```text
mpsoc/ps/images/mpsoc_0_top/
  README.md                  this image overview
  image.conf                 image composition manifest
  sw/app/mpsoc-hello.cpp     integration self-test app
  kr260/                     KR260 PS target wrapper
    profile.sh
    conf/
    boot/
  zcu102/                    planned target placeholder
  genesyszuev5/              planned target placeholder

mpsoc/pl/images/mpsoc_0_top/
  kr260/
    ip/block_diagram.tcl     target block diagram definition (instantiates mpsoc_0_top)
    scripts/syn_par.tcl      target Vivado build script
    scripts/build_targets.tcl
    scripts/build.sh
    src/mpsoc_0_top_kr260.vhd target VHDL top instantiating the block diagram
    src/mpsoc_0_top_kr260.xdc board constraints
  zcu102/                    planned target placeholder
  genesyszuev5/              planned target placeholder
```

Philosophy: a **module** is a reusable HW + unit-SW product split across
`mpsoc/pl/modules/<module>/` (RTL, simulation, DT overlay) and
`mpsoc/ps/modules/<module>/` (`module.json` contract, reusable C++/Python
libraries, scripts). An **image** owns composition and integration: it selects
modules and version requirements, declares DT overlays, Yocto packages, and
on-board test commands, owns integration apps under `sw/app/`, and binds each
board target through target-specific wrapper directories in both PL and PS.
The target-agnostic PL top level lives in
`mpsoc/pl/modules/mpsoc_0_top/`; each target wrapper (for example
`kr260/src/mpsoc_0_top_kr260.vhd`) instantiates it.

`image.conf` is the explicit composition manifest consumed by the build and
test scripts (`images.sh`, `quality.sh`); modules are resolved from
`mpsoc/pl/modules/<name>/` and `mpsoc/ps/modules/<name>/`. Target-specific PL
build scripts and PS profiles live under
`mpsoc/pl/images/mpsoc_0_top/<target>/` and
`mpsoc/ps/images/mpsoc_0_top/<target>/`.

Useful commands:

```bash
source setupProj.sh
list_images
validate kr260
module_test my_module
image_build mpsoc_0_top kr260
image_test mpsoc_0_top kr260
ci kr260
```

`ci kr260` is a local host-side check for implemented targets only; it does not
run Vivado, Yocto, or board tests.

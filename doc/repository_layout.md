# Repository layout

```text
setupProj.sh                  Thin entrypoint to source (loads helpers)
mpsoc/
  modules/                    Unified products: one directory per module with PL + PS parts
    my_module/
      README.md               Single module overview (PL, PS, tests, build)
      pl/
        src/                  VHDL AXI4-Lite module
        dts/                  Device-tree overlay paired with the RTL
        sim/                  GHDL testbench + runner
      ps/
        app/                  C++ userspace app
        python/               Register helper + CLI test
        scripts/              Host helpers loaded for enabled modules
  pl/
    common/                   Shared PL docs/conventions
    <target>/                 Target Vivado scripts (builds XSA)
  ps/
    common/                   Shared scripts, config templates, Yocto layer + shared apps
      scripts/                Build/netboot/SD/NFS/serial/hello/webserver helpers, modules.sh
      conf/                   Common local.conf fragment template
      apps/                   mpsoc-hello, mpsoc-dma (shared non-module apps)
      meta-mpsoc/             Yocto layer: thin recipes, bitstream, boot.scr, BOOT.bin
    python/                   Shared my_module webserver + GUI + host tests
    <target>/                 Target profile, config fragment, U-Boot scripts
doc/
  setup.md                    ELI5 build/boot/test walkthrough
  architecture.md             How common vs target folders work, module contract
  targets.md                  Per-board quick reference + adding a board checklist
  build.md                    One-shot build + detailed step-by-step flow
  useful_overrides.md         Environment variable overrides
  prerequisites.md            Host/software/hardware prerequisites
  available_targets.md        Implemented and planned target list
  modules.md                  Module layout and how to add a module
  more_documentation.md       Links to the detailed docs
```

Targets explicitly enable modules through `MPSOC_MODULES` in their profile.
Module artifacts stay together under `mpsoc/modules/<name>/`; the Yocto layer
keeps thin packaging recipes that reference `MPSOC_MODULES_DIR`.

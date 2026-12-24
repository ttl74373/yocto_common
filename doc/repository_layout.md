# Repository layout

```text
setupProj.sh                  Thin entrypoint to source (loads helpers)
mpsoc/
  modules/                    Unified products: one directory per module with PL + PS parts
    my_module/
      README.md               Single module overview (tests, build, usage)
      my_module.dtso          PL<->PS device-tree overlay (shared contract)
      rtl/                    VHDL AXI4-Lite module
      sim/                    GHDL testbench + runner
      sw/                     Register helper + CLI test + demo app
      scripts/                Host helpers loaded for enabled modules
  systems/                    Integration products composing modules
    mpsoc_demo/
      README.md               System overview
      system.conf             Explicit module/overlay composition
      sw/app/                 Integration self-test app (mpsoc-hello)
  pl/
    common/                   Shared PL docs/conventions
    <target>/                 Target Vivado scripts (builds XSA)
  ps/
    common/                   Shared scripts, config templates, Yocto layer + shared apps
      scripts/                Build/netboot/SD/NFS/serial/hello/webserver helpers, modules.sh, systems.sh
      conf/                   Common local.conf fragment template
      apps/                   mpsoc-dma (shared non-module kernel helper)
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

Targets select a system through `MPSOC_SYSTEM` in their profile; the system's
`system.conf` explicitly enables modules (`MPSOC_MODULES`). Module artifacts stay
together under `mpsoc/modules/<name>/`; integration SW lives under
`mpsoc/systems/<name>/sw/`. The Yocto layer keeps thin packaging recipes that
reference `MPSOC_MODULES_DIR`/`MPSOC_SYSTEMS_DIR`.

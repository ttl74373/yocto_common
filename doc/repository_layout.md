# Repository layout

```text
setupProj.sh                  Thin entrypoint to source (loads helpers)
mpsoc/
  README.md                   Map of modules/systems/pl/ps
  modules/                    Unified products: one directory per module with PL + PS parts
    README.md                 Module contract and how to add a module
    my_module/
      README.md               Single module overview (tests, build, usage)
      module.json             Register/interface/owner descriptor
      my_module.dtso          Generated PL<->PS DT overlay (board mapping applied)
      rtl/                    VHDL AXI4-Lite module
      sim/                    GHDL testbench + runner
      sw/                     Reusable C++/Python libs, tests, demo app
      scripts/                Host helpers loaded for enabled modules
  systems/                    Integration products composing modules
    README.md                 System contract and how to add a system
    mpsoc_demo/
      README.md               System overview
      system.conf             Modules, requirements, overlays, packages, tests, owner
      sw/app/                 Integration self-test app (mpsoc-hello)
      doc/                    System-specific app/test docs (DMA)
  pl/
    README.md                 Shared PL conventions
    common/                   Shared PL docs/conventions
    <target>/                 Target Vivado scripts (builds XSA)
  ps/
    README.md                 PS overview
    common/
      README.md               Shared scripts/config/apps overview
      scripts/                Build/boot helpers, modules.sh, systems.sh, quality.sh, module_meta.py
      conf/                   Common local.conf fragment template
      apps/                   mpsoc-dma (shared non-module kernel helper)
      meta-mpsoc/             Yocto layer: thin recipes, bitstream, boot.scr, BOOT.bin
        README.md             Yocto layer details
    python/                   Shared webserver/GUI, module_registry.py, host tests
      README.md               Webserver source notes
    <target>/                 Target profile, config fragment, U-Boot scripts
doc/
  README.md                   Full documentation index
  getting_started.md          ELI5 build/boot/test walkthrough
  prerequisites.md            Host/software/hardware prerequisites
  build.md                    Build command hierarchy and descriptions
  boot.md                     QSPI/SD/TFTP/NFS boot options and switching
  architecture.md             How common vs target folders work, module contract
  repository_layout.md        This annotated directory tree
  modules.md                  Module/system layout, metadata, tests, CI, how to add
  testing.md                  Host simulation/checks and on-board tests
  webserver.md                Webserver architecture, data flow, DT/UIO, Yocto
  targets.md                  Target status + per-board quick reference
  useful_overrides.md         Environment variable overrides
  examples/                   How-to walkthroughs
  design/                     Design notes (network boot)
  specs/                      Historical issue specs
```

Targets select a system through `MPSOC_SYSTEM` in their profile; the system's
`system.conf` explicitly enables modules (`MPSOC_MODULES`), packages, overlays,
requirements, and test commands. Module artifacts stay together under
`mpsoc/modules/<name>/` with `module.json` as contract; integration SW lives
under `mpsoc/systems/<name>/sw/`. The Yocto layer keeps thin packaging recipes
that reference `MPSOC_MODULES_DIR`/`MPSOC_SYSTEMS_DIR`.

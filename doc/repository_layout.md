# Repository layout

```text
setupProj.sh                  Thin entrypoint to source (loads helpers)
mpsoc/
  modules/                    Unified products: one directory per module with PL + PS parts
    my_module/
      README.md               Single module overview (tests, build, usage)
      module.json             Register/interface/owner descriptor
      my_module.dtso          Generated PL<->PS DT overlay (board mapping applied)
      rtl/                    VHDL AXI4-Lite module
      sim/                    GHDL testbench + runner
      sw/                     Reusable C++/Python libs, tests, demo app
      scripts/                Host helpers loaded for enabled modules
  systems/                    Integration products composing modules
    mpsoc_demo/
      README.md               System overview
      system.conf             Modules, requirements, overlays, packages, tests, owner
      sw/app/                 Integration self-test app (mpsoc-hello)
  pl/
    common/                   Shared PL docs/conventions
    <target>/                 Target Vivado scripts (builds XSA)
  ps/
    common/                   Shared scripts, config templates, Yocto layer + shared apps
      scripts/                Build/boot helpers, modules.sh, systems.sh, quality.sh, module_meta.py
      conf/                   Common local.conf fragment template
      apps/                   mpsoc-dma (shared non-module kernel helper)
      webserver/              Shared webserver software module: server, registry, static GUI, tests, docs
      meta-mpsoc/             Yocto layer: thin recipes, bitstream, boot.scr, BOOT.bin
    <target>/                 Target profile, config fragment, U-Boot scripts
doc/
  setup.md                    ELI5 build/boot/test walkthrough
  architecture.md             How common vs target folders work, module contract
  targets.md                  Per-board quick reference + adding a board checklist
  build.md                    One-shot build + detailed step-by-step flow
  useful_overrides.md         Environment variable overrides
  prerequisites.md            Host/software/hardware prerequisites
  available_targets.md        Implemented and planned target list
  modules.md                  Module/system layout, metadata, tests, CI, how to add
  more_documentation.md       Links to the detailed docs
```

Targets select a system through `MPSOC_SYSTEM` in their profile; the system's
`system.conf` explicitly enables modules (`MPSOC_MODULES`), packages, overlays,
requirements, and test commands. Module artifacts stay together under
`mpsoc/modules/<name>/` with `module.json` as contract; integration SW lives
under `mpsoc/systems/<name>/sw/`. The Yocto layer keeps thin packaging recipes
that reference `MPSOC_MODULES_DIR`/`MPSOC_SYSTEMS_DIR`.

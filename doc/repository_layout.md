# Repository layout

```text
setupProj.sh                  Thin entrypoint to source (loads helpers)
mpsoc/
  contracts/                  PL<->PS interface contracts (module.json + generated DT overlay)
    my_module/
      module.json             Register/interface/UI descriptor (single source of truth)
      my_module.dtso          Generated DT overlay (board mapping applied)
      README.md               Cross-boundary module overview
  pl/
    modules/                  PL module sources (RTL, sim, constraints)
      my_module/
        README.md             PL-side overview
        rtl/                  VHDL AXI4-Lite module
        sim/                  GHDL testbench + runner
    common/                   Shared PL docs/conventions
    <target>/                 Target Vivado scripts (builds XSA)
  ps/
    modules/                  PS module sources: drivers/services/libs/UI/host scripts
      my_module/
        README.md             PS-side overview
        sw/python/            Reusable Python library + adapter
        sw/cpp/               Reusable C++ library
        sw/tests/             Module SW tests
        sw/apps/              Thin demo app
        sw/web/               Optional module-owned webserver pages/assets
        scripts/              Host helpers loaded for enabled modules
      common/                 Shared module infra (apps/cpp/python/tests/web/scripts)
      webserver/              Shared webserver service module (own README/docs/tests)
      mpsoc-dma/              Generic AXI DMA loopback kernel helper
    common/                   Shared scripts, config templates, Yocto layer
      scripts/                Build/boot helpers, modules.sh, systems.sh, quality.sh, module_meta.py
      conf/                   Common local.conf fragment template
      meta-mpsoc/             Yocto layer: thin recipes, bitstream, boot.scr, BOOT.bin
    <target>/                 Target profile, config fragment, U-Boot scripts
  systems/                    Integration products composing modules
    mpsoc_demo/
      README.md               System overview
      system.conf             Modules, requirements, overlays, packages, tests, owner
      sw/app/                 Integration self-test app (mpsoc-hello)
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
requirements, and test commands. Module sources stay split consistently with
the repo's `pl`/`ps` layout under `mpsoc/pl/modules/<name>/` and
`mpsoc/ps/modules/<name>/`; cross-boundary contracts live in
`mpsoc/contracts/<name>/`; integration SW lives under
`mpsoc/systems/<name>/sw/`. The Yocto layer keeps thin packaging recipes that
reference `MPSOC_CONTRACTS_DIR`, `MPSOC_PS_MODULES_DIR`, and
`MPSOC_SYSTEMS_DIR`.

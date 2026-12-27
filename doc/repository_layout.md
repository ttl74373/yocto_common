# Repository layout

```text
setupProj.sh                  Thin entrypoint to source (loads helpers)
mpsoc/
  pl/
    modules/                  Target-agnostic reusable PL modules
      my_module/
        README.md             PL-side overview and integration notes
        my_module.dtso        Generated PL<->PS DT overlay (board mapping applied)
        rtl/                  VHDL AXI4-Lite module
        sim/                  GHDL testbench + runner
      mpsoc_0_top/
        README.md             Target-agnostic PL top level
        rtl/mpsoc_0_top.vhd
    images/                   Target-specific PL wrappers (images/<image>/<target>/)
      mpsoc_0_top/
        kr260/
          README.md
          ip/block_diagram.tcl
          scripts/            syn_par.tcl, build_targets.tcl, build.sh (builds XSA)
          src/mpsoc_0_top_kr260.vhd
          src/mpsoc_0_top_kr260.xdc
        zcu102/ genesyszuev5/ # planned target placeholders
    common/                   Shared PL docs/conventions
  ps/
    modules/                  Reusable PS modules (same names as PL modules)
      my_module/
        README.md             PS-side overview, software and usage notes
        module.json           Register/interface/owner descriptor
        sw/                   Reusable C++/Python libs, tests, demo app
        scripts/              Host helpers loaded for enabled modules
    images/                   Images: composition + target-specific PS wrappers
      mpsoc_0_top/
        README.md             Image overview
        image.conf            Modules, requirements, overlays, packages, tests, owner
        sw/app/               Integration self-test app (mpsoc-hello)
        kr260/
          profile.sh          Target profile
          conf/               Yocto config fragment
          boot/               U-Boot script templates
          README.md           KR260 target notes
        zcu102/ genesyszuev5/ # planned target placeholders
    common/                   Shared scripts, config templates, Yocto layer + shared apps
      scripts/                Build/boot helpers, modules.sh, images.sh, quality.sh, module_meta.py
      conf/                   Common local.conf fragment template
      apps/                   mpsoc-dma (shared non-module kernel helper)
      meta-mpsoc/             Yocto layer: thin recipes, bitstream, boot.scr, BOOT.bin
    python/                   Shared webserver/GUI, module_registry.py, host tests
doc/
  setup.md                    ELI5 build/boot/test walkthrough
  architecture.md             How modules/images/targets fit together
  targets.md                  Per-board quick reference + adding a board checklist
  build.md                    One-shot build + detailed step-by-step flow
  useful_overrides.md         Environment variable overrides
  prerequisites.md            Host/software/hardware prerequisites
  available_targets.md        Implemented and planned target list
  modules.md                  Module/image layout, metadata, tests, CI, how to add
  scripts.md                  Script hierarchy and command dispatch
  more_documentation.md       Links to the detailed docs
```

Targets select an image through the target wrapper profile (`MPSOC_IMAGE`);
the image's `image.conf` explicitly enables modules (`MPSOC_MODULES`), packages,
overlays, requirements, and test commands. Module artifacts are split along the
PL/PS boundary: `mpsoc/pl/modules/<name>/` owns RTL, simulation, and the DT
overlay; `mpsoc/ps/modules/<name>/` owns `module.json`, reusable software, and
host scripts. Integration SW lives under `mpsoc/ps/images/<image>/sw/`. The
Yocto layer keeps thin packaging recipes that reference
`MPSOC_PL_MODULES_DIR`, `MPSOC_PS_MODULES_DIR`, `MPSOC_PL_IMAGES_DIR`,
`MPSOC_IMAGES_DIR`, and board target wrapper paths.

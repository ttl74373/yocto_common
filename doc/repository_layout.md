# Repository layout

```text
setupProj.sh                  Thin entrypoint to source (loads helpers)
mpsoc/
  pl/
    modules/                  Reusable PL modules (RTL + DT overlay paired by name)
      example_vhdl_module/    src/example_vhdl_module.vhd, dts/example_vhdl_module.dtso, sim/
    common/                   Shared PL docs/conventions
    <target>/                 Target Vivado scripts (builds XSA)
  ps/
    common/                   Shared scripts, config templates, Yocto layer + apps
      scripts/                Build/netboot/SD/NFS/serial/hello/webserver helpers
      conf/                   Common local.conf fragment template
      apps/                   mpsoc-hello C++ app and mpsoc-dma kernel module
      meta-mpsoc/             Yocto layer: app/module/webserver, bitstream, boot.scr, BOOT.bin
    python/                   example_vhdl_module DT/register helper, Python test, webserver GUI
    <target>/                 Target profile, config fragment, U-Boot scripts
doc/
  setup.md                    ELI5 build/boot/test walkthrough
  architecture.md             How common vs target folders work
  targets.md                  Per-board quick reference + adding a board checklist
  build.md                    One-shot build + detailed step-by-step flow
  useful_overrides.md         Environment variable overrides
  prerequisites.md            Host/software/hardware prerequisites
  available_targets.md        Implemented and planned target list
  more_documentation.md       Links to the detailed docs
```

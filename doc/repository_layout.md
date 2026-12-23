# Repository layout

```text
setupProj.sh                  Thin entrypoint to source (loads helpers)
mpsoc/
  pl/
    common/                   Shared RTL/build conventions (mpsoc_axi_regs.v)
    <target>/                 Target Vivado scripts (builds XSA)
  ps/
    common/                   Shared scripts, config templates, Yocto layer + apps
      scripts/                Build/deploy/SD/NFS/serial/hello helpers
      conf/                   Common local.conf fragment template
      apps/                   mpsoc-hello C++ app and mpsoc-dma kernel module
      meta-mpsoc/             Yocto layer with recipes for the app + module
    <target>/                 Target profile, config fragment, U-Boot scripts
doc/
  setup.md                    ELI5 build/boot/test walkthrough
  architecture.md             How common vs target folders work
  targets.md                  Per-board quick reference + adding a board checklist
  step_by_step_instructions.md General step-by-step build/flash/boot/test flow
  one_shot_build.md           One-shot build command and repeatability notes
  useful_overrides.md         Environment variable overrides
  prerequisites.md            Host/software/hardware prerequisites
  available_targets.md        Implemented and planned target list
  more_documentation.md       Links to the detailed docs
```

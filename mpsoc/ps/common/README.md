# PS common

Shared PS build logic, configuration templates, shared applications, and the
Yocto layer used by every target.

```text
mpsoc/ps/common/
  scripts/     Build/boot helpers, modules.sh, systems.sh, quality.sh, module_meta.py
  conf/        Common local.conf fragment template (mpsoc-common.conf.in)
  apps/        mpsoc-dma (shared non-module kernel helper)
  meta-mpsoc/  Yocto layer: thin recipes, bitstream, boot.scr, BOOT.bin
```

## Scripts

- `scripts/common.sh`: target loading, logging, prompt/confirm helpers,
  template rendering, Yocto environment execution.
- `scripts/pl.sh`: build plugin for the PL.
- `scripts/yocto.sh`: dependencies, repo init/sync, config generation, bitbake.
- `scripts/deploy.sh`: netboot/TFTP artifact publish, `boot.scr`/`boot-sd.scr`
  generation, TFTP/NFS server setup, and NFS root refresh.
- `scripts/sdcard.sh`: safe SD-card device selection and flashing.
- `scripts/hello.sh`: serial console, board prompts, on-target hello test.
- `scripts/webserver.sh`: host helpers for the AXI-Lite register webserver.
- `scripts/main.sh`: canonical top-level commands (`build_all`, `build_pl`,
  `build_ps`, `build_*`, `system_build`, `validate`, `ci`, ...).
- `scripts/module_meta.py`: module metadata validation and DT overlay generation.
- `scripts/systems.sh`: `system.conf` discovery/loading/validation.
- `scripts/modules.sh`: module path helpers and loading of enabled module host
  scripts.
- `scripts/quality.sh`: `module_test`, `validate`, `ci`, `system_build`, and
  `system_test`.

## Config and apps

- `conf/mpsoc-common.conf.in`: common Yocto `local.conf` fragment template
  (renders `@MPSOC_SYSTEM_PACKAGES@` from the selected system).
- `apps/mpsoc-dma/mpsoc_dma.c`: generic AXI DMA loopback kernel helper.
- `meta-mpsoc/`: Yocto layer packaging the common apps, kernel modules, and
  board integration. See [`meta-mpsoc/README.md`](meta-mpsoc/README.md).

## Adding shared PS logic

Keep board-specific values in `mpsoc/ps/<board>/profile.sh` and the board conf
fragment; common code must not hardcode a board name, machine name, or device
path. See [`doc/architecture.md`](../../../doc/architecture.md) for the target
profile mechanism and the board-port checklist.

# meta-mpsoc Yocto layer

`meta-mpsoc` is the common Yocto layer that packages the repo's applications,
kernel helpers, bitstream, device-tree overlays, and boot script. It is added
to the Yocto build by `config_yocto_project <target>` and consumes the XSA
built by `build_pl <target>`.

## Layer layout

```text
meta-mpsoc/
  conf/layer.conf
  recipes-apps/
    mpsoc-hello/       Integration self-test app (AXI-Lite + AXI-DMA)
    mpsoc-webserver/   Register webserver, GUI, CLI test, systemd unit
    my_module/         my_module C++ demo app (thin recipe over module sw/)
  recipes-bsp/
    hdf/               external-hdf bbappend: HDF_URI -> local XSA
    device-tree/       device-tree bbappend: compile/apply module overlays
    bitstream/         mpsoc-bitstream: extract system.bit, provide virtual/bitstream
    u-boot/            u-boot-xlnx-scr bbappend: boot script with fpga loadb
    fsbl-firmware/     FSBL bbappend
    pmu-firmware/      PMUFW bbappend
  recipes-kernel/
    mpsoc-dma/         AXI DMA loopback kernel module (/dev/mpsoc_dma)
    mpsoc-uio/         uio_pdrv_genirq modprobe config (of_id=generic-uio)
```

## What each piece does

- **XSA wiring:** `recipes-bsp/hdf/external-hdf_%.bbappend` overrides the
  machine `HDF_URI` with `file://${MPSOC_XSA_PATH}` so the Yocto build consumes
  the XSA from `build_pl`.
- **Bitstream:** `recipes-bsp/bitstream/mpsoc-bitstream_1.0.bb` extracts the PL
  bitstream from the XSA as `system.bit`, packages it in `/boot`, and provides
  `virtual/bitstream` so `xilinx-bootbin` can build a QSPI `boot.bin`.
- **Device tree overlays:** `recipes-bsp/device-tree/device-tree.bbappend`
  compiles each enabled module's `.dtso` (from
  `${MPSOC_MODULES_DIR}/<module>/`) to `.dtbo` and applies it to the generated
  board DTB, adding `xlnx,num-regs` and UIO metadata (and the node itself if
  the XSA generator does not emit it).
- **Boot script:** `recipes-bsp/u-boot/u-boot-xlnx-scr.bbappend` overrides the
  packaged `boot.scr` so it attempts to program `system.bit` with `fpga loadb`
  before `booti` (best-effort if `boot.bin` already configured PL).
- **FSBL/PMUFW:** `recipes-bsp/fsbl-firmware/` and
  `recipes-bsp/pmu-firmware/` bbappends keep boot firmware aligned with the
  local XSA.
- **Apps:** `recipes-apps/mpsoc-hello`, `recipes-apps/mpsoc-webserver`, and
  `recipes-apps/my_module` are thin packaging wrappers over
  `${MPSOC_SYSTEMS_DIR}/...` and `${MPSOC_MODULES_DIR}/...` sources.
- **Kernel helpers:** `recipes-kernel/mpsoc-dma` builds the DMA loopback module
  (`/dev/mpsoc_dma`); `recipes-kernel/mpsoc-uio` installs
  `/etc/modprobe.d/uio_pdrv_genirq.conf` with
  `options uio_pdrv_genirq of_id=generic-uio`.

## Image enablement

`mpsoc/ps/common/conf/mpsoc-common.conf.in` renders the common `local.conf`
fragment: it adds `meta-mpsoc` packages to `IMAGE_INSTALL` (including
`@MPSOC_SYSTEM_PACKAGES@` from the selected system's `system.conf`), sets
`PREFERRED_PROVIDER_virtual/bitstream = "mpsoc-bitstream"`, autoloads
`mpsoc_dma` and `uio_pdrv_genirq`, and appends `wic` to `IMAGE_FSTYPES`.

For the webserver specifically, see the Yocto-enablement section in
[`doc/webserver.md`](../../../../doc/webserver.md).

## Adding a recipe or overlay

1. Put the source under the owning module/system tree
   (`mpsoc/modules/<module>/sw/...` or `mpsoc/systems/<system>/sw/...`).
2. Add a thin recipe under `recipes-apps/` or `recipes-kernel/` that references
   `${MPSOC_MODULES_DIR}` / `${MPSOC_SYSTEMS_DIR}` and installs the binary or
   files.
3. Add the package name to `MPSOC_SYSTEM_PACKAGES` in the system's
   `system.conf` (or to `IMAGE_INSTALL` in a target fragment).
4. For a new DT overlay, add `<module>.dtso` to the module directory and list
   the module in the system's `MPSOC_SYSTEM_MODULES`; the `device-tree`
   bbappend compiles and applies it automatically.
5. Re-run `config_yocto_project <target>` and `build_yocto_project <target>`.

See [`doc/build.md`](../../../../doc/build.md) for the build commands and
[`doc/modules.md`](../../../../doc/modules.md) for the module/system contracts.

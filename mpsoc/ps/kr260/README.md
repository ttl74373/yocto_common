# KR260 target files

Quick reference for the AMD/Xilinx Kria KR260 debut target.

- Machine: `k26-smk-kr`
- Yocto manifest: `rel-v2024.2`
- Image: `core-image-minimal` (with SSH, Python 3, NFS utilities, `mpsoc-hello`,
  and `mpsoc-dma` added by the config fragment)
- PL scripts: `mpsoc/pl/kr260/scripts/`
- XSA: `mpsoc/pl/kr260/scripts/design_1_wrapper.xsa`
- U-Boot templates: `boot/cmd.scr` (TFTP kernel/DTB + SD root),
  `boot/cmd-nfs.scr` (NFS root)
- TFTP directory: `/var/lib/tftpboot/Kria_KR260_yocto`
- NFS directory: `/srv/nfs/kr260_rootfs`
- Board IP: `192.168.0.50`, host/TFTP IP: `192.168.0.100`
- Serial: `/dev/ttyUSB1`
- Ethernet: connect to the lower-right port (upper port did not work in testing)

## PL address map

| Block | Address | Notes |
| --- | --- | --- |
| AXI GPIO | `0x80000000` | Existing board PMOD GPIO |
| AXI INTC | `0x80010000` | Existing interrupt controller |
| `mpsoc_axi_regs` | `0x80020000` | Magic `0x4D50534F` at offset 0; 7 scratch regs (offsets 4..0x1C) |
| AXI DMA | `0x80030000` | Simple mode, 64-bit MM/stream, MM2S -> S2MM loopback |

## Common commands

```bash
source setupProj.sh
mpsoc_status kr260
mpsoc_pl kr260
mpsoc_build_all kr260
mpsoc_sd kr260
mpsoc_board kr260
mpsoc_hello kr260
```

## Yocto configuration notes

The KR260 target fragment (`conf/mpsoc-target.conf.in`) sets:

- `MACHINE = "k26-smk-kr"`
- `MPSOC_XSA_PATH` = the local `design_1_wrapper.xsa` built by `mpsoc_pl`
  (the common `meta-mpsoc` layer's `external-hdf` bbappend overrides the
  machine's default `HDF_URI` to use this file)
- `INITRAMFS_IMAGE = ""` and `IMAGE_BOOT_FILES` without an initramfs entry.
  Disabling the KR260 initramfs avoids a cyclic dependency between the
  Xilinx initramfs image (which includes kernel modules) and the kernel
  initramfs bundle. The resulting `.wic` has a vfat boot partition plus an
  ext4 root partition, and the documented flow boots rootfs from SD while
  loading `Image`, `system.dtb`, and `boot.scr` over TFTP.

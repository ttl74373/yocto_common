# KR260 target files

Quick reference for the AMD/Xilinx Kria KR260 debut target.

- Machine: `k26-smk-kr`
- Yocto manifest: `rel-v2024.2`
- Image: `core-image-minimal` (with SSH, Python 3, NFS utilities, `mpsoc-hello`,
  `mpsoc-dma`, and `mpsoc-webserver` added by the config fragment)
- PL scripts: `mpsoc/pl/kr260/scripts/`
- XSA: `mpsoc/pl/kr260/scripts/design_1_wrapper.xsa`
- PL bitstream: `system.bit` (extracted from the XSA; placed in the `.wic`
  boot partition and the TFTP directory; also embedded in `BOOT.bin`)
- QSPI boot firmware: `boot.bin` from `mpsoc_bootbin kr260`
  (`FSBL` + `PMUFW` + bitstream + `ATF` + `U-Boot`)
- U-Boot templates: `boot/cmd.scr` (TFTP kernel/DTB/bitstream + SD root),
  `boot/cmd-nfs.scr` (NFS root). The Yocto boot partition's `boot.scr` is also
  overridden by `meta-mpsoc` to attempt loading `system.bit` with `fpga loadb`
  before booting Linux (best-effort if `boot.bin` already configured PL).
- TFTP/netboot directory: `/var/lib/tftpboot/Kria_KR260_yocto`
  (`MPSOC_NETBOOT_DIR`; rebuilt artifacts are published automatically). The
  shared TFTP root stays `/var/lib/tftpboot`; KR260 U-Boot paths use the
  `MPSOC_TFTP_PATH_PREFIX` default `Kria_KR260_yocto/`, so other devices can use
  the same `tftpd-hpa` server. Set `MPSOC_TFTP_PATH_PREFIX=""` only if tftpd is
  rooted directly at `/var/lib/tftpboot/Kria_KR260_yocto`.
- NFS directory: `/srv/nfs/kr260_rootfs`
- Netboot host setup: `MPSOC_HOST_TFTP_IP=<host-ip> mpsoc_pxe_server kr260`
  (router DHCP for the board; TFTP + NFS services)
- Board hostname: `k26-smk-kr.local` by default (mDNS via `avahi-daemon` in
  the image). Override with `MPSOC_BOARD_HOST=<hostname-or-ip>` (for example
  `k26-smk-kr` for router DHCP DNS).
- Board IP: static fallback `192.168.0.50`; Linux normally gets a router DHCP
  address (`MPSOC_BOARD_IP` is still used for U-Boot fallback/NFS defaults).
- SSH: `root` with a blank password (Dropbear starts with `-B`; press Enter)
- Serial: `/dev/ttyUSB1`
- Ethernet: connect to the lower-right port (upper port did not work in testing)

## PL address map

| Block | Address | Notes |
| --- | --- | --- |
| AXI GPIO | `0x80000000` | Existing board PMOD GPIO |
| AXI INTC | `0x80010000` | Existing interrupt controller |
| `example_vhdl_module` | `0x80020000` | Magic `0x4D50534F` at offset 0; 7 scratch regs (offsets 4..0x1C); free-running loadable counter at offset `0x20` (index 8); DT node from the XSA plus the shared `example_vhdl_module.dtso` overlay (`xlnx,num-regs = <9>`, `generic-uio` / `linux,uio-name = "example_vhdl_module"`) |
| UIO device | `/dev/uioN` | `uio_pdrv_genirq` binds the register block via `generic-uio`; `/dev/mem` is only a debug fallback |
| Webserver GUI | `http://<board-ip>:8080/` | `mpsoc-webserver.service` controls the `example_vhdl_module` registers |
| AXI DMA | `0x80030000` | Simple mode, 64-bit MM/stream, MM2S -> S2MM loopback |

## Common commands

```bash
source setupProj.sh
mpsoc_status kr260
mpsoc_pl kr260
mpsoc_build_all kr260
mpsoc_bootbin kr260
mpsoc_sd kr260                              # local SD boot from .wic
mpsoc_boot_status kr260                     # show ready boot artifacts
mpsoc_boot kr260 local                      # switch card to local SD boot
mpsoc_boot kr260 netboot                    # switch card to TFTP + NFS root
mpsoc_kr260_provision kr260                 # one-time first bring-up (old/locked QSPI)
mpsoc_qspi kr260 /media/$USER/boot          # routine QSPI update after new firmware
mpsoc_board kr260
mpsoc_hello kr260
mpsoc_counter kr260 --load 0x1000 --iterations 5
mpsoc_webserver kr260 --open
mpsoc_webserver_test kr260
mpsoc_pxe_server kr260                      # one-time host TFTP+NFS setup
mpsoc_netboot kr260                         # publish + print U-Boot boot steps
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
  initramfs bundle. The resulting `.wic` has a vfat boot partition (containing
  `Image`, `system.dtb`, `system.bit`, and `boot.scr`) plus an ext4 root
  partition. The boot script tries to program the PL `system.bit` before booting
  Linux, because the device tree enables the PL AXI nodes and accessing them
  with an unprogrammed/mismatched PL hangs the PS AXI bus. The same bitstream is
  embedded in the QSPI `BOOT.bin` built by `mpsoc_bootbin`; the matching
  2024.2 FSBL/PMUFW is required because the 2022.1 factory QSPI firmware uses a
  different PS clock plan and causes an `SError` (e.g. `xintc_read` at
  `0x80010000`) when Linux probes PL.

## Working bring-up flow (verified on KR260)

1. Build everything on the host:

   ```bash
   source setupProj.sh
   mpsoc_build_all kr260
   ```

   This builds the PL/XSA, the Yocto image, and `boot.bin` (QSPI boot firmware),
   then publishes netboot artifacts (kernel, DTB, bitstream, `boot.scr` for NFS
   root, `boot-sd.scr`, rootfs tarball, and staged `boot.bin`/`qspi_update.bin`)
   to the netboot/TFTP directory.

2. Write the SD/USB `.wic` image (boot files + ext4 rootfs):

   ```bash
   mpsoc_sd kr260                 # SD-local boot from the .wic
   mpsoc_sd kr260 --netboot       # seed the card to network boot (NFS root)
   mpsoc_sd kr260 --update-boot   # update boot.scr only on an existing card
   ```

3. Provision the board once with the prompted rescue flow (old/locked QSPI
   firmware or first bring-up). KR260 factory QSPI has locked Image Selector/
   Golden/Catch/Recovery sectors and writable Image A/B slots. This stages a
   PL-disabled rescue DTB that keeps the QSPI partition table, the normal
   `boot.scr`/`Image`/`system.dtb`/`system.bit`, `boot.bin`, and
   `flash_unlock`/`flashcp` on the boot partition; prompts you to move the card
   to the KR260 and power-cycle; then drives the serial console to write
   `boot.bin` to the Image A partition (`/dev/mtd5`), restore the new DTB,
   reset (power-cycle if the old firmware hangs at reboot), and verify the PL
   device tree.

   ```bash
   mpsoc_kr260_provision kr260
   # or: mpsoc_kr260_provision kr260 /media/$USER/boot
   ```

   The board should then boot Linux to a login prompt (and obtain an IP address).

4. SSH in (blank root password, just press Enter):

   ```bash
   ssh root@192.168.1.179       # use the board's actual IP; default profile is 192.168.0.50
   ```

5. Run the PL hello-world test from the host:

   ```bash
   mpsoc_hello kr260
   ```

   Expected: AXI-Lite and AXI-DMA loopback both PASS and `RESULT: PASS`.

6. For later updates after the board is on the 2024.2 firmware, use the normal
   one-touch QSPI update instead of provisioning:

   ```bash
   mpsoc_bootbin kr260
   mpsoc_qspi kr260 /media/$USER/boot
   ```

## Network boot development flow

To iterate without flashing QSPI or the SD rootfs every time:

```bash
export MPSOC_HOST_TFTP_IP=192.168.1.219   # your host's stable IP
mpsoc_pxe_server kr260                    # prompt-driven tftpd-hpa + NFS setup
mpsoc_netboot kr260                       # publish artifacts + print boot steps
```

The board obtains its IP from the router DHCP; the generated `boot.scr` runs
`dhcp`, fetches `Kria_KR260_yocto/system.bit`, `Kria_KR260_yocto/Image`, and
`Kria_KR260_yocto/system.dtb` from `MPSOC_HOST_TFTP_IP` via TFTP, programs the
PL, and mounts `/srv/nfs/kr260_rootfs` over NFS. `boot-sd.scr` is the SD-root
fallback. Existing `/etc/exports` and other files under `/var/lib/tftpboot`
are left intact so another TFTP-booting device can share the server.

Interrupt U-Boot with Enter for manual network boot:

```text
setenv serverip 192.168.1.219
dhcp
setenv serverip 192.168.1.219
tftpboot 0x20000000 Kria_KR260_yocto/boot.scr
source 0x20000000
```

Or copy the published `boot.scr` (or `boot-sd.scr`) to the FAT boot partition
and power-cycle. After that, rebuild with `mpsoc_yocto_build kr260` (or
`mpsoc_build_all kr260`) and power-cycle; no image reflash is needed. Existing
NFS exports are refreshed from the new rootfs tarball after confirmation
(`MPSOC_NFS_AUTO_REFRESH=0` skips the refresh; `MPSOC_ASSUME_YES=1` automates
it). QSPI/SD recovery remains unchanged.

## QSPI boot firmware update

The QSPI flash must contain a `BOOT.bin` built from the same XSA as the Linux
DTB/bitstream. Build it with `mpsoc_bootbin kr260`:

```text
~/kr260_yocto/build/tmp/deploy/images/k26-smk-kr/boot.bin
```

The deploy-dir files are symlinks; copy them with `cp -L`. The current
`boot.bin` is 9,611,608 bytes (`0x92A958`).

**One-touch update (recommended):**

```bash
mpsoc_qspi kr260 /media/$USER/boot    # boot partition mounted; path can be omitted if label "boot" auto-mounts
```

This copies `Image`, `system.dtb`, `system.bit`, the current `boot.scr`, stages
`boot.bin` as `qspi_update.bin` on the boot partition, syncs, and offers to
unmount it. On KR260 factory QSPI only the Image A/B slots are writable; the
Image Selector/Golden/Catch and Recovery sectors are locked by the flash's
nonvolatile sector lock bits. Power-cycle the board: `boot.scr` writes
`qspi_update.bin` to the Image A slot (`sf erase 0x200000 0xd00000` then
`sf write 0x10000000 0x200000`), deletes the marker with `fatrm`, and resets.
The second boot uses the new 2024.2 firmware and boots Linux normally. Do not
interrupt the QSPI write. Subsequent boots skip the update because the marker
is gone.

**If `sf erase` fails with `Attempted to modify a protected sector`** (old
2022.1 firmware / locked QSPI flash), run the prompted rescue flow instead:

```bash
mpsoc_kr260_provision kr260
```

It stages a PL-disabled rescue DTB (keeping the Kria QSPI partition table),
`boot.bin`, and `flash_unlock`/`flashcp` on the card, prompts you to move the
card to the KR260 and power-cycle, then drives the serial console to write
`boot.bin` to the writable Image A slot:

```text
MTD=$(sed -n 's/^\(mtd[0-9]*\):.*"Image A (FSBL, PMU, ATF, U-Boot)".*/\1/p' /proc/mtd | head -n1)
flash_unlock -u /dev/$MTD
flashcp -v /mnt/boot.bin /dev/$MTD
```

It restores the new DTB, resets (power-cycle if the old 2022.1 firmware hangs at
`reboot`), and verifies that Linux comes up with the PL device tree. Do not try
to erase whole `/dev/mtd0` or offset 0: those sectors are protected by the
flash's nonvolatile sector lock bits. `mtd-utils` is included in the image, and the binaries are also
staged onto the boot partition so older rootfs images work.

**Manual U-Boot alternative:**

```text
usb start
fatload usb 0:1 0x10000000 qspi_update.bin
sf probe 0 0 0
sf protect unlock 0 0x4000000
sf erase 0x200000 0xd00000
sf write 0x10000000 0x200000 ${filesize}
fatrm usb 0:1 qspi_update.bin
reset
```

Use `mmc 1:1` instead of `usb 0:1` if booting from the SD slot. Rebuild and
reflash QSPI whenever the XSA, FSBL, PMUFW, or U-Boot changes. The new U-Boot
scans USB (`usb0`..`usb4`) for `boot.scr` on a KR260 and boots the kernel/DTB
from the FAT boot partition with root=`/dev/sda2` (USB) or `/dev/mmcblk1p2`
(SD).

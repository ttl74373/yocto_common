# KR260 target files

Board-specific reference for the AMD/Xilinx Kria KR260 target. Generic build,
boot, and test procedures live in the root docs:
[`doc/getting_started.md`](../../../doc/getting_started.md),
[`doc/build.md`](../../../doc/build.md), [`doc/boot.md`](../../../doc/boot.md),
and [`doc/testing.md`](../../../doc/testing.md).

## Quick reference

| Item | Value |
| --- | --- |
| Profile | `mpsoc/ps/kr260/profile.sh` |
| System | `mpsoc_demo` (`mpsoc/systems/mpsoc_demo/system.conf`) |
| PL scripts | `mpsoc/pl/kr260/scripts/` |
| Machine | `k26-smk-kr` |
| Yocto manifest | `https://github.com/Xilinx/yocto-manifests.git` branch `rel-v2024.2` |
| Yocto build dir | `~/kr260_yocto` |
| Image | `core-image-minimal` (SSH, Python 3, NFS utilities, `mpsoc-hello`, `mpsoc-dma`, `mpsoc-webserver`) |
| XSA | `mpsoc/pl/kr260/scripts/design_1_wrapper.xsa` |
| PL bitstream | `system.bit` (extracted from the XSA; placed in the `.wic` boot partition and TFTP directory; also embedded in `BOOT.bin`) |
| QSPI boot firmware | `boot.bin` from `create_bootbin kr260` (`FSBL` + `PMUFW` + bitstream + `ATF` + `U-Boot`) |
| U-Boot templates | `boot/cmd.scr` (TFTP kernel/DTB/bitstream + SD root), `boot/cmd-nfs.scr` (NFS root) |
| TFTP/netboot dir | `/var/lib/tftpboot/Kria_KR260_yocto` (`MPSOC_NETBOOT_DIR`; auto-published after builds) |
| NFS export | `/srv/nfs/kr260_rootfs` |
| Netboot host setup | `MPSOC_HOST_TFTP_IP=<host-ip> pxe_server kr260` (router DHCP for the board; TFTP + NFS services) |
| Board hostname | `kr260.local` by default (mDNS via `avahi-daemon`). Override with `MPSOC_BOARD_HOST=<hostname-or-ip>` |
| Board IP | Static fallback `192.168.0.50`; Linux normally gets a router DHCP address (`MPSOC_BOARD_IP` is still used for U-Boot fallback/NFS defaults) |
| Host/TFTP IP | `192.168.0.100` (profile default; set `MPSOC_HOST_TFTP_IP` for network boot) |
| SSH | `root` with a blank password (Dropbear starts with `-B`; press Enter) |
| Serial | `/dev/ttyUSB1` |
| Ethernet | Connect to the lower-right port (upper port did not work in testing) |
| First-time provisioning | `kr260_provision kr260` (PL-disabled rescue Linux writes `boot.bin` to the writable Image A QSPI slot, restores DTB, resets/power-cycles) |

## PL address map

| Block | Address | Notes |
| --- | --- | --- |
| AXI GPIO | `0x80000000` | Existing board PMOD GPIO |
| AXI INTC | `0x80010000` | Existing interrupt controller |
| `my_module` | `0x80020000` | Magic `0x4D50534F` at offset 0; 7 scratch regs (offsets 4..0x1C) + loadable counter (offset 0x20); DT node from XSA + `my_module.dtso` overlay (`xlnx,num-regs = <9>`) |
| Webserver GUI | `http://<board-ip>:8080/` | `mpsoc-webserver.service` controls the `my_module` registers |
| AXI DMA | `0x80030000` | Simple mode, 64-bit MM/stream, MM2S -> S2MM loopback |

## Common commands

```bash
source setupProj.sh
status kr260
build_pl kr260
build_all kr260
create_bootbin kr260
sd kr260                              # local SD boot from .wic
boot_status kr260                     # show ready boot artifacts
boot kr260 local                      # switch card to local SD boot
boot kr260 netboot                    # switch card to TFTP + NFS root
kr260_provision kr260                 # one-time first bring-up (old/locked QSPI)
qspi kr260 /media/$USER/boot          # routine QSPI update after new firmware
board kr260
hello kr260
webserver kr260 --open
webserver_test kr260
pxe_server kr260                      # one-time host TFTP+NFS setup
netboot kr260                         # publish + print U-Boot boot steps
```

## Yocto configuration notes

The KR260 target fragment (`conf/mpsoc-target.conf.in`) sets:

- `MACHINE = "k26-smk-kr"`
- `MPSOC_XSA_PATH` = the local `design_1_wrapper.xsa` built by `build_pl`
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
  embedded in the QSPI `BOOT.bin` built by `create_bootbin`; the matching
  2024.2 FSBL/PMUFW is required because the 2022.1 factory QSPI firmware uses a
  different PS clock plan and causes an `SError` (e.g. `xintc_read` at
  `0x80010000`) when Linux probes PL.

## Bring-up and provisioning

Follow [`doc/getting_started.md`](../../../doc/getting_started.md) for the full
build/boot/test flow. KR260-specific notes:

- **First-time setup on a new/old KR260 (once per board):** after writing the SD
  card, use the prompted provisioning flow. It handles boards whose QSPI has
  old/locked firmware and cannot be erased by the old U-Boot:

  ```bash
  source setupProj.sh
  kr260_provision kr260              # or: kr260_provision kr260 /media/$USER/boot
  ```

  It stages a PL-disabled rescue DTB that keeps the Kria QSPI partition table,
  `boot.bin`, and `flash_unlock`/`flashcp` on the boot partition (plus the normal
  `boot.scr`/`Image`/`system.dtb`/`system.bit`), then prompts you to move the
  card to the KR260, connect serial, and power-cycle. It drives the serial
  console to boot rescue Linux with PL disabled, write `boot.bin` to the
  writable Image A partition (`/dev/mtd5`) with `flashcp`, restore the normal
  DTB, reset (power-cycle if the old firmware hangs at reboot), and verify the
  PL device tree is present.

- **Subsequent QSPI updates (after the board runs 2024.2 firmware):** mount the
  FAT boot partition and use the normal one-touch update:

  ```bash
  create_bootbin kr260
  qspi kr260 /media/$USER/boot       # or omit the path to auto-detect label "boot"
  ```

  `qspi` copies `Image`, `system.dtb`, `system.bit`, the current `boot.scr`,
  stages `boot.bin` as `qspi_update.bin` in the boot partition, syncs, and offers
  to unmount the boot partition. On power-cycle the boot script finds
  `qspi_update.bin`, writes it to QSPI, deletes the marker, and resets. The
  second boot uses the new firmware and boots Linux normally. Do not remove
  power during the QSPI write. If `sf erase` fails with a protected-sector
  error, use `kr260_provision kr260` instead.

- **Manual U-Boot alternative:** copy `boot.bin` to the FAT boot partition
  (using `cp -L` or the `qspi` files), interrupt U-Boot with Enter, and run:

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

  Use `mmc 1:1` instead of `usb 0:1` if booting from the SD slot. `0xd00000`
  (13 MiB) is the writable Image A slot size at offset `0x200000`; factory QSPI
  Image Selector/Golden/Catch/Recovery sectors are locked by nonvolatile sector
  lock bits, so only Image A/B slots are writable. Rebuild and reflash QSPI
  whenever the XSA, FSBL, PMUFW, or U-Boot changes.

## Network boot development flow

To iterate without flashing QSPI or the SD rootfs every time:

```bash
export MPSOC_HOST_TFTP_IP=192.168.1.219   # your host's stable IP
pxe_server kr260                    # prompt-driven tftpd-hpa + NFS setup
netboot kr260                       # publish artifacts + print boot steps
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
and power-cycle. After that, rebuild with `build_yocto_project kr260` (or
`build_all kr260`) and power-cycle; no image reflash is needed. Existing
NFS exports are refreshed from the new rootfs tarball after confirmation
(`MPSOC_NFS_AUTO_REFRESH=0` skips the refresh; `MPSOC_ASSUME_YES=1` automates
it). QSPI/SD recovery remains unchanged. See
[`doc/boot.md`](../../../doc/boot.md) for the full boot-method comparison and
[`doc/design/pxeboot.md`](../../../doc/design/pxeboot.md) for the network-boot
design rationale.

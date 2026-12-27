# Reference

Target and environment-variable quick reference. Combines `targets.md`, `available_targets.md`, and `useful_overrides.md`.

## Targets quick reference

### KR260 (implemented)

| Item | Value |
| --- | --- |
| Target wrapper | `mpsoc/ps/images/mpsoc_0_top/kr260/` (`profile.sh`, `conf/`, `boot/`) |
| Image | `mpsoc_0_top` (`mpsoc/ps/images/mpsoc_0_top/image.conf`) |
| Modules | `my_module` (`mpsoc/ps/modules/my_module/module.json`) |
| PL image wrapper | `mpsoc/pl/images/mpsoc_0_top/kr260/` (`scripts/syn_par.tcl`, `src/mpsoc_0_top_kr260.vhd`) |
| PL top module | `mpsoc/pl/modules/mpsoc_0_top/rtl/mpsoc_0_top.vhd` |
| Machine | `k26-smk-kr` |
| Yocto manifest | `https://github.com/Xilinx/yocto-manifests.git` branch `rel-v2024.2` |
| Yocto build dir | `~/kr260_yocto` |
| Image | `core-image-minimal` |
| XSA output | `mpsoc/pl/images/mpsoc_0_top/kr260/scripts/mpsoc_0_top_kr260.xsa` |
| PL bitstream | `system.bit` (extracted from the XSA, deployed to boot partition and TFTP; also embedded in `boot.bin`) |
| QSPI boot firmware | `boot.bin` from `create_bootbin kr260` (FSBL/PMUFW/bitstream/ATF/U-Boot), ~9.6 MB; update QSPI when XSA changes |
| Yocto conf template | `mpsoc/ps/images/mpsoc_0_top/kr260/conf/mpsoc-target.conf.in` |
| XSA wiring | `MPSOC_XSA_PATH` + `meta-mpsoc` `external-hdf` override, `mpsoc-bitstream` recipe (`system.bit` + `virtual/bitstream`) |
| Boot script | `meta-mpsoc` overrides `u-boot-xlnx-scr` to attempt `fpga loadb` before `booti` (best-effort if `boot.bin` already configured PL) |
| Initramfs | Disabled (`INITRAMFS_IMAGE = ""`) for the SD-rootfs + TFTP boot flow |
| TFTP/netboot dir | `/var/lib/tftpboot/Kria_KR260_yocto` (`MPSOC_NETBOOT_DIR`; auto-published after builds) |
| Netboot host | `pxe_server kr260` (TFTP + NFS); router DHCP; set `MPSOC_HOST_TFTP_IP` |
| NFS export | `/srv/nfs/kr260_rootfs` |
| Board IP (U-Boot) | `192.168.0.50`; Linux may get DHCP (observed `192.168.1.179`), override with `MPSOC_BOARD_IP` |
| Host/TFTP IP | `192.168.0.100` |
| SSH login | `root`, blank password (Dropbear `-B`; press Enter) |
| First-time provisioning | `kr260_provision kr260` (PL-disabled rescue Linux writes `boot.bin` to the writable Image A QSPI slot, restores DTB, resets/power-cycles) |
| Serial | `/dev/ttyUSB1` |
| Ethernet port quirk | Use the lower-right port; upper port did not work in testing |
| Boot media quirk | New U-Boot scans USB (`usb0`..`usb4`) on KR260 for `boot.scr`; update QSPI `boot.bin` from the same XSA (`qspi kr260` stages a one-touch `qspi_update.bin` written to the Image A slot) or Linux panics with SError in `xintc_read` |
| AXI-Lite regs | `0x80020000` (`my_module`; generated overlay from `module.json` + profile base/size) |
| Register GUI | `http://<board-ip>:8080/` (`mpsoc-webserver.service`) |
| AXI DMA control | `0x80030000` |
| DMA device | `/dev/mpsoc_dma` |

See `mpsoc/ps/images/mpsoc_0_top/kr260/README.md`.

### ZCU102 (planned)

Placeholder profile: `mpsoc/ps/images/mpsoc_0_top/zcu102/profile.sh` (`MPSOC_IMPLEMENTED=0`).
No PL scripts, Yocto machine config, or hello-world address map yet.

### Genesys ZU-5EV (planned)

Placeholder profile: `mpsoc/ps/images/mpsoc_0_top/genesyszuev5/profile.sh` (`MPSOC_IMPLEMENTED=0`).
No PL scripts, Yocto machine config, or hello-world address map yet.

## Targets

| Target | Status | Instructions |
| --- | --- | --- |
| KR260 | Implemented | [PS target README](../mpsoc/ps/images/mpsoc_0_top/kr260/README.md), [PL README](../mpsoc/pl/images/mpsoc_0_top/kr260/README.md) |
| ZCU102 | Planned | [PS target README](../mpsoc/ps/images/mpsoc_0_top/zcu102/README.md), [PL README](../mpsoc/pl/images/mpsoc_0_top/zcu102/README.md) |
| Genesys ZU-5EV | Planned | [PS target README](../mpsoc/ps/images/mpsoc_0_top/genesyszuev5/README.md), [PL README](../mpsoc/pl/images/mpsoc_0_top/genesyszuev5/README.md) |

`ci <target>` is a local host-side check only and currently works for
implemented targets (`kr260`); planned targets fail target selection until
implemented, and no hosted CI workflow is configured.

Also see [`doc/targets.md`](targets.md) for the target summary,
[`doc/architecture.md`](architecture.md) for how modules/images/targets fit
together, and [`doc/modules.md`](modules.md) for the module/image philosophy. The KR260
requires a matching QSPI `BOOT.bin` built with `create_bootbin kr260`; see
[`mpsoc/ps/images/mpsoc_0_top/kr260/README.md`](../mpsoc/ps/images/mpsoc_0_top/kr260/README.md) and
[`doc/setup.md`](setup.md) step 5.

## Useful overrides

| Variable | Purpose |
| --- | --- |
| `MPSOC_IMAGE` | Image composition selected by target wrapper profile (default `mpsoc_0_top`) |
| `MPSOC_MODULES` | Explicit module list override (defaults to image's `MPSOC_IMAGE_MODULES`) |
| `MPSOC_PL_MODULES_DIR` | Override PL modules directory (default `mpsoc/pl/modules`) |
| `MPSOC_PS_MODULES_DIR` | Override PS modules directory (default `mpsoc/ps/modules`) |
| `MPSOC_IMAGES_DIR` | Override PS images directory (default `mpsoc/ps/images`) |
| `MPSOC_PL_IMAGES_DIR` | Override PL images directory (default `mpsoc/pl/images`) |
| `MPSOC_IMAGE_TOP` | Target-agnostic PL top module name for an image (default `mpsoc_0_top`) |
| `MPSOC_AXI_LITE_BASE` | Board/image AXI-Lite base used to render/validate module DT overlays (KR260 default `0x80020000`) |
| `MPSOC_AXI_LITE_SIZE` | Board/image AXI-Lite aperture size (KR260 default `0x10000`) |
| `MPSOC_PL_CLOCK_HZ` | Board PL clock validated against module VHDL `FREQ_HZ` (KR260 default `99999000`) |
| `MPSOC_YOCTO_DIR` | Yocto build area (default set by target profile) |
| `MPSOC_BOARD_HOST` | Hostname/address used by SSH/webserver helpers (default mDNS name `kr260.local`; override with the bare router-DNS hostname or an IP) |
| `MPSOC_BOARD_IP` | Board IP used for static U-Boot fallback and NFS subnet defaults (profile default `192.168.0.50`) |
| `MPSOC_BOARD_USER` | SSH user for board helpers (default `root`, blank password) |
| `MPSOC_XSA_FILE` | Reuse an existing XSA instead of building PL |
| `MPSOC_BITSTREAM_NAME` | Bitstream filename deployed to boot partition/TFTP (default `system.bit`) |
| `MPSOC_BITSTREAM_ADDR` | U-Boot load address for the bitstream (default `0x04000000`) |
| `MPSOC_BOOT_MOUNT` | Mount point of the FAT boot partition for `qspi` auto-detection |
| `MPSOC_QSPI_UPDATE_NAME` | Marker filename the boot script watches for (default `qspi_update.bin`) |
| `MPSOC_QSPI_ERASE_SIZE` | QSPI bytes erased/written for `boot.bin` in the Image A slot (default `0xd00000`, 13 MiB) |
| `MPSOC_QSPI_UPDATE_OFFSET` | QSPI offset of the writable Image A slot (default `0x200000`) |
| `MPSOC_QSPI_FLASH_SIZE` | QSPI flash size used for `sf protect unlock` (default `0x4000000`, 64 MiB; does not unlock nonvolatile sector locks) |
| `MPSOC_QSPI_RECOVER_LOG` | Serial transcript path for `kr260_provision` (default `/tmp/kr260_provision.log`) |
| `MPSOC_RECOVER_TIMEOUT` | Serial login/flash timeout in seconds for `kr260_provision` (default `240`) |
| `MPSOC_MTD_UTILS_DIR` | Override directory containing `flash_unlock`/`flashcp` for rescue staging |
| `MPSOC_RECOVER_STAGE_ONLY=1` | Stage rescue files only, without the serial/power-cycle flow (testing) |
| `MPSOC_TFTP_DIR` | Host TFTP output directory (use a writable path to avoid `sudo`) |
| `MPSOC_NETBOOT_DIR` | Network-boot artifact directory (defaults to `MPSOC_TFTP_DIR`) |
| `MPSOC_TFTP_PATH_PREFIX` | Subdirectory prefix used in U-Boot TFTP paths (KR260 default `Kria_KR260_yocto/`); set empty if tftpd root is `MPSOC_NETBOOT_DIR` directly |
| `MPSOC_HOST_TFTP_IP` | Host TFTP/NFS server IP used by the U-Boot network boot scripts |
| `MPSOC_NFS_AUTO_REFRESH` | Set `0` to skip prompted NFS root refresh during artifact publish (default `1`) |
| `MPSOC_NFS_EXPORT_SUBNET` | NFS `/etc/exports` client subnet (default derived from `MPSOC_HOST_TFTP_IP`) |
| `MPSOC_NFS_EXPORT_DIR` | Host NFS root directory |
| `MPSOC_SD_DEV=/dev/sdX` | Non-interactive SD target (still requires `MPSOC_ASSUME_YES=1`) |
| `MPSOC_NONINTERACTIVE=1` | Prefer defaults/no prompts |
| `MPSOC_ASSUME_YES=1` | Auto-confirm prompt-driven actions (use carefully) |
| `MPSOC_CLEAN_HEADERS=1` | Run `bitbake -c cleanall linux-libc-headers` before building |
| `MPSOC_TAR_BIN=/path/to/tar` | Use a specific host `tar` binary for BitBake (legacy tar for pseudo 1.9.0 compatibility) |
| `MPSOC_WEBSERVER_PORT` | Target `mpsoc-webserver` port used by profile/UI helpers (default `8080`) |
| `MPSOC_AXI_LITE_REG_COUNT` | Number of 32-bit registers in `my_module` (default `9`; also from `module.json`) |
| `MPSOC_DT_ROOT` | Device-tree root used by the Python register helpers (default `/proc/device-tree`) |

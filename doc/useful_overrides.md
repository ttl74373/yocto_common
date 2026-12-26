# Useful overrides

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

# Targets

| Target | Status | Instructions |
| --- | --- | --- |
| KR260 | Implemented | [PS target README](../mpsoc/ps/kr260/README.md), [PL README](../mpsoc/pl/kr260/README.md) |
| Genesys ZU-5EV | Planned | [PS target README](../mpsoc/ps/genesyszuev5/README.md), [PL README](../mpsoc/pl/genesyszuev5/README.md) |

Also see [`doc/architecture.md`](architecture.md) for how modules/systems/targets
fit together, and [`doc/modules.md`](modules.md) for the module/system
philosophy. The KR260 requires a matching QSPI `BOOT.bin` built with
`create_bootbin kr260`; see
[`mpsoc/ps/kr260/README.md`](../mpsoc/ps/kr260/README.md) and
[`doc/getting_started.md`](getting_started.md) step 5.

## KR260 (implemented)

| Item | Value |
| --- | --- |
| Profile | `mpsoc/ps/kr260/profile.sh` |
| System | `mpsoc_demo` (`mpsoc/systems/mpsoc_demo/system.conf`) |
| Modules | `my_module` (`mpsoc/modules/my_module/module.json`) |
| PL scripts | `mpsoc/pl/kr260/scripts/` |
| Machine | `k26-smk-kr` |
| Yocto manifest | `https://github.com/Xilinx/yocto-manifests.git` branch `rel-v2024.2` |
| Yocto build dir | `~/kr260_yocto` |
| Image | `core-image-minimal` |
| XSA output | `mpsoc/pl/kr260/scripts/design_1_wrapper.xsa` |
| PL bitstream | `system.bit` (extracted from the XSA, deployed to boot partition and TFTP; also embedded in `boot.bin`) |
| QSPI boot firmware | `boot.bin` from `create_bootbin kr260` (FSBL/PMUFW/bitstream/ATF/U-Boot), ~9.6 MB; update QSPI when XSA changes |
| Yocto conf template | `mpsoc/ps/kr260/conf/mpsoc-target.conf.in` |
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

See [`mpsoc/ps/kr260/README.md`](../mpsoc/ps/kr260/README.md) for board-specific
setup, boot, and provisioning details.

## Genesys ZU-5EV (planned)

Placeholder profile: `mpsoc/ps/genesyszuev5/profile.sh` (`MPSOC_IMPLEMENTED=0`).
No PL scripts, Yocto machine config, or hello-world address map yet.

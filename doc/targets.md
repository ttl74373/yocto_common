# Targets quick reference

## KR260 (implemented)

| Item | Value |
| --- | --- |
| Profile | `mpsoc/ps/kr260/profile.sh` |
| PL scripts | `mpsoc/pl/kr260/scripts/` |
| Machine | `k26-smk-kr` |
| Yocto manifest | `https://github.com/Xilinx/yocto-manifests.git` branch `rel-v2024.2` |
| Yocto build dir | `~/kr260_yocto` |
| Image | `core-image-minimal` |
| XSA output | `mpsoc/pl/kr260/scripts/design_1_wrapper.xsa` |
| Yocto conf template | `mpsoc/ps/kr260/conf/mpsoc-target.conf.in` |
| XSA wiring | `MPSOC_XSA_PATH` + `meta-mpsoc` `external-hdf` bbappend overrides `HDF_URI` |
| Initramfs | Disabled (`INITRAMFS_IMAGE = ""`) for the SD-rootfs + TFTP boot flow |
| TFTP dir | `/var/lib/tftpboot/Kria_KR260_yocto` |
| NFS export | `/srv/nfs/kr260_rootfs` |
| Board IP (U-Boot) | `192.168.0.50` |
| Host/TFTP IP | `192.168.0.100` |
| Serial | `/dev/ttyUSB1` |
| Ethernet port quirk | Use the lower-right port; upper port did not work in testing |
| AXI-Lite regs | `0x80020000` (`mpsoc_axi_regs`) |
| AXI DMA control | `0x80030000` |
| DMA device | `/dev/mpsoc_dma` |

See `mpsoc/ps/kr260/README.md`.

## ZCU102 (planned)

Placeholder profile: `mpsoc/ps/zcu102/profile.sh` (`MPSOC_IMPLEMENTED=0`).
No PL scripts, Yocto machine config, or hello-world address map yet.

## Genesys ZU-5EV (planned)

Placeholder profile: `mpsoc/ps/genesyszuev5/profile.sh` (`MPSOC_IMPLEMENTED=0`).
No PL scripts, Yocto machine config, or hello-world address map yet.

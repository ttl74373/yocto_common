# KR260 setup, build, boot, and hello-world test (ELI5)

This guide assumes you are on the Ubuntu workstation, in the `yocto_common`
repository root, and have a KR260 board with a Xilinx/Vivado 2024.2 install.

Think of the flow in four big steps:

1. Build the FPGA hardware design (PL) and make an `.xsa` file.
2. Build Linux (Yocto) using that `.xsa`.
3. Put the Linux disk image on an SD card.
4. Boot the board and run the hello-world test that proves Linux can talk to the FPGA.

The scripts do the repetitive parts and ask before doing anything destructive.

## 0. Load the build commands

```bash
source setupProj.sh
mpsoc_help
```

The commands are bash functions loaded into your current shell. If you open a
new terminal, run `source setupProj.sh` again.

## 1. Host software and Xilinx tools

The help target is `/opt/Xilinx/Vivado/2024.2/settings64.sh`. If your Vivado is
somewhere else, edit `MPSOC_XILINX_TOOLS_PATH` in
`mpsoc/ps/kr260/profile.sh` (or export it before building).

Install host packages and the Google `repo` tool:

```bash
mpsoc_deps
```

This installs the normal Yocto host tools plus `mkimage` (`u-boot-tools`) and
`dtc`. You need `sudo` or root for this step.

## 2. Build the PL (FPGA) design and XSA

```bash
mpsoc_pl kr260
```

What this does:

- Sources Vivado 2024.2.
- Runs `mpsoc/pl/kr260/scripts/build_targets.tcl`, which runs `syn_par.tcl`.
- Synthesizes/implementation the KR260 design and writes:
  `mpsoc/pl/kr260/scripts/design_1_wrapper.xsa`.

The design includes:

- Existing KR260 PS + GPIO + interrupt controller setup.
- `mpsoc_axi_regs` AXI-Lite register block at `0x80020000` (magic register plus
  seven scratch registers for the software write/read/verify test).
- AXI DMA in simple mode at `0x80030000`, MM2S -> stream loopback -> S2MM,
  using AXI-MM through PS `S_AXI_HP0_FPD`.

If you already have a working `.xsa`, skip this step and point the scripts at it:

```bash
export MPSOC_XSA_FILE=/path/to/your/design_1_wrapper.xsa
```

## 3. Get and configure the Yocto source tree

Download the Xilinx Yocto layers (one-time, large):

```bash
mpsoc_repo kr260
```

This initializes `~/kr260_yocto` with the Xilinx `rel-v2024.2` manifest and
runs `repo sync`. Override the directory with `export MPSOC_YOCTO_DIR=...` if
you want it somewhere else.

Configure the build and add the `meta-mpsoc` layer (which contains the
`mpsoc-hello` app and `mpsoc-dma` kernel module recipes):

```bash
mpsoc_configure kr260
```

This generates `conf/mpsoc-local.conf` inside the Yocto build directory from
the templates in `mpsoc/ps/common/conf/` and `mpsoc/ps/kr260/conf/`, and adds a
single `include conf/mpsoc-local.conf` line to `conf/local.conf`. It also runs
`bitbake-layers add-layer` for `mpsoc/ps/common/meta-mpsoc` if needed.

The KR260 target fragment sets:

- `MPSOC_XSA_PATH` to the XSA built in step 2. A `meta-mpsoc` bbappend for
  `external-hdf` overrides the machine's default `HDF_URI` so the Yocto build
  uses this local XSA.
- `INITRAMFS_IMAGE = ""`. The KR260 machine's default initramfs image includes
  kernel modules, which creates a cyclic dependency with the kernel initramfs
  bundle in the Xilinx 2024.2 layers. This flow boots the root filesystem from
  the SD `.wic` image and loads `Image`, `system.dtb`, and `boot.scr` from
  TFTP (or the boot partition), so no initramfs image is needed.
- `IMAGE_BOOT_FILES` without the initramfs entry, leaving `Image`, `boot.scr`,
  and the device trees for the `.wic` boot partition.

## 4. Build the Linux image

```bash
mpsoc_yocto_build kr260
```

This runs `bitbake core-image-minimal` inside `~/kr260_yocto`. A clean build can
take 1.5 to 4 hours. The image includes:

- SSH (`ssh-server-dropbear`)
- Python 3, `devmem2`, NFS utilities
- `mpsoc-hello` (AXI-Lite and AXI-DMA test app)
- `mpsoc-dma` kernel module (autoloaded, creates `/dev/mpsoc_dma`)

If a build hits the known `pseudo/tar` issue on a newer host (`unknown base
path for fd 4` / `Cannot mkdir: Bad address`), the script automatically
switches BitBake hosttools to a cached legacy `tar 1.34` binary. You can also
provide one explicitly with `MPSOC_TAR_BIN=/path/to/tar`. For a stale
`linux-libc-headers` or pseudo state, run with:

```bash
MPSOC_CLEAN_HEADERS=1 mpsoc_yocto_build kr260
```

The output lives in:

```text
${MPSOC_YOCTO_DIR}/build/tmp/deploy/images/${MPSOC_MACHINE}/
# default: ~/kr260_yocto/build/tmp/deploy/images/k26-smk-kr/
```

`MPSOC_MACHINE` for the KR260 profile is `k26-smk-kr`.

## 5. Flash the SD card

```bash
mpsoc_sd kr260
```

The script lists block devices and asks for the SD card device (for example
`/dev/sdb`). It refuses to write to the host root disk, requires an explicit
confirmation, unmounts any mounted SD partitions, writes the `.wic` image with
`dd`, and syncs.

Non-interactive equivalent (be very careful with the device name):

```bash
MPSOC_SD_DEV=/dev/sdX MPSOC_ASSUME_YES=1 mpsoc_sd kr260
```

## 6. Deploy TFTP boot files and boot the board

Optional if you are booting kernel/DTB from SD only; the existing flow uses
TFTP for `Image`, `system.dtb`, and `boot.scr`:

```bash
mpsoc_deploy kr260
```

This builds `boot.scr` from `mpsoc/ps/kr260/boot/cmd.scr` with `mkimage` and
copies it plus `Image` and `system.dtb` into `/var/lib/tftpboot/Kria_KR260_yocto`
(override with `MPSOC_TFTP_DIR`). If that directory is not writable by your
user, the script will use `sudo`; to keep the flow non-interactive, point
`MPSOC_TFTP_DIR` at a user-writable directory that your TFTP server serves.

Board bring-up:

1. Insert the SD card into the KR260.
2. Connect the serial cable and Ethernet. For KR260, use the lower-right
   Ethernet port (the upper port did not work during testing).
3. Open the serial console:

   ```bash
   mpsoc_serial kr260
   # equivalent manual command: sudo minicom -D /dev/ttyUSB1
   ```

4. Power-cycle the board. Press Enter during boot to reach U-Boot if you need
   to adjust network settings. Typical U-Boot commands:

   ```text
   setenv ipaddr 192.168.0.50
   setenv serverip 192.168.0.100
   setenv bootargs "root=/dev/mmcblk1p2 rw rootwait console=ttyPS0,115200 earlycon"
   tftpboot ${kernel_addr_r} Image
   tftpboot ${fdt_addr_r} system.dtb
   booti ${kernel_addr_r} - ${fdt_addr_r}
   ```

   You can also run `mpsoc_board kr260` for this checklist.

5. On the host, set a matching static IP on the Ethernet interface connected to
   the board if needed:

   ```bash
   sudo ip addr add 192.168.0.100/24 dev eth0
   sudo ip link set eth0 up
   ```

   Here the host uses `192.168.0.100` (U-Boot `serverip`) and the board uses
   `192.168.0.50` (U-Boot `ipaddr`). Adjust `mpsoc/ps/kr260/profile.sh` if your
   network differs.

6. Test the network and SSH:

   ```bash
   ping 192.168.0.100
   ssh root@192.168.0.50
   ```

## 7. Run the hello-world test

From the host after Linux is up:

```bash
mpsoc_hello kr260
```

This SSHes to `root@192.168.0.50` and runs:

```text
mpsoc-hello selftest --reg-base 0x80020000 --dma-dev /dev/mpsoc_dma
```

On the board directly, the same command is installed at `/usr/bin/mpsoc-hello`.
Useful options:

```text
mpsoc-hello --help
mpsoc-hello --axi-only --reg-base 0x80020000
mpsoc-hello --dma-only --dma-dev /dev/mpsoc_dma --size 4096
```

Expected result:

```text
>>> AXI-Lite write/read/verify test
...
PASS: AXI-Lite write/read/verify
>>> AXI-DMA stream loopback test
...
PASS: AXI-DMA stream loopback write/read/verify
RESULT: PASS
```

## 8. Optional: NFS root filesystem

For faster development you can mount the root filesystem over NFS instead of SD:

```bash
mpsoc_nfs kr260
```

This installs `nfs-kernel-server` if needed, unpacks the rootfs tarball into
`/srv/nfs/kr260_rootfs` (override with `MPSOC_NFS_EXPORT_DIR`), adds an
`/etc/exports` entry for the board subnet, restarts the service, and installs
the NFS variant of `boot.scr` (from `mpsoc/ps/kr260/boot/cmd-nfs.scr`) into the
TFTP directory.

## 9. One-shot flow

```bash
source setupProj.sh
mpsoc_build_all kr260
```

This runs: PL build -> host dependencies -> repo sync -> Yocto configure/build
-> TFTP deploy. It does not flash the SD card or touch the board; those remain
explicit commands so a mistake does not erase a disk. Already-installed host
dependencies and an existing Yocto checkout are reused, and the configuration
fragment is regenerated on each run, so the command is safe to repeat.

## Troubleshooting

### Vivado or `settings64.sh` not found

- Check `MPSOC_XILINX_TOOLS_PATH` in `mpsoc/ps/kr260/profile.sh`.
- Run `source /opt/Xilinx/Vivado/2024.2/settings64.sh` manually and retry.

### `design_1_wrapper.xsa` missing

- Run `mpsoc_pl kr260` and check the Vivado log.
- Check the Tcl console output for missing IPs (`axi_dma`, `xlconcat`, module
  `mpsoc_axi_regs`) or address assignment warnings.

### Yocto fails fetching or building

- Make sure `repo sync` finished successfully.
- Re-run `mpsoc_configure kr260`.
- If `do_package` fails with pseudo errors such as `unknown base path for fd 4`
  or `tar: ... Cannot mkdir: Bad address`, your host `tar` is incompatible with
  pseudo 1.9.0. The script auto-selects legacy `tar 1.34` for known Ubuntu
  versions; otherwise install/pin an older `tar` or set `MPSOC_TAR_BIN` to a
  compatible binary.
- Try `MPSOC_CLEAN_HEADERS=1 mpsoc_yocto_build kr260`.
- Inspect `~/kr260_yocto/build/tmp/log/cooker/*/console-latest.log` and the
  failing recipe's `log.do_*` file.
- If you see a circular dependency around `kria-image-initramfs` and
  `do_create_spdx`/`do_collect_spdx_deps`, confirm `mpsoc-target.conf` sets
  `INITRAMFS_IMAGE = ""` and re-run `mpsoc_configure kr260`. The target
  fragment deliberately disables the KR260 initramfs image for this SD/TFTP
  flow.
- If the build does not pick up your XSA, check that
  `conf/mpsoc-local.conf` defines `MPSOC_XSA_PATH`, and verify
  `bitbake -e external-hdf | grep '^HDF_URI='` points at your local XSA file.

### TFTP deploy fails with permission denied

- `mpsoc_deploy` needs write access to `MPSOC_TFTP_DIR`. Either run with `sudo`
  access available or export a user-writable `MPSOC_TFTP_DIR`, for example:
  `export MPSOC_TFTP_DIR="${HOME}/tftpboot/Kria_KR260_yocto"` and configure
  your TFTP server for that directory.

### SD card device name changed

- Plug in the SD card and run `lsblk` to see the current device (often
  `/dev/sdb`). Do not guess; the script also blocks writing to the root disk.
- For scripting, set `MPSOC_SD_DEV` and `MPSOC_ASSUME_YES=1`.

### Serial console shows nothing

- Check `MPSOC_SERIAL_DEV` (often `/dev/ttyUSB0` or `/dev/ttyUSB1`).
- Check permissions (`sudo minicom ...`).
- Confirm baud rate 115200 and that the board is powered.

### Board does not ping / SSH

- Verify Ethernet is in the working KR260 port (lower-right).
- Check U-Boot `ipaddr`/`serverip`; check host interface IP/subnet.
- Confirm the image includes `ssh-server-dropbear` and root login is enabled
  for development (`debug-tweaks`).

### `mpsoc-hello` fails AXI-Lite magic check

- The PL bitstream in the boot image does not match the new design. Make sure
  the `.xsa` used by Yocto was built from this repo's updated PL script.
- Verify the register block address matches `--reg-base` (`0x80020000` default).

### `mpsoc-hello` DMA test fails or times out

- Confirm `/dev/mpsoc_dma` exists on the board (`ls -l /dev/mpsoc_dma`) and
  `dmesg | grep mpsoc_dma` shows the module loaded and its base address.
- Check the PL includes AXI DMA at `0x80030000` and the PS `S_AXI_HP0_FPD` DDR
  address mapping is assigned (check the Vivado address editor / warnings).
- Confirm the DMA buffer size is a multiple of 8 bytes (default 4096).
- Check that no other process is using the DMA channels.

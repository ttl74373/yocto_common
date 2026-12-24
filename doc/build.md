# Build

Build everything end to end (PL -> host tools -> Yocto image/DT/bitstream ->
BOOT.bin -> publish all artifacts to the TFTP/netboot dir):

```bash
source setupProj.sh
mpsoc_build_all kr260
```

`mpsoc_build_all [target]` runs every step automatically and finishes by
publishing the bootable artifacts to `MPSOC_NETBOOT_DIR` (the TFTP dir,
`/var/lib/tftpboot/Kria_KR260_yocto` by default): kernel, DTB, bitstream,
boot scripts, rootfs archive, `boot.bin`, and `qspi_update.bin`.

Products in this repo are split into reusable **modules**
(`mpsoc/modules/<module>/`) and composed **systems** (`mpsoc/systems/<system>/`).
Each target selects a system in its profile (KR260 selects `mpsoc_demo`).
Module/system contracts, metadata, overlays, packages, and tests are described
in `doc/modules.md` and `mpsoc/systems/mpsoc_demo/system.conf`. To build
explicitly through a named system, use `mpsoc_system_build mpsoc_demo kr260`.

Host-side checks (optional, before a long build):

```bash
source setupProj.sh
mpsoc_module_test my_module
mpsoc_validate kr260
mpsoc_ci kr260
```

## Breakdown of steps
The commands below work for any implemented target. Replace `<target>` with the
target name (for example `kr260`). Check the target READMEs in [Available targets](available_targets.md) before
starting for board-specific network, serial, and hardware details.

### 1. Set up the shell environment

From the repository root, in bash:

```bash
source setupProj.sh
mpsoc_help
mpsoc_list_targets
```

The helper commands live in your current shell. If you open a new terminal,
source `setupProj.sh` again.

Select the target and review its resolved paths/settings:

```bash
mpsoc_select_target <target>
mpsoc_status <target>
```

### 2. Build the PL and export the XSA

```bash
mpsoc_pl <target>
```

This enables the Xilinx tools, runs the target's Vivado build under
`mpsoc/pl/<target>/scripts/`, and writes the XSA file configured in the target
profile. To reuse an existing XSA instead, set `MPSOC_XSA_FILE`:

```bash
export MPSOC_XSA_FILE=/path/to/design_1_wrapper.xsa
```

See the target PL README for target-specific Vivado/address-map details.

### 3. Install host dependencies

```bash
mpsoc_deps
```

This installs the Ubuntu packages needed by Yocto/Vivado plus the Google `repo`
tool, `dtc`, and `mkimage` (`u-boot-tools`). You need `sudo` or root.

### 4. Fetch the Yocto source tree

```bash
mpsoc_repo <target>
```

This initializes and syncs the target's Xilinx Yocto manifest into
`MPSOC_YOCTO_DIR` (default is in the target profile). You can override the build
area before this step:

```bash
export MPSOC_YOCTO_DIR=/path/to/yocto-workdir
```

### 5. Configure and build Yocto

```bash
mpsoc_configure <target>
mpsoc_yocto_build <target>
```

`mpsoc_configure` renders the target/common `local.conf` fragments, injects the
selected system's `MPSOC_SYSTEM_PACKAGES` into `IMAGE_INSTALL`, adds the
`meta-mpsoc` layer (thin recipes for module/system sources, `mpsoc-dma`, the
boot script that programs the PL bitstream, the bitstream extraction from the
XSA, and the `virtual/bitstream` provider for `BOOT.bin`), and wires the target
XSA into the build. `mpsoc_yocto_build` runs the target's BitBake image (for example
`core-image-minimal`). A clean build can take 1.5 to 4 hours.

### 5a. Build the QSPI boot firmware (`BOOT.bin`)

```bash
mpsoc_bootbin <target>
```

This builds `xilinx-bootbin`, which packages FSBL, PMUFW, the same PL bitstream,
ATF, U-Boot, and the U-Boot DT blob into `boot.bin`
(`${MPSOC_YOCTO_DIR}/build/tmp/deploy/images/${MPSOC_MACHINE}/boot.bin`). Flash
it to QSPI (see `doc/setup.md` step 5) whenever the XSA or these components
change. The FSBL from this image configures the PS clocks and PS-PL AXI
interface that match the new XSA/bitstream/DTB; an old QSPI firmware (such as a
2022.1 factory image) causes a Linux `SError` in `xintc_read` on the first PL
access. The current `boot.bin` is about 9.6 MB (9,611,608 bytes / `0x92A958`). KR260
factory QSPI uses the Kria A/B layout: the Image Selector/Golden/Catch and
Recovery sectors are nonvolatile-locked, while the Image A/B slots are writable.
The boot script writes the staged image to the Image A slot at
`MPSOC_QSPI_UPDATE_OFFSET` (default `0x200000`) with size
`MPSOC_QSPI_ERASE_SIZE` (default `0xd00000`, 13 MiB), leaving the locked
regions untouched. Deploy-dir artifacts are symlinks, so copy them with `cp -L`
(or let `mpsoc_qspi <target> [boot_dir]` copy everything, stage
`qspi_update.bin` for the one-touch QSPI auto-update, sync, and offer to
unmount the partition). If the old QSPI firmware causes `sf erase` to fail, use
`mpsoc_kr260_provision <target> [boot_dir]`: it stages a PL-disabled rescue DTB
that keeps the QSPI partition table plus mtd-utils, drives the serial console
to write `boot.bin` to the Image A partition (`/dev/mtd5`) from Linux, restores
the new DTB, and power-cycles (software reboot on the old 2022.1 firmware can
hang).

On Ubuntu hosts with a patched `tar` package that uses newer `*at()` syscalls
(`1.34+dfsg-1ubuntu0.1.22.04.4+` or `1.35+dfsg-3ubuntu0.2+`), pseudo 1.9.0 in
the Xilinx `rel-v2024.2` tree can fail during `do_package` with errors like
`unknown base path for fd 4`. The build script detects those host `tar`
versions and automatically uses a cached legacy `tar 1.34` binary for BitBake
hosttools (or set `MPSOC_TAR_BIN=/path/to/tar` to choose one yourself).

If a build hits a stale `linux-libc-headers` or pseudo state issue, use:

```bash
MPSOC_CLEAN_HEADERS=1 mpsoc_yocto_build <target>
```

### 6. Publish boot files (TFTP / netboot)

A successful `mpsoc_yocto_build` automatically publishes the build artifacts to
the target's network-boot directory:

- `Image`, `system.dtb`, `system.bit`
- `boot.scr` (NFS root), `boot-sd.scr` (TFTP + SD root), and `boot-local.scr`
  (local SD boot script from the Yocto deploy dir)
- `rootfs.tar.gz` (rootfs tarball)
- `boot.bin` and `qspi_update.bin` when `mpsoc_bootbin` has been run (staged
  only; QSPI is never written automatically)

To publish manually or after rebuilding only one artifact:

```bash
mpsoc_deploy <target>          # alias of mpsoc_netboot_publish
mpsoc_netboot <target>         # publish and print board U-Boot boot steps
mpsoc_boot_status <target>     # show which boot artifacts are ready
mpsoc_boot <target> <mode>     # switch boot mode (local|netboot|netboot-sd|qspi)
```

See [Boot options](boot.md) for the boot-mode overview and transition steps.

The directory is `MPSOC_NETBOOT_DIR`, which defaults to `MPSOC_TFTP_DIR`
(`/var/lib/tftpboot/Kria_KR260_yocto` on KR260). This allows sharing one
`tftpd-hpa` server with other boards/devices: keep `TFTP_DIRECTORY` at the
shared root (`/var/lib/tftpboot`) and use `MPSOC_TFTP_PATH_PREFIX`
(KR260 default `Kria_KR260_yocto/`) in the U-Boot TFTP paths. If your tftpd
root already points directly at `MPSOC_NETBOOT_DIR`, set
`MPSOC_TFTP_PATH_PREFIX=""`. The NFS setup only appends a separate export line,
so existing exports for other devices remain intact.

For the one-time host TFTP + NFS server setup (prompt-driven; uses the existing
router DHCP, configures `tftpd-hpa`, sets up `nfs-kernel-server`, and publishes
artifacts):

```bash
MPSOC_HOST_TFTP_IP=<host-static-ip> mpsoc_pxe_server <target>
```

If the NFS export directory already exists, later builds refresh it
automatically after a confirmation prompt. Set `MPSOC_NFS_AUTO_REFRESH=0` to
skip that prompt/refresh, or `MPSOC_ASSUME_YES=1` to automate it. NFS export
alone can also be set up with `mpsoc_nfs <target>`.

The target network-boot directory can be overridden with `MPSOC_NETBOOT_DIR`;
`MPSOC_HOST_TFTP_IP` must be the host's stable address (static or router DHCP
reservation) because the board gets its own address from the router via
`dhcp`. The generated `boot.scr` runs `dhcp`, loads `system.bit`, `Image`, and
`system.dtb` over TFTP, and mounts the NFS root. `boot-sd.scr` keeps the SD
root filesystem.

Network boot on the board (after initial QSPI/SD bring-up):

- **Manual U-Boot network boot** — interrupt U-Boot with Enter and run:

  ```text
  setenv serverip <host-static-ip>
  dhcp
  setenv serverip <host-static-ip>
  tftpboot 0x20000000 boot.scr
  source 0x20000000
  ```

- **SD/USB seed boot** — copy `boot.scr` (or `boot-sd.scr`) onto the boot
  partition and power-cycle. The bitstream/kernel/DTB/rootfs then come from the
  network, so subsequent builds need no QSPI or SD reflash (only a power-cycle).

### 7. Flash the SD card

```bash
mpsoc_sd <target>
```

The command lists block devices, asks for the SD card device, checks that it is
not the host root disk, requires an explicit confirmation, unmounts existing SD
partitions, writes the `.wic` image, and syncs. The `.wic` boot partition
contains `Image`, `system.dtb`, `system.bit`, and `boot.scr`; U-Boot runs
`boot.scr`, which attempts to program the PL bitstream before starting the
kernel. Remember that QSPI must also contain a matching `boot.bin` built by
`mpsoc_bootbin` (see step 5a and `doc/setup.md` step 5).

For non-interactive use (be very careful with the device name):

```bash
MPSOC_SD_DEV=/dev/sdX MPSOC_ASSUME_YES=1 mpsoc_sd <target>
```

If you are setting up a card for network boot, have `mpsoc_sd` install the
published netboot script on the card's boot partition instead of the `.wic`
default:

```bash
mpsoc_sd <target> --netboot      # NFS root boot.scr (+ boot-sd.scr fallback)
mpsoc_sd <target> --netboot-sd   # TFTP + SD root boot.scr
```

This writes the `.wic` as usual, then mounts the card's FAT boot partition and
copies the selected script as `boot.scr`. The default (no flag) keeps the
`.wic` local-SD boot script.

To update only the boot script on an already-flashed card (no `.wic` rewrite):

```bash
mpsoc_sd <target> --update-boot          # implies --netboot
mpsoc_sd <target> --update-boot --netboot-sd
```

### 8. Load and boot on the target board

Follow the target README for board-specific steps (which Ethernet port, serial
device, boot switches/scripts, and whether TFTP/NFS is used). For a new board,
stage the QSPI update marker on the boot partition before booting:

```bash
mpsoc_qspi <target> /media/$USER/boot
```

The general flow is:

1. Insert the flashed SD card (or USB boot media) into the board; if
   `mpsoc_qspi` staged `qspi_update.bin`, the first boot updates QSPI and resets
   automatically.
2. Connect serial and Ethernet to the board.
3. Open the serial console:

   ```bash
   mpsoc_serial <target>
   # or manually, using the serial device from the target README:
   sudo minicom -D /dev/ttyUSBx
   ```

4. Set the host Ethernet interface IP/subnet to match the target README, then
   power-cycle the board. Interrupt U-Boot with Enter if you need to adjust
   `ipaddr`, `serverip`, or `bootargs` and load `Image`/DTB/`boot.scr`.
5. Wait for Linux to boot and log in over serial or SSH (see the target README
   for the default IP/user). SSH is `root` with a blank password (press Enter;
   Dropbear runs with `-B`). If the board uses DHCP, use its actual address,
   e.g. `MPSOC_BOARD_IP=192.168.1.179 mpsoc_hello kr260`.

Run `mpsoc_board <target>` at any time to print an ELI5 checklist with the
target's configured serial, network, and boot settings.

### 9. Test the hello-world app on the board

From the host, once the board is booted and reachable over SSH:

```bash
mpsoc_hello <target>
# or, if the board is at a non-default/DHCP address:
MPSOC_BOARD_IP=192.168.1.179 mpsoc_hello <target>
```

This SSHes to `root@<MPSOC_BOARD_IP>` (profile default `192.168.0.50`) and
runs the installed `/usr/bin/mpsoc-hello` self-test on the board; AXI-Lite and
DMA addresses are discovered from the device tree. The app checks:

- AXI-Lite register write/read/verify.
- AXI-DMA MM2S/S2MM stream loopback write/read/verify.

Expected final line: `RESULT: PASS`.

For the complete composed test flow, `mpsoc_system_test mpsoc_demo <target>`
runs the system's configured on-board test commands from `system.conf`
(currently `mpsoc_hello_run` and `mpsoc_my_module_run`).

### 9b. Control the registers from the webserver GUI

The image includes `mpsoc-webserver` and starts it on port 8080. Open
`http://<board-ip>:8080/` or run:

```bash
mpsoc_webserver <target>
MPSOC_BOARD_IP=192.168.1.179 mpsoc_webserver kr260 --open
```

The GUI reads and writes the `my_module` AXI-Lite registers; use
`mpsoc_webserver_test <target>` to run the command-line write/read/verify test
over SSH.

To SSH in and run it locally on the board:

```bash
ssh root@<board-ip>          # e.g. ssh root@192.168.0.50; blank password, press Enter
```

Then, from the board console:

```bash
mpsoc-hello selftest --dma-dev /dev/mpsoc_dma
```

The AXI-Lite base/count and AXI DMA base are read from the device tree. Useful
local options:

```bash
mpsoc-hello --help
mpsoc-hello --axi-only                              # DT default
mpsoc-hello --axi-only --reg-base 0x80020000        # fallback override
mpsoc-hello --dma-only --dma-dev /dev/mpsoc_dma --size 4096
```

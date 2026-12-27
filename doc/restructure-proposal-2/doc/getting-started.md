# Getting started

From a clean machine to a running KR260. Combines the old `prerequisites.md` and `setup.md`.

## Prerequisites
* Supported Ubuntu Linux host (22.04 LTS recommended) with plenty of disk space.
* AMD/Xilinx Vivado/Vitis 2024.2 installed at `/opt/Xilinx/Vivado/2024.2`

## KR260 setup, build, boot, and hello-world test (ELI5)

This guide assumes you are on the Ubuntu workstation, in the `yocto_common`
repository root, and have a KR260 board with a Xilinx/Vivado 2024.2 install.

Think of the flow in five big steps:

1. Build the FPGA hardware design (PL) and make an `.xsa` file.
2. Build Linux (Yocto) using that `.xsa`.
3. Build and flash the QSPI boot firmware (`BOOT.bin`) from the same `.xsa`.
4. Put the Linux disk image on an SD card.
5. Boot the board and run the hello-world test that proves Linux can talk to the FPGA.

The scripts do the repetitive parts and ask before doing anything destructive.

### How the repo is organized (modules + images)

This repo treats PS and PL as one product:

- `mpsoc/pl/modules/<module>/` is the PL side: RTL, unit simulation, and the
  generated device-tree overlay; `mpsoc/ps/modules/<module>/` is the PS side:
  `module.json` metadata, reusable C++/Python libraries, tests, and scripts.
- `mpsoc/ps/images/<image>/` composes modules into an integration product via
  `image.conf` (modules, overlays, packages, tests, owner) and owns integration
  apps like `mpsoc-hello`. Target-specific wrappers live under
  `mpsoc/ps/images/<image>/<target>/` (profile/conf/boot) and
  `mpsoc/pl/images/<image>/<target>/` (Vivado `syn_par.tcl` + target VHDL
  wrapper such as `mpsoc_0_top_kr260.vhd`).
- The target-agnostic PL top level lives in
  `mpsoc/pl/modules/mpsoc_0_top/`; KR260 selects image `mpsoc_0_top`.

You can verify the whole composition on the host without a board or Vivado:

```bash
validate kr260     # metadata/contracts + image composition
ci kr260           # shell checks, Python tests, GHDL, C++ compiles, validation
```

`ci` is a local host-side check only (no hosted CI workflow is configured) and
currently supports only implemented targets such as `kr260`; `zcu102` and
`genesyszuev5` are placeholders. It does not run Vivado, Yocto, or hardware
tests—use `build_all kr260` for PL/PS builds and the hardware helpers (or
`image_test mpsoc_0_top kr260`) for board tests.

### 0. Load the build commands

```bash
source setupProj.sh
help
```

The commands are bash functions loaded into your current shell. If you open a
new terminal, run `source setupProj.sh` again.

### 1. Host software and Xilinx tools

The help target is `/opt/Xilinx/Vivado/2024.2/settings64.sh`. If your Vivado is
somewhere else, edit `MPSOC_XILINX_TOOLS_PATH` in
`mpsoc/ps/images/mpsoc_0_top/kr260/profile.sh` (or export it before building).

Install host packages and the Google `repo` tool:

```bash
install_yocto
```

This installs the normal Yocto host tools plus `mkimage` (`u-boot-tools`) and
`dtc`. You need `sudo` or root for this step.

### 2. Build the PL (FPGA) design and XSA

```bash
build_pl kr260
```

What this does:

- Sources Vivado 2024.2.
- Runs `mpsoc/pl/images/mpsoc_0_top/kr260/scripts/build_targets.tcl`, which runs
  the target wrapper `syn_par.tcl` (the wrapper instantiates the target-agnostic
  PL top module `mpsoc/pl/modules/mpsoc_0_top/rtl/mpsoc_0_top.vhd`).
- Synthesizes/implementation the KR260 design and writes:
  `mpsoc/pl/images/mpsoc_0_top/kr260/scripts/mpsoc_0_top_kr260.xsa`.

The design includes:

- Existing KR260 PS + GPIO + interrupt controller setup.
- `my_module` VHDL AXI-Lite register block at `0x80020000` (magic register,
  seven scratch registers, and a free-running loadable counter; defined by
  `mpsoc/ps/modules/my_module/module.json` and the module RTL at
  `mpsoc/pl/modules/my_module/rtl/my_module.vhd`). The XSA-generated
  device tree plus the generated `my_module.dtso` overlay expose this node to
  Linux.
- AXI DMA in simple mode at `0x80030000`, MM2S -> stream loopback -> S2MM,
  using AXI-MM through PS `S_AXI_HP0_FPD`.

If you already have a working `.xsa`, skip this step and point the scripts at it:

```bash
export MPSOC_XSA_FILE=/path/to/your/mpsoc_0_top_kr260.xsa
```

### 3. Get and configure the Yocto source tree

Download the Xilinx Yocto layers (one-time, large):

```bash
build_yocto_repo kr260
```

This initializes `~/kr260_yocto` with the Xilinx `rel-v2024.2` manifest and
runs `repo sync`. Override the directory with `export MPSOC_YOCTO_DIR=...` if
you want it somewhere else.

Configure the build and add the `meta-mpsoc` layer (which contains thin package
recipes for module/image sources such as `my-module`, `mpsoc-hello`, and
`mpsoc-dma`). Image package composition comes from
`mpsoc/ps/images/mpsoc_0_top/image.conf` via `MPSOC_IMAGE_PACKAGES`:

```bash
config_yocto_project kr260
```

This generates `conf/mpsoc-local.conf` inside the Yocto build directory from
the templates in `mpsoc/ps/common/conf/` and `mpsoc/ps/images/mpsoc_0_top/kr260/conf/`, and adds a
single `include conf/mpsoc-local.conf` line to `conf/local.conf`. It also runs
`bitbake-layers add-layer` for `mpsoc/ps/common/meta-mpsoc` if needed.

The KR260 target fragment sets:

- `MPSOC_XSA_PATH` to the XSA built in step 2. A `meta-mpsoc` bbappend for
  `external-hdf` overrides the machine's default `HDF_URI` so the Yocto build
  uses this local XSA. Another `meta-mpsoc` bbappend for `device-tree` builds
  the generated `my_module.dtso` module overlay (from `module.json` + board
  base/size) and bundles it into the board DTB so the register block carries
  `xlnx,num-regs` and UIO metadata.
- `INITRAMFS_IMAGE = ""`. The KR260 machine's default initramfs image includes
  kernel modules, which creates a cyclic dependency with the kernel initramfs
  bundle in the Xilinx 2024.2 layers. This flow boots the root filesystem from
  the SD `.wic` image and loads `Image`, `system.dtb`, `system.bit`, and
  `boot.scr` from the boot partition (or TFTP), so no initramfs image is
  needed.
- `IMAGE_BOOT_FILES` without the initramfs entry, leaving `Image`, `system.dtb`,
  `system.bit`, `boot.scr`, and the device trees for the `.wic` boot partition.
- The `meta-mpsoc` `mpsoc-bitstream` recipe extracts the PL bitstream from the
  XSA as `system.bit` and also provides `virtual/bitstream` so `create_bootbin`
  can build a matching QSPI `boot.bin`. Its `u-boot-xlnx-scr` bbappend replaces
  the stock boot script with one that attempts to program `system.bit` with
  `fpga loadb` before booting Linux (best-effort if `BOOT.bin` already
  configured PL). This is required because the device tree describes the new PL
  AXI peripherals; probing them without the matching bitstream or matching
  FSBL/PMUFW fails the PS AXI transaction.

### 4. Build the Linux image

```bash
build_yocto_project kr260
```

This runs `bitbake core-image-minimal` inside `~/kr260_yocto`. A clean build can
take 1.5 to 4 hours. The image includes:

- SSH (`ssh-server-dropbear`)
- Python 3, `devmem2`, NFS utilities, `mtd-utils` (for QSPI flash recovery)
- `mpsoc-hello` (AXI-Lite and AXI-DMA test app)
- `mpsoc-dma` kernel module (autoloaded, creates `/dev/mpsoc_dma`)
- `mpsoc-webserver` (register GUI on port 8080 plus `test-my-module`)

If a build hits the known `pseudo/tar` issue on a newer host (`unknown base
path for fd 4` / `Cannot mkdir: Bad address`), the script automatically
switches BitBake hosttools to a cached legacy `tar 1.34` binary. You can also
provide one explicitly with `MPSOC_TAR_BIN=/path/to/tar`. For a stale
`linux-libc-headers` or pseudo state, run with:

```bash
MPSOC_CLEAN_HEADERS=1 build_yocto_project kr260
```

The output lives in:

```text
${MPSOC_YOCTO_DIR}/build/tmp/deploy/images/${MPSOC_MACHINE}/
## default: ~/kr260_yocto/build/tmp/deploy/images/k26-smk-kr/
```

`MPSOC_MACHINE` for the KR260 profile is `k26-smk-kr`.

### 5. Build and flash the QSPI boot firmware (BOOT.bin)

The board's QSPI flash holds the FSBL, PMUFW, ATF, U-Boot, and PL bitstream.
These must be built from the same XSA as the Linux device tree: the FSBL
programs the PS PLLs/clocks and the PS-PL AXI configuration that the new PL
design and DTB expect. An old QSPI `BOOT.bin` (for example a 2022.1 factory
image) can still start U-Boot, but its PS clock plan does not match a new
2024.2 XSA. The first Linux access to a PL AXI peripheral then faults (for
example `SError Interrupt` in `xintc_read` while probing
`interrupt-controller@80010000`).

`BOOT.bin` contains FSBL, PMUFW, the bitstream extracted from the XSA, ATF,
U-Boot, and the U-Boot DT blob. Build it with:

```bash
create_bootbin kr260
```

This produces:

```text
${MPSOC_YOCTO_DIR}/build/tmp/deploy/images/${MPSOC_MACHINE}/boot.bin
```

The current build is 9,611,608 bytes (`0x92A958`), and the deploy-dir files
(`boot.bin`, `boot.scr`, `Image`, `system.dtb`) are symlinks. Copying the real
files with `cp -L` is handled by `qspi`.

**First-time setup on a new/old KR260 (once per board):** after writing the SD
card (step 6), use the prompted provisioning flow. It handles boards whose QSPI
has old/locked firmware and cannot be erased by the old U-Boot:

```bash
source setupProj.sh
kr260_provision kr260              # or: kr260_provision kr260 /media/$USER/boot
```

It stages a PL-disabled rescue DTB that keeps the Kria QSPI partition table,
`boot.bin`, and `flash_unlock`/`flashcp` on the boot partition (plus the normal
`boot.scr`/`Image`/`system.dtb`/`system.bit`), then prompts you to:

1. Move the card to the KR260, connect serial, and power-cycle the board.
2. Let it drive the serial console: boot rescue Linux with PL disabled, write
   `boot.bin` to the writable Image A partition (`/dev/mtd5`) with `flashcp`,
   restore the normal DTB, and reset (power-cycle if the old firmware hangs at
   reboot).
3. Wait for the new firmware to boot Linux and verify the PL device tree is
   present.

**Subsequent QSPI updates (after the board runs 2024.2 firmware):** mount the FAT
boot partition and use the normal one-touch update:

```bash
qspi kr260 /media/$USER/boot       # or omit the path to auto-detect label "boot"
```

`qspi` copies `Image`, `system.dtb`, `system.bit`, the current `boot.scr`,
stages `boot.bin` as `qspi_update.bin` in the boot partition, syncs, and offers
to unmount the boot partition. Then remove the card, insert it into the KR260,
and power-cycle. The boot script finds `qspi_update.bin`, writes it to QSPI,
deletes the marker, and resets. The second boot uses the new firmware and boots
Linux normally. Do not remove power during the QSPI write. If `sf erase` fails
with a protected-sector error, use `kr260_provision kr260` instead.

Re-run `create_bootbin kr260` and `qspi kr260` whenever the XSA, FSBL, PMUFW,
or U-Boot changes.

**Manual alternative (from U-Boot).** If you prefer to write QSPI by hand, copy
`boot.bin` to the FAT boot partition (using `cp -L` or the `qspi` files),
interrupt U-Boot with Enter, and run:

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

`0xd00000` (13 MiB) is the writable Image A slot size at offset `0x200000` and
covers the current 9.6 MB image; `sf protect unlock 0 0x4000000` clears the
status-register block-protect bits some parts set, but does **not** clear the
nonvolatile per-sector locks on the KR260 Image Selector/Golden/Catch/Recovery
regions. Those regions report `Attempted to modify a protected sector` if you
start an erase at offset 0; only the Image A/B slots are writable. Make sure
`boot.bin` fits `${MPSOC_QSPI_ERASE_SIZE}` and do not interrupt the write.
`usb 0:1` is the FAT partition of the USB stick/card reader; use `mmc 1:1`
instead if booting from the SD slot. After `reset`, the new 2024.2 FSBL
configures the PS clocks and PL, and the new U-Boot scans the USB devices
(`usb0`..`usb4` on a KR260) for `boot.scr`. You can also flash `boot.bin` to
QSPI with Vivado/JTAG (`program_flash`) if preferred.

Note: the `boot.scr` in the boot partition still loads `system.bit` if present,
but treats that as best-effort and continues booting if the PL was already
configured by `BOOT.bin`.

### 6. Flash the SD card

```bash
sd kr260
```

The script lists block devices and asks for the SD card device (for example
`/dev/sdb`). It refuses to write to the host root disk, requires an explicit
confirmation, unmounts any mounted SD partitions, writes the `.wic` image with
`dd`, and syncs.

Non-interactive equivalent (be very careful with the device name):

```bash
MPSOC_SD_DEV=/dev/sdX MPSOC_ASSUME_YES=1 sd kr260
```

To seed the card for network boot in the same command, pass `--netboot` (NFS
root) or `--netboot-sd` (TFTP + SD root). It writes the `.wic`, then mounts the
FAT boot partition and replaces `boot.scr` with the published script:

```bash
sd kr260 --netboot
sd kr260 --netboot-sd
```

To refresh the boot script on an existing card without rewriting the `.wic`:

```bash
sd kr260 --update-boot          # installs published NFS boot.scr
sd kr260 --update-boot --netboot-sd   # TFTP + SD root
sd kr260 --update-boot --local        # back to local SD boot
```

`boot kr260 <local|netboot|netboot-sd|qspi>` wraps publishing and
switching boot modes; see [Boot options](boot.md) for the full comparison and
transition guide.

### 7. Deploy TFTP boot files and boot the board

Optional if you are booting kernel/DTB from SD only; the TFTP flow serves
`Image`, `system.dtb`, `system.bit`, and `boot.scr`:

```bash
deploy_buildartifacts kr260
```

This renders both U-Boot scripts with `mkimage` and publishes all netboot
artifacts into `/var/lib/tftpboot/Kria_KR260_yocto` (override with
`MPSOC_NETBOOT_DIR` or `MPSOC_TFTP_DIR`):

- `boot.scr` — from `mpsoc/ps/images/mpsoc_0_top/kr260/boot/cmd-nfs.scr` (DHCP + TFTP + NFS root)
- `boot-sd.scr` — from `mpsoc/ps/images/mpsoc_0_top/kr260/boot/cmd.scr` (TFTP + SD root fallback)
- `Image`, `system.dtb`, `system.bit`
- `rootfs.tar.gz`, plus `boot.bin`/`qspi_update.bin` when available (staged,
  never auto-flashed)

If that directory is not writable by your user, the script will use `sudo`; to
keep the flow non-interactive, point `MPSOC_NETBOOT_DIR` at a user-writable
directory that your TFTP server serves. A successful `build_yocto_project` also
publishes these artifacts automatically; `deploy_buildartifacts` is useful for a manual
refresh. The file `boot.scr` in the SD `.wic` boot partition remains the
board-specific `cmd.scr` script built by Yocto; network boot uses the published
`boot.scr`/`boot-sd.scr`.

Board bring-up (after provisioning; see step 5):

1. Insert the SD card into the KR260.
2. Connect the serial cable and Ethernet. For KR260, use the lower-right
   Ethernet port (the upper port did not work during testing).
3. Open the serial console:

   ```bash
   serial kr260
   # equivalent manual command: sudo minicom -D /dev/ttyUSB1
   ```

4. Power-cycle the board. Press Enter during boot to reach U-Boot if you need
   to adjust network settings. The `boot.scr` in the boot partition attempts to
   load and program `system.bit` before booting Linux (best-effort if QSPI
   `BOOT.bin` already programmed PL). Typical manual U-Boot commands for the
   TFTP flow:

   ```text
   setenv ipaddr 192.168.0.50
   setenv serverip 192.168.0.100
   setenv bootargs "root=/dev/mmcblk1p2 rw rootwait console=ttyPS1,115200 earlycon"
   setenv bitstream_addr 0x04000000
   tftpboot ${bitstream_addr} system.bit
   fpga loadb 0 ${bitstream_addr} ${filesize}
   tftpboot ${kernel_addr_r} Image
   tftpboot ${fdt_addr_r} system.dtb
   booti ${kernel_addr_r} - ${fdt_addr_r}
   ```

   You can also run `board kr260` for this checklist.

5. On the host, set a matching static IP on the Ethernet interface connected to
   the board if needed:

   ```bash
   sudo ip addr add 192.168.0.100/24 dev eth0
   sudo ip link set eth0 up
   ```

   Here the host uses `192.168.0.100` (U-Boot `serverip`) and the board uses
   `192.168.0.50` (U-Boot `ipaddr`). Adjust `mpsoc/ps/images/mpsoc_0_top/kr260/profile.sh` if your
   network differs.

6. Test the network and SSH:

   ```bash
   ping 192.168.0.100
   ssh root@192.168.0.50
   ```

### 8. Run the hello-world test

From the host after Linux is up, the helpers use the board mDNS hostname by
default (`kr260.local`, provided by `avahi-daemon` in the image):

```bash
hello kr260
## override if you want the router-DNS name or the DHCP IP:
zMPSOC_BOARD_HOST=kr260 hello kr260
MPSOC_BOARD_HOST=192.168.1.174 hello kr260
```

If `.local` does not resolve on your host, install/enable Avahi/mDNS
(`libnss-mdns`) or add `192.168.1.174 kr260` to the host `/etc/hosts`.

This SSHes to `root@<MPSOC_BOARD_IP>` (blank password; press Enter) and runs:

```text
mpsoc-hello selftest --dma-dev /dev/mpsoc_dma
```

On the board directly, the same command is installed at `/usr/bin/mpsoc-hello`.
Both the AXI-Lite block and DMA base are discovered from the device tree.
Useful options:

```text
mpsoc-hello --help
mpsoc-hello --axi-only                              # device tree defaults
mpsoc-hello --axi-only --reg-base 0x80020000        # explicit fallback override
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

### 8b. Control the AXI-Lite registers from a browser

The image starts `mpsoc-webserver.service` automatically on port 8080. Open:

```text
http://<board-ip>:8080/
```

or from the host:

```bash
webserver kr260 --open
```

The GUI lists every register of `my_module` with its offset,
address, current value, and a write box. Register 0 is the read-only magic
value (`0x4D50534F`); writable registers update the PL immediately and show the
readback value. The server discovers the base address and register count from
the `my_module` node in `/proc/device-tree`.

Other helpers and on-board commands:

```bash
webserver_restart kr260          # restart the systemd service over SSH
webserver_test kr260             # run the register write/read/verify test
ssh root@<board-ip> test-my-module
ssh root@<board-ip> "systemctl status mpsoc-webserver"
```

For local GUI testing on the host without hardware:

```bash
PYTHONPATH=mpsoc/ps/modules/my_module/sw/python \
  python3 mpsoc/ps/python/webserver.py --simulate --host 127.0.0.1 --port 8080
```

### 9. Optional: NFS root filesystem and network boot

For fast development, boot the kernel/DTB/bitstream over TFTP and mount the
root filesystem over NFS. The host uses a stable Ethernet IP and the board gets
its address from the existing router DHCP.

One-time host setup (prompted; installs/configures `tftpd-hpa` and
`nfs-kernel-server` if needed, writes `/etc/exports`, and publishes artifacts):

```bash
export MPSOC_HOST_TFTP_IP=192.168.1.219   # use your host's stable IP
pxe_server kr260
```

If you prefer to configure services manually, do the TFTP/NFS parts with
`nfs kr260` (NFS export only) and keep `tftpd-hpa` rooted at the shared
TFTP root (`/var/lib/tftpboot`); KR260 artifacts live under
`MPSOC_NETBOOT_DIR` (`/var/lib/tftpboot/Kria_KR260_yocto`) and the boot script
uses `MPSOC_TFTP_PATH_PREFIX` (`Kria_KR260_yocto/`) in TFTP paths. This lets
other devices use the same TFTP server/root without file collisions. If your
TFTP root is the KR260 directory itself, set `MPSOC_TFTP_PATH_PREFIX=""`. For
NFS, `nfs` appends a separate `/etc/exports` line and does not remove
other devices' exports. See the target README and `netboot` output for
board-specific details.

After setup, every successful Yocto image build automatically refreshes the
published artifacts, and if the NFS export directory already exists it asks to
refresh the NFS root contents from the new rootfs tarball. Set
`MPSOC_NFS_AUTO_REFRESH=0` to skip the NFS refresh prompt, or
`MPSOC_ASSUME_YES=1` to automate it.

Boot the board over the network:

- **Manual U-Boot network boot**: interrupt U-Boot with Enter and run:

  ```text
  setenv serverip 192.168.1.219
  dhcp
  setenv serverip 192.168.1.219
  tftpboot 0x20000000 boot.scr
  source 0x20000000
  ```

- **SD/USB seed boot**: copy the netboot `boot.scr` (NFS root) or `boot-sd.scr`
  (SD root) to the FAT boot partition and power-cycle. No QSPI/SD reflash is
  needed for later PL/kernel/DTB/rootfs changes; just rebuild and power-cycle.

`netboot kr260` publishes artifacts and prints the current board boot
instructions and paths. The board U-Boot script runs `dhcp` to get its address
from the router, then fetches `system.bit`, `Image`, and `system.dtb` from the
host TFTP server (`MPSOC_HOST_TFTP_IP`) and mounts
`MPSOC_NFS_EXPORT_DIR` over NFS. `boot-sd.scr` uses the SD root instead.

### 10. One-shot flow

```bash
source setupProj.sh
build_all kr260
```

This runs: PL build -> host dependencies -> repo sync -> Yocto configure/build
(auto-publishes netboot artifacts) -> QSPI `BOOT.bin` build (and stages
`boot.bin`/`qspi_update.bin` in the netboot directory). It does not flash the SD
card, provision QSPI, or touch the board; after it finishes:

```bash
sd kr260                 # write the .wic to the card
kr260_provision kr260    # one-time prompted QSPI provisioning/boot
```

Already-installed host dependencies and an existing Yocto checkout are reused,
and the configuration fragment is regenerated on each run, so the command is
safe to repeat.

### Troubleshooting

#### Vivado or `settings64.sh` not found

- Check `MPSOC_XILINX_TOOLS_PATH` in `mpsoc/ps/images/mpsoc_0_top/kr260/profile.sh`.
- Run `source /opt/Xilinx/Vivado/2024.2/settings64.sh` manually and retry.

#### `mpsoc_0_top_kr260.xsa` missing

- Run `build_pl kr260` and check the Vivado log.
- Check the Tcl console output for missing IPs (`axi_dma`, `xlconcat`, module
  `my_module`) or address assignment warnings.

#### Yocto fails fetching or building

- Make sure `repo sync` finished successfully.
- Re-run `config_yocto_project kr260`.
- If `do_package` fails with pseudo errors such as `unknown base path for fd 4`
  or `tar: ... Cannot mkdir: Bad address`, your host `tar` is incompatible with
  pseudo 1.9.0. The script auto-selects legacy `tar 1.34` for known Ubuntu
  versions; otherwise install/pin an older `tar` or set `MPSOC_TAR_BIN` to a
  compatible binary.
- Try `MPSOC_CLEAN_HEADERS=1 build_yocto_project kr260`.
- Inspect `~/kr260_yocto/build/tmp/log/cooker/*/console-latest.log` and the
  failing recipe's `log.do_*` file.
- If you see a circular dependency around `kria-image-initramfs` and
  `do_create_spdx`/`do_collect_spdx_deps`, confirm `mpsoc-target.conf` sets
  `INITRAMFS_IMAGE = ""` and re-run `config_yocto_project kr260`. The target
  fragment deliberately disables the KR260 initramfs image for this SD/TFTP
  flow.
- If the build does not pick up your XSA, check that
  `conf/mpsoc-local.conf` defines `MPSOC_XSA_PATH`, and verify
  `bitbake -e external-hdf | grep '^HDF_URI='` points at your local XSA file.

#### TFTP deploy fails with permission denied

- `deploy_buildartifacts` needs write access to `MPSOC_TFTP_DIR`. Either run with `sudo`
  access available or export a user-writable `MPSOC_TFTP_DIR`, for example:
  `export MPSOC_TFTP_DIR="${HOME}/tftpboot/Kria_KR260_yocto"` and configure
  your TFTP server for that directory.

#### SD card device name changed

- Plug in the SD card and run `lsblk` to see the current device (often
  `/dev/sdb`). Do not guess; the script also blocks writing to the root disk.
- For scripting, set `MPSOC_SD_DEV` and `MPSOC_ASSUME_YES=1`.

#### Serial console shows nothing

- Check `MPSOC_SERIAL_DEV` (often `/dev/ttyUSB0` or `/dev/ttyUSB1`).
- Check permissions (`sudo minicom ...`).
- Confirm baud rate 115200 and that the board is powered.

#### Board does not ping / SSH

- Verify Ethernet is in the working KR260 port (lower-right).
- Check U-Boot `ipaddr`/`serverip`; check host interface IP/subnet.
- If Linux obtained a DHCP address, use that address (for example
  `192.168.1.179`) rather than the static profile default `192.168.0.50`, e.g.
  `MPSOC_BOARD_HOST=192.168.1.174 hello kr260`.
- Confirm the image includes `ssh-server-dropbear` and root login is enabled
  for development (`debug-tweaks`); the root password is blank (press Enter,
  Dropbear runs with `-B`).

#### Linux panics with `SError Interrupt` in `xintc_read` / `xilinx_intc_of_init`

Symptom: the kernel reaches `irq-xilinx: /pl-bus/interrupt-controller@80010000:
num_irq=32, edge=0x1` and then panics with `Asynchronous SError Interrupt` while
reading the interrupt controller (`xintc_read`, address `0x80010000` + `0x1c`).

Cause: the QSPI boot firmware (`BOOT.bin`) does not match the XSA used for the
new device tree and bitstream. The old 2022.1 FSBL programs different PS PLL
clock settings than the new 2024.2 XSA expects, so the PS-to-PL AXI path faults
on the first PL access even though the bitstream was loaded.

Fix: build matching boot firmware and try the normal one-touch stage first:

```bash
create_bootbin kr260
qspi kr260 /media/$USER/boot
```

Then power-cycle the board so the boot script updates QSPI and resets (see
step 5). If U-Boot reports `Attempted to modify a protected sector` (and
`sf erase` fails), use the prompted rescue flow instead:

```bash
kr260_provision kr260
```

It automatically swaps the card to the rescue DTB (with QSPI partitions kept),
writes `boot.bin` to the Image A partition with `flashcp` from Linux, restores
the new DTB, resets into the new firmware (power-cycle if old firmware hangs at
reboot), and verifies the PL device tree appears. If the board still runs the
old 2022.1 U-Boot after that, the QSPI update did not complete.

The preceding PL bitstream failure looks different: the kernel prints nothing
after `raid6: using neon recovery algorithm` and never reaches the interrupt
controller probe (see the next section).

#### Boot hangs after `raid6: using neon recovery algorithm` (no login prompt)

This is the classic symptom of the kernel probing PL AXI peripherals before the
matching bitstream is programmed. The kernel's built-in Xilinx AXI GPIO driver
probes `gpio@80000000` at subsys initcall time and writes its registers; if the
PL is unconfigured (or holds an old/different bitstream), that AXI access stalls
the PS bus and serial output stops right after the raid6 message.

Check that the boot flow programmed the bitstream:

- The U-Boot log should show the bitstream being loaded (either the FSBL/
  `BOOT.bin` message, `Programmed PL bitstream system.bit` from `boot.scr`, or
  the output of `fpga loadb 0 ...` for TFTP boot). `boot.scr` treats a failed
  bitstream reload as a warning if `BOOT.bin` already programmed the PL.
- Confirm the boot partition (or TFTP directory) contains `system.bit`
  extracted from the same XSA used to build the device tree.
- Re-run `build_pl kr260` if the XSA changed, then `config_yocto_project kr260`,
  `build_yocto_project kr260`, `create_bootbin kr260`, and `deploy_buildartifacts kr260` so
  the DTB, `system.bit`, `boot.scr`, and `boot.bin` all come from the same
  build; stage/update QSPI with `qspi kr260` if the XSA changed.
- If you are using an old/QSPI U-Boot, ensure `CONFIG_CMD_FPGA_LOADB` and the
  ZynqMP FPGA driver are available (the stock KR260 U-Boot has `fpga loadb`).
  Building and flashing a matching QSPI `boot.bin` (`create_bootbin kr260`) also
  programs the bitstream automatically from FSBL.

#### `mpsoc-hello` fails AXI-Lite magic check

- The PL bitstream in the boot image does not match the new design. Make sure
  the `.xsa` used by Yocto was built from this repo's updated PL script.
- Verify the running device tree has `my_module@80020000` under
  `/proc/device-tree/pl-bus` and that `mpsoc-hello` reports its base from the
  device tree; use `--reg-base 0x80020000` only as a fallback override.

#### `mpsoc-hello` DMA test fails or times out

- Confirm `/dev/mpsoc_dma` exists on the board (`ls -l /dev/mpsoc_dma`) and
  `dmesg | grep mpsoc_dma` shows the module loaded and the DT DMA node/base it
  discovered.
- Check the PL includes AXI DMA at `0x80030000` and the PS `S_AXI_HP0_FPD` DDR
  address mapping is assigned (check the Vivado address editor / warnings).
- Confirm the DMA buffer size is a multiple of 8 bytes (default 4096; the
  module splits larger sizes into 16376-byte hardware chunks up to 1 MiB).
- Check that no other process is using the DMA channels.

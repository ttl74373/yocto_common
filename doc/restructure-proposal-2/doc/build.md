# Build and deploy

Build, deploy, and boot workflows. Combines the old `build.md` and `boot.md`.

## Build
* `setupProj.sh` sets up the environment for the current shell
* `build_all` builds the mpsoc for the specified target
```bash
source setupProj.sh
build_all kr260
```

### Build command hierarchy

```text
build_all <target>
├── build_pl <target>            # run Vivado tclsh build_targets.tcl -> XSA
└── build_ps <target>
    ├── install_yocto            # apt-get missing host packages; ensure repo tool
    ├── build_yocto_repo         # repo init + repo sync into MPSOC_YOCTO_DIR
    ├── config_yocto_project     # source setupsdk; render local.conf fragments; add meta-mpsoc layer
    ├── build_yocto_project      # source setupsdk; bitbake IMAGE; publish TFTP + refresh NFS root
    ├── create_bootbin           # source setupsdk; bitbake xilinx-bootbin -> BOOT.bin
    └── deploy_buildartifacts    # render boot.scr/boot-sd.scr; publish TFTP artifacts
```

### Build command descriptions

- `build_pl`
  - Sources Xilinx/Vivado settings (`MPSOC_XILINX_TOOLS_PATH`).
  - Runs `tclsh build_targets.tcl` in `mpsoc/pl/images/<image>/<target>/scripts/`.
  - Runs Vivado synthesis + implementation and exports the XSA to `MPSOC_XSA_FILE`.
- `install_yocto`
  - Checks Ubuntu host packages needed by Vivado/Yocto.
  - Installs any missing packages with `apt-get`.
  - Downloads/ensures the Google `repo` tool in `~/.bin/repo`.
- `build_yocto_repo`
  - Runs `repo init -u <manifest> -b <branch>` if `.repo` is missing.
  - Runs `repo sync` in `MPSOC_YOCTO_DIR` (for example `~/kr260_yocto`).
- `config_yocto_project`
  - Sources `${MPSOC_YOCTO_DIR}/setupsdk`.
  - Renders `mpsoc-common.conf.in` and `mpsoc-target.conf.in` into
    `build/conf/mpsoc-local.conf`.
  - Adds the managed `include conf/mpsoc-local.conf` to `build/conf/local.conf`.
  - Adds `mpsoc/ps/common/meta-mpsoc` via `bitbake-layers add-layer`.
- `build_yocto_project`
  - Verifies the Yocto tree is configured.
  - Sources `setupsdk`.
  - Runs `bitbake ${MPSOC_YOCTO_IMAGE_NAME}` to build image, kernel, U-Boot,
    device tree, bitstream, and apps.
  - Publishes TFTP artifacts (`Image`, `system.dtb`, `system.bit`, boot scripts,
    rootfs, boot firmware).
  - Refreshes `/srv/nfs/kr260_rootfs` when present.
- `create_bootbin`
  - Sources `setupsdk`.
  - Runs `bitbake xilinx-bootbin`.
  - Assembles FSBL + PMUFW + bitstream + ATF + U-Boot into `boot.bin`.
- `deploy_buildartifacts`
  - Renders `boot.scr` and `boot-sd.scr` with `mkimage`.
  - Copies `Image`, `system.dtb`, `system.bit`, rootfs, and boot firmware to the
    TFTP/netboot directory.
  - Refreshes the NFS export (skipped when invoked from `build_ps` after the
    image publish).

### Example - change/build/test software
* Add the following to `my_module_cli.cpp`
```c
for (int k=0;k<10;k++) {
  std::cout << "    Hello world!\n";
}
```
* Build and reboot the target
```bash
setupProj_yocto_common
build_yocto_project kr260
ssh root@kr260.local reboot
```
* ssh into target and run my_module
```bash
ssh root@kr260.local
my_module
```
* Verify expected result
```
    backend: UIO /dev/uio4
    Hello world!
    Hello world!
    Hello world!
    Hello world!
    Hello world!
    Hello world!
    Hello world!
    Hello world!
    Hello world!
    Hello world!
```

## Boot options (QSPI, SD card, and network boot)

The KR260 boot process is split into pieces that can each come from different
media:

| Piece | What it contains | Where it can live |
| --- | --- | --- |
| Boot firmware | FSBL, PMUFW, PL bitstream, ATF, U-Boot (`boot.bin`) | QSPI flash |
| Boot script | U-Boot script that loads the PL/kernel/DTB and picks a rootfs | SD/USB boot partition or TFTP |
| Linux artifacts | `Image`, `system.dtb`, `system.bit` | SD/USB boot partition or TFTP |
| Root filesystem | ext4 rootfs partition or NFS export | SD/USB card or NFS server |

This doc explains the supported boot methods, which one to use for each
use case, and the product commands that create or switch between them. The
low-level build steps are in [build.md](build.md) and the ELI5 walkthrough is
in [setup.md](setup.md).

### Choosing a boot method

| Use case | Boot firmware | Linux artifacts | Root filesystem | Commands |
| --- | --- | --- | --- | --- |
| Deployed / offline, no network | QSPI (`boot.bin`) | SD/USB boot partition | SD/USB rootfs partition | `sd kr260 --local` + `qspi kr260` |
| Deployed / offline, SD only | SD `.wic` boot script (and QSPI firmware for the PL/PS) | SD/USB boot partition | SD/USB rootfs partition | `sd kr260`, `create_bootbin kr260` |
| Development with network, fastest iteration | QSPI or SD firmware | TFTP (`Kria_KR260_yocto/`) | NFS export | `pxe_server kr260`, `boot kr260 netboot` |
| Development with network, SD root fallback | QSPI or SD firmware | TFTP (`Kria_KR260_yocto/`) | SD/USB rootfs partition | `boot kr260 netboot-sd` |

Notes:

- **QSPI alone does not hold Linux.** `boot.bin` contains FSBL/PMUFW, the PL
  bitstream, ATF, and U-Boot. The kernel, DTB, and rootfs still come from the
  SD/USB card or from TFTP/NFS. An offline deployment therefore needs both
  valid QSPI firmware (`create_bootbin` + `qspi`) and an SD/USB card with
  the Linux artifacts/rootfs (`sd`).
- **Booting from SD** means U-Boot runs `boot.scr` from the FAT boot partition,
  then loads `Image`, `system.dtb`, and `system.bit` from the same partition
  and mounts the ext4 root partition. It works with no network at all.
- **Network boot (`netboot`)** uses the SD/USB card only as a boot script seed
  (or you can interrupt U-Boot and load the script manually). The PL bitstream,
  kernel, and DTB come from TFTP, and the rootfs comes from NFS (`netboot`) or
  the SD ext4 partition (`netboot-sd`). The board still needs valid QSPI/SD
  boot firmware to reach U-Boot, and a router DHCP address for the board.
- Rebuild-and-reboot iteration with network boot requires no SD/QSPI flashing:
  `build_yocto_project kr260` republishes the artifacts (and refreshes the NFS
  export after confirmation), then power-cycle the board.

### Commands overview

```bash
source setupProj.sh
boot_status kr260           # show which artifacts/scripts are ready
boot kr260 local            # switch existing card to local SD boot
boot kr260 netboot          # publish + switch card to TFTP + NFS root
boot kr260 netboot-sd       # publish + switch card to TFTP + SD root
boot kr260 qspi [boot_dir]  # stage a QSPI firmware update
```

`boot` only updates `boot.scr` on an existing card for `local`,
`netboot`, and `netboot-sd` (the card keeps its `.wic` rootfs partition). Pass
the card device explicitly or set `MPSOC_SD_DEV`:

```bash
boot kr260 netboot /dev/sdb
MPSOC_SD_DEV=/dev/sdb boot kr260 local
```

To create or rewrite a full card instead, use `sd`:

```bash
sd kr260                     # write .wic (local SD boot)
sd kr260 --local             # write .wic + published local SD boot script
sd kr260 --netboot           # write .wic + NFS-root netboot boot.scr
sd kr260 --netboot-sd        # write .wic + TFTP/SD-root boot.scr
sd kr260 --update-boot --local        # boot script only
sd kr260 --update-boot --netboot      # boot script only
sd kr260 --update-boot --netboot-sd   # boot script only
```

`boot_status` reports the deploy-dir artifacts (`Image`, `system.dtb`,
`system.bit`, `.wic`, `boot.bin`) and the published boot directory
(`boot-local.scr`, `boot-sd.scr`, `boot.scr`, `rootfs.tar.gz`, etc.).

### Creating the boot artifacts

A successful `build_all kr260` or `build_yocto_project kr260` populates
`MPSOC_YOCTO_DIR` and automatically publishes to `MPSOC_NETBOOT_DIR`
(`/var/lib/tftpboot/Kria_KR260_yocto` by default):

- `Image`, `system.dtb`, `system.bit`
- `boot.scr` — DHCP + TFTP kernel/DTB/bitstream + NFS root
- `boot-sd.scr` — TFTP kernel/DTB/bitstream + SD root
- `boot-local.scr` — local SD boot script (copy of the `.wic` `boot.scr`)
- `rootfs.tar.gz`
- `boot.bin` / `qspi_update.bin` when `create_bootbin kr260` has been run
  (staged only; QSPI is never written automatically)

Publish manually after changing a single artifact:

```bash
deploy_buildartifacts kr260
netboot kr260               # publish + print U-Boot network boot steps
```

#### 1. QSPI boot firmware

Build `boot.bin` from the same XSA as the Linux DTB/bitstream:

```bash
create_bootbin kr260
qspi kr260 /media/$USER/boot    # stages boot.bin as qspi_update.bin + boot files
```

Power-cycle the board: `boot.scr` writes `qspi_update.bin` to QSPI Image A,
deletes the marker, and resets. For old/locked factory QSPI firmware use the
prompted rescue flow instead:

```bash
kr260_provision kr260
```

See [setup.md](setup.md) step 5 and
[mpsoc/ps/images/mpsoc_0_top/kr260/README.md](../mpsoc/ps/images/mpsoc_0_top/kr260/README.md) for details on the
Image Selector/Golden/Image A/B layout and the `SError` symptom caused by
mismatched firmware.

#### 2. SD/USB local boot

```bash
sd kr260
```

This writes the `.wic` to the card (FAT boot partition with `Image`,
`system.dtb`, `system.bit`, `boot.scr`, plus the ext4 rootfs partition). The
default `boot.scr` boots everything from the card with no network dependency.
Use `sd kr260 --local` or `boot kr260 local` to explicitly install
the published `boot-local.scr` on an existing card without rewriting the
`.wic`.

#### 3. Network boot (TFTP + NFS or SD root)

One-time host setup (installs/configures `tftpd-hpa` and `nfs-kernel-server`
with prompts; board gets its address from the existing router DHCP):

```bash
export MPSOC_HOST_TFTP_IP=192.168.1.219   # host's stable IP
pxe_server kr260
```

Then prepare a card whose boot partition contains the netboot script:

```bash
boot kr260 netboot /dev/sdb         # NFS root
boot kr260 netboot-sd /dev/sdb      # TFTP kernel/DTB + SD root
```

Or load the script manually from U-Boot (interrupt with Enter):

```text
setenv serverip 192.168.1.219
dhcp
setenv serverip 192.168.1.219
tftpboot 0x20000000 Kria_KR260_yocto/boot.scr
source 0x20000000
```

The `boot.scr` runs `dhcp`, loads `system.bit`, `Image`, and `system.dtb` over
TFTP, and mounts the NFS root. See [pxeboot_plan.md](pxeboot_plan.md) for the
design rationale and [setup.md](setup.md) step 9 for server setup details.

### Switching between methods

The card's ext4 rootfs partition is preserved when switching boot scripts, so
you can move between methods without rewriting the card:

```bash
## Offline card -> network development (NFS root)
boot kr260 netboot /dev/sdb

## Network NFS root -> TFTP + SD root (keeps local ext4 rootfs)
boot kr260 netboot-sd /dev/sdb

## Back to fully offline local SD boot
boot kr260 local /dev/sdb

## Update QSPI firmware whenever the XSA/FSBL/U-Boot changes
create_bootbin kr260
boot kr260 qspi /media/$USER/boot
```

For a card that has not been written yet, start with `sd kr260` (or
`sd kr260 --netboot` / `--netboot-sd`) to write the `.wic` and install
the desired boot script in one step.

### Typical flows

#### Offline deployment (no networking)

1. `build_all kr260`
2. `sd kr260 --local /dev/sdb` (or `sd kr260` then
   `boot kr260 local /dev/sdb`)
3. Stage/update QSPI on the board's card with `boot kr260 qspi /media/$USER/boot`
   (or `kr260_provision kr260` for the first bring-up on old firmware).
4. Insert the card and power-cycle. No host network/TFTP/NFS is needed.

#### Development with networking

1. One-time: `MPSOC_HOST_TFTP_IP=<host-ip> pxe_server kr260`
2. Seed the card once: `sd kr260 --netboot /dev/sdb`
3. Edit PL/PS sources and run `build_yocto_project kr260` or
   `build_all kr260`. Artifacts are republished automatically.
4. Power-cycle the board; it fetches the new bitstream/kernel/DTB over TFTP
   and mounts the refreshed NFS root (or SD root with `netboot-sd`).
5. Switch back to offline boot at any time with `boot kr260 local`.

#### Boot media checklist

Run `board kr260` and `boot_status kr260` before booting:

- QSPI firmware (`boot.bin`) was built from the same XSA as the DTB/bitstream.
- The card boot partition has `boot.scr` for the selected mode (and for local
  boot, `Image`, `system.dtb`, `system.bit`).
- For network boot: Ethernet is in the KR260 lower-right port, the host has
  `MPSOC_HOST_TFTP_IP` configured, `tftpd-hpa` serves the TFTP root, and the
  NFS export exists (`/etc/exports`).
- The board and host are on the same subnet; if the board got a DHCP address,
  use that address for SSH/`hello` (`MPSOC_BOARD_HOST=<board-ip>`).

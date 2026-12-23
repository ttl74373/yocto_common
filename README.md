# yocto_common

Push-button Linux bring-up for AMD/Xilinx MPSoC boards. One checkout contains a
common build infrastructure plus per-board folders so multiple boards can share
the same flow.

What this gives you:

- Vivado PL build for the selected target board (including the AXI-Lite +
  AXI-DMA demo IP).
- Yocto Linux image build using the Xilinx `rel-v2024.2` manifest.
- SD card image flashing and optional TFTP/NFS boot helpers.
- A standard C++ `mpsoc-hello` app that tests PS<->PL communication:
  - AXI-Lite write/read/verify.
  - AXI-MM DMA stream loopback write/read/verify.

## Repository layout

```text
setupProj.sh                  Thin entrypoint to source (loads helpers)
mpsoc/
  pl/
    common/                   Shared RTL/build conventions (mpsoc_axi_regs.v)
    <target>/                 Target Vivado scripts (builds XSA)
  ps/
    common/                   Shared scripts, config templates, Yocto layer + apps
      scripts/                Build/deploy/SD/NFS/serial/hello helpers
      conf/                   Common local.conf fragment template
      apps/                   mpsoc-hello C++ app and mpsoc-dma kernel module
      meta-mpsoc/             Yocto layer with recipes for the app + module
    <target>/                 Target profile, config fragment, U-Boot scripts
doc/
  setup.md                    ELI5 build/boot/test walkthrough
  architecture.md             How common vs target folders work
  targets.md                  Per-board quick reference + adding a board checklist
```

## Available targets

Each target has its own README with board-specific details (machine name,
addresses, serial/Ethernet settings, boot quirks, and commands):

| Target | Status | Instructions |
| --- | --- | --- |
| KR260 | Implemented | [PS target README](mpsoc/ps/kr260/README.md), [PL README](mpsoc/pl/kr260/README.md) |
| ZCU102 | Planned | [PS target README](mpsoc/ps/zcu102/README.md), [PL README](mpsoc/pl/zcu102/README.md) |
| Genesys ZU-5EV | Planned | [PS target README](mpsoc/ps/genesyszuev5/README.md), [PL README](mpsoc/pl/genesyszuev5/README.md) |

Also see [`doc/targets.md`](doc/targets.md) for the target summary and
[`doc/architecture.md`](doc/architecture.md) for how to add a new board.

## Prerequisites (all targets)

- Supported Ubuntu Linux host (22.04 LTS recommended) with plenty of disk space.
- AMD/Xilinx Vivado/Vitis 2024.2 installed at
  `/opt/Xilinx/Vivado/2024.2` (override `MPSOC_XILINX_TOOLS_PATH` in the
  target profile if yours is elsewhere).
- A Xilinx license that allows the IP used by the PL design.
- The target board, an SD card, USB serial cable, Ethernet cable, and power
  supply.
- `sudo` access on the host for package installs and SD/TFTP/NFS setup.

## Step-by-step instructions (general)

The commands below work for any implemented target. Replace `<target>` with the
target name (for example `kr260`). Check the target README listed above before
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

`mpsoc_configure` renders the target/common `local.conf` fragments, adds the
`meta-mpsoc` layer (which packages `mpsoc-hello` and `mpsoc-dma`), and wires the
target XSA into the build. `mpsoc_yocto_build` runs the target's BitBake image
(for example `core-image-minimal`). A clean build can take 1.5 to 4 hours.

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

### 6. Prepare boot files (optional TFTP)

```bash
mpsoc_deploy <target>
```

This generates `boot.scr` from the target's U-Boot script template and copies
the kernel, DTB, and `boot.scr` into the target's TFTP directory. The exact
target/boot filenames are defined in the target profile and README.

Optional NFS root setup (prompt-driven, modifies `/etc/exports` and restarts
the NFS service):

```bash
mpsoc_nfs <target>
```

### 7. Flash the SD card

```bash
mpsoc_sd <target>
```

The command lists block devices, asks for the SD card device, checks that it is
not the host root disk, requires an explicit confirmation, unmounts existing SD
partitions, writes the `.wic` image, and syncs.

For non-interactive use (be very careful with the device name):

```bash
MPSOC_SD_DEV=/dev/sdX MPSOC_ASSUME_YES=1 mpsoc_sd <target>
```

### 8. Load and boot on the target board

Follow the target README for board-specific steps (which Ethernet port, serial
device, boot switches/scripts, and whether TFTP/NFS is used). The general flow is:

1. Insert the flashed SD card into the board.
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
   for the default IP/user).

Run `mpsoc_board <target>` at any time to print an ELI5 checklist with the
target's configured serial, network, and boot settings.

### 9. Test the hello-world app on the board

From the host, once the board is booted and reachable over SSH:

```bash
mpsoc_hello <target>
```

This runs the installed `/usr/bin/mpsoc-hello` self-test on the board with the
target's AXI-Lite and DMA settings. The app checks:

- AXI-Lite register write/read/verify.
- AXI-DMA MM2S/S2MM stream loopback write/read/verify.

Expected final line: `RESULT: PASS`.

You can also run it directly on the board:

```bash
mpsoc-hello --help
mpsoc-hello selftest --reg-base <axi-lite-base> --dma-dev /dev/mpsoc_dma
```

## One-shot build

After the environment is ready, the build steps can be run together:

```bash
source setupProj.sh
mpsoc_build_all <target>
```

This runs PL build -> host dependencies -> repo sync -> Yocto configure/build ->
TFTP deploy. It does not flash the SD card or modify the board; those remain
explicit commands.

Notes on repeatability:

- `mpsoc_deps` checks what is already installed and skips `apt-get` when the
  required packages/tools are present; otherwise it uses `sudo` to install only
  the missing packages and downloads the `repo` tool if needed.
- `mpsoc_repo` is safe to re-run; if the Yocto tree already exists it just
  runs `repo sync` again.
- `mpsoc_configure` is safe to re-run and always rewrites the managed
  `conf/mpsoc-local.conf` fragment from the templates.
- `mpsoc_deploy` writes to `MPSOC_TFTP_DIR` (for KR260 the default is
  `/var/lib/tftpboot/Kria_KR260_yocto`). If that directory is root-owned, the
  script uses `sudo`; to avoid a password prompt, export a user-writable
  `MPSOC_TFTP_DIR` and point your TFTP server at it.

## Useful overrides

| Variable | Purpose |
| --- | --- |
| `MPSOC_YOCTO_DIR` | Yocto build area (default set by target profile) |
| `MPSOC_XSA_FILE` | Reuse an existing XSA instead of building PL |
| `MPSOC_TFTP_DIR` | Host TFTP output directory (use a writable path to avoid `sudo`) |
| `MPSOC_NFS_EXPORT_DIR` | Host NFS root directory |
| `MPSOC_SD_DEV=/dev/sdX` | Non-interactive SD target (still requires `MPSOC_ASSUME_YES=1`) |
| `MPSOC_NONINTERACTIVE=1` | Prefer defaults/no prompts |
| `MPSOC_ASSUME_YES=1` | Auto-confirm prompt-driven actions (use carefully) |
| `MPSOC_CLEAN_HEADERS=1` | Run `bitbake -c cleanall linux-libc-headers` before building |
| `MPSOC_TAR_BIN=/path/to/tar` | Use a specific host `tar` binary for BitBake (legacy tar for pseudo 1.9.0 compatibility) |

## More documentation

- [doc/setup.md](doc/setup.md) — ELI5 walkthrough, including the current KR260
  example and troubleshooting.
- [doc/architecture.md](doc/architecture.md) — common vs target layout, PL<->PS
  contract, and how to add a board.
- [doc/targets.md](doc/targets.md) — target quick reference and board checklist.
- [mpsoc/ps/kr260/README.md](mpsoc/ps/kr260/README.md) — KR260-specific setup.

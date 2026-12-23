# Repository architecture

The goal is to keep one copy of the common build logic and one small folder per
board, so adding a board does not copy/paste the whole flow.

## Directory rules

```text
mpsoc/
  pl/
    common/        # RTL and Tcl/build conventions shared by every board
    <board>/       # Board-specific Vivado scripts, part number, board flow, XSA
  ps/
    common/        # Shared scripts, config templates, Yocto layer, hello app
    <board>/       # Board-specific profile, Yocto conf fragment, U-Boot scripts
```

`<board>` is currently `kr260`, with placeholders for `zcu102` and
`genesyszuev5`.

### What belongs in `common`

PL common:

- Reusable RTL (`mpsoc_axi_regs.v`) and shared Tcl helper functions/conventions.
- No board-specific part numbers, XDC files, or board IP config.

PS common:

- `scripts/common.sh`: target loading, logging, prompt/confirm helpers,
  template rendering, Yocto environment execution.
- `scripts/pl.sh`: build plugin for the PL.
- `scripts/yocto.sh`: dependencies, repo init/sync, config generation, bitbake.
- `scripts/deploy.sh`: TFTP deploy, `boot.scr` generation, optional NFS setup.
- `scripts/sdcard.sh`: safe SD-card device selection and flashing.
- `scripts/hello.sh`: serial console, board prompts, on-target hello test.
- `scripts/main.sh`: top-level `mpsoc_*` commands and compatibility aliases.
- `conf/mpsoc-common.conf.in`: common Yocto `local.conf` fragment template.
- `apps/mpsoc-hello/mpsoc-hello.cpp`: standard C++ hardware self-test app.
- `apps/mpsoc-dma/mpsoc_dma.c`: generic AXI DMA loopback kernel helper.
- `meta-mpsoc/`: Yocto layer packaging the common app and kernel module, plus
  `recipes-bsp/hdf/external-hdf_%.bbappend` which points `HDF_URI` at the
  target's locally built XSA (`MPSOC_XSA_PATH`).

### What belongs in a board folder

PL board folder:

- `scripts/syn_par.tcl` (or equivalent) that builds the board's PL and exports
  an XSA.
- Any board-specific constraints, Tcl, or block-design settings.

PS board folder:

- `profile.sh`: the single source of truth for the board. Defines at least:
  - `MPSOC_IMPLEMENTED=1`
  - `MPSOC_MACHINE`
  - Yocto manifest URL/branch
  - `MPSOC_YOCTO_DIR`, `MPSOC_XILINX_TOOLS_PATH`
  - `MPSOC_PL_SCRIPT_DIR`, `MPSOC_XSA_FILE`
  - image name, SD image glob, kernel/DTB/boot-script names
  - TFTP/NFS/serial/network defaults
  - AXI-Lite and DMA base addresses/device names for hello-world
- `conf/mpsoc-target.conf.in`: board-specific Yocto fragment template (at
  minimum `MACHINE` and `MPSOC_XSA_PATH`; may also set image/boot variables such
  as `INITRAMFS_IMAGE` and `IMAGE_BOOT_FILES`).
- `boot/cmd.scr` and optional `boot/cmd-nfs.scr`: U-Boot script templates with
  `@MPSOC_*@` placeholders rendered by the scripts.
- `README.md`: quick board notes, addresses, quirks.

## Target profile mechanism

`source setupProj.sh` loads the common libraries. Any top-level command first
calls `mpsoc_select_target`, which sources `mpsoc/ps/<target>/profile.sh` and
validates required variables. Common code must never mention a board name,
machine name, or device path directly.

The Yocto configuration is not edited by regex against `conf/local.conf`.
Instead:

1. `mpsoc_configure_yocto` renders `conf/mpsoc-local.conf` in the build
   directory from the common + target templates.
2. It adds one managed `include conf/mpsoc-local.conf` line to the generated
   `conf/local.conf`.
3. It adds `mpsoc/ps/common/meta-mpsoc` to `bblayers.conf` via
   `bitbake-layers add-layer` when needed. That layer's `external-hdf`
   bbappend overrides the machine `HDF_URI` with `file://${MPSOC_XSA_PATH}` so
   the Yocto build consumes the XSA from `mpsoc_pl`.

## PL <-> PS contract for hello-world

For KR260 the contract between PL and software is:

| Item | Address/path | Purpose |
| --- | --- | --- |
| AXI GPIO | `0x80000000` | Existing board PMOD GPIO |
| AXI INTC | `0x80010000` | Existing interrupt controller |
| `mpsoc_axi_regs` | `0x80020000` | AXI-Lite write/read/verify registers |
| AXI DMA S_AXI_LITE | `0x80030000` | DMA control registers |
| DMA device | `/dev/mpsoc_dma` | Kernel helper for safe DMA loopback |
| DMA DDR path | PS `S_AXI_HP0_FPD` | DMA MM2S/S2MM memory access |

`mpsoc-hello` uses `/dev/mem` for the AXI-Lite register block and the
`mpsoc-dma` kernel module's ioctl for the DMA loopback. The kernel module uses
`dma_alloc_coherent` and polls the DMA status registers with a timeout, so no
extra device-tree interrupt changes are required for the demo.

## Adding a new board (checklist)

1. Create `mpsoc/pl/<board>/scripts/` and add board-specific Vivado scripts
   that output an XSA. Reuse `mpsoc/pl/common/rtl/` where useful.
2. Create `mpsoc/ps/<board>/profile.sh` based on `kr260/profile.sh`; set
   `MPSOC_IMPLEMENTED=1` only when the target actually builds.
3. Add `mpsoc/ps/<board>/conf/mpsoc-target.conf.in` with `MACHINE` and
   `MPSOC_XSA_PATH` placeholders (plus any board-specific image/boot overrides).
4. Add U-Boot script template(s) under `mpsoc/ps/<board>/boot/`.
5. Put the board's AXI-Lite/DMA addresses into the profile; adjust the app only
   if the board needs a different driver/access mechanism.
6. Add `mpsoc/ps/<board>/README.md` and update `doc/targets.md`.
7. Validate with `mpsoc_status <board>`, `mpsoc_pl <board>`, Yocto build and boot,
   then `mpsoc_hello <board>`.

Common-script rule: before finishing a board port, search for hardcoded target
names/paths in `mpsoc/ps/common` (for example `grep -R kr260 mpsoc/ps/common`)
and remove anything that belongs in the board folder.

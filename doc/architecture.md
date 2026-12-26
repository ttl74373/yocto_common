# Repository architecture

The goal is to keep one copy of the common build logic and one small folder per
board, so adding a board does not copy/paste the whole flow.

## Directory rules

```text
mpsoc/
  contracts/       # PL<->PS interface contracts (module.json + generated DT overlay)
    <module>/
      module.json  # Register/interface/owner/UI descriptor (single source of truth)
      <module>.dtso
      README.md
  pl/
    modules/       # PL module sources: RTL, GHDL sim, constraints
      <module>/
    common/        # Shared PL docs and Tcl/build conventions
    <board>/       # Board-specific Vivado scripts, part number, board flow, XSA
  ps/
    modules/       # PS module sources: drivers/services/libs/apps/UI/host scripts
      <module>/
      webserver/   # Shared register GUI/webserver service module + docs/tests
      mpsoc-dma/   # Generic AXI DMA loopback kernel helper
    common/        # Shared scripts, config templates, Yocto layer
    <board>/       # Board-specific profile, Yocto conf fragment, U-Boot scripts
  systems/         # Integration products composing modules
    <system>/
      README.md    # System overview
      system.conf  # Modules, version requirements, overlays, packages, tests, owner
      sw/app/      # Integration app/service sources
      sw/tests/    # System tests (optional)
      rtl/ dt/ scripts/  # Optional system-level PL wiring/DT/helpers
```

`<board>` is currently `kr260`, with placeholders for `zcu102` and
`genesyszuev5`.

### What belongs in `contracts`, `pl/modules`, `ps/modules`, `common`, and target folders

Modules are split by source type consistent with the repo's `pl`/`ps` layout:

- `mpsoc/pl/modules/<module>/`: PL sources (`rtl/`, `sim/`, constraints).
- `mpsoc/ps/modules/<module>/`: PS sources (`sw/python`, `sw/cpp`, `sw/tests`,
  `sw/apps`, `sw/web`, `scripts/`), plus PS-only modules such as `webserver`
  and `mpsoc-dma`.
- `mpsoc/contracts/<module>/`: cross-boundary shared contract —
  `module.json` (register/interface/UI metadata), generated `<module>.dtso`,
  and `README.md`. `module.json` holds the logical register map/interface;
  physical base/size and clock live in board profile settings
  (`MPSOC_AXI_LITE_BASE/SIZE`, `MPSOC_PL_CLOCK_HZ`).
- A module name is the shared key across all three paths. Create only the
  side(s) a module needs (PL-only, PS-only, or PL+PS).
- A system (`mpsoc/systems/<system>/`) composes modules into an integration
  product: `system.conf` lists modules/version requirements/overlays/packages/
  test commands/owner, and `sw/app/` holds the integration app/service/tests.
  Systems should be board-agnostic.
- Targets select a system via `MPSOC_SYSTEM` in their profile;
  `ps/common/scripts/systems.sh` loads `system.conf`, which enables modules
  through `MPSOC_MODULES`. `modules.sh` resolves PL/PS/contract paths and loads
  enabled host scripts. No per-module manifest is required for the standard
  layout.
- Yocto recipes stay in the `meta-mpsoc` layer as thin packaging wrappers that
  reference `${MPSOC_CONTRACTS_DIR}/<module>/...`,
  `${MPSOC_PS_MODULES_DIR}/<module>/...`, or `${MPSOC_SYSTEMS_DIR}/...`.
- No board-specific part numbers, XDC files, or board IP config in modules.

PS common:

- `scripts/common.sh`: target loading, logging, prompt/confirm helpers,
  template rendering, Yocto environment execution.
- `scripts/pl.sh`: build plugin for the PL.
- `scripts/yocto.sh`: dependencies, repo init/sync, config generation, bitbake.
- `scripts/deploy.sh`: netboot/TFTP artifact publish, `boot.scr`/`boot-sd.scr`
  generation, TFTP/NFS server setup, and NFS root refresh.
- `scripts/sdcard.sh`: safe SD-card device selection and flashing.
- `scripts/hello.sh`: serial console, board prompts, on-target hello test.
- `scripts/webserver.sh`: host helpers for the AXI-Lite register webserver.
- `scripts/main.sh`: canonical top-level commands (`build_all`, `build_pl`, `build_ps`, `build_*`, `system_build`, `validate`, `ci`, ...).
- `scripts/module_meta.py`: module metadata validation and DT overlay generation.
- `scripts/systems.sh`: system.conf discovery/loading/validation.
- `scripts/quality.sh`: `module_test`, `validate`, `ci`,
  `system_build`, and `system_test`.
- `conf/mpsoc-common.conf.in`: common Yocto `local.conf` fragment template
  (renders `@MPSOC_SYSTEM_PACKAGES@` from the selected system).
- `systems/<system>/sw/app/`: system integration apps/services (for example
  `mpsoc-hello`), which consume module libraries from
  `ps/modules/<module>/sw/cpp` and/or `sw/python`.
- `ps/modules/mpsoc-dma/`: generic AXI DMA loopback kernel helper.
- `ps/modules/common/`: shared PS module infrastructure (`python/mpsoc_module.py`,
  `cpp/mpsoc_module.*`, `apps/module_cli.*`, `tests/module_test_cli.py`,
  `web/`, `scripts/`); module directories are thin adapters over it.
- `ps/modules/webserver/`: self-contained PS service module for the shared
  register GUI webserver (`mpsoc_webserver.py`, `module_registry.py`,
  `static/`, `tests/`, and its own `README.md`/`docs/` with architecture and
  device-tree diagrams). Module-specific register helpers/adapters live under
  `ps/modules/<module>/sw/` and contracts under `contracts/<module>/`.
- `meta-mpsoc/`: Yocto layer packaging the common app and kernel module plus:
  - `recipes-bsp/hdf/external-hdf_%.bbappend`, which points `HDF_URI` at the
    target's locally built XSA (`MPSOC_XSA_PATH`).
  - `recipes-bsp/device-tree/device-tree.bbappend`, which builds the enabled
    module overlays (currently `my_module.dtso` from
    `${MPSOC_CONTRACTS_DIR}/my_module`) and bundles them into the generated
    board DTB (adding `xlnx,num-regs` and providing the register node if the
    XSA generator does not emit it).
  - `recipes-bsp/bitstream/mpsoc-bitstream_1.0.bb`, which extracts the PL
    bitstream from the XSA as `system.bit`, packages it in `/boot`, and provides
    `virtual/bitstream` (installing `download-${MACHINE}.bit` in the recipe
    sysroot) so `xilinx-bootbin` can build a QSPI `boot.bin`.
  - `recipes-bsp/u-boot/u-boot-xlnx-scr.bbappend`, which overrides the packaged
    `boot.scr` so it attempts to program `system.bit` with `fpga loadb` before
    `booti`. If the PL was already configured by `boot.bin`, a failed reload is
    only a warning and boot continues.

Boot chain for the KR260:

1. BootROM loads `boot.bin` from QSPI: FSBL configures the PS clocks and PS-PL
   AXI interface, loads the PL bitstream, and starts PMUFW/ATF/U-Boot (all built
   from the same XSA by `create_bootbin`).
2. U-Boot scans boot media for `boot.scr`, `Image`, `system.dtb` (and optionally
   `system.bit` as a fallback). On KR260 the stock U-Boot environment scans USB
   (`usb0`..`usb4`) for `boot.scr`; some targets also scan SD/eMMC. If the boot
   partition contains `qspi_update.bin` (placed by `qspi`), `boot.scr`
   first writes it to QSPI, deletes the marker, and resets, so the next boot
   uses the matching firmware. For boards whose old QSPI firmware is locked or
   mismatched, `kr260_provision` stages a PL-disabled rescue DTB plus
   `flash_unlock`/`flashcp`, boots rescue Linux with the QSPI partition table
   intact, writes `boot.bin` to the writable Image A slot from Linux MTD,
   restores the normal DTB, and resets (power-cycle if old firmware hangs).
3. Linux boots with a DTB generated from the same XSA, so the PL AXI nodes are
   present and accessible.

The QSPI `boot.bin` must be rebuilt and flashed whenever the XSA/FSBL/PMUFW or
U-Boot changes. An old QSPI firmware (for example a 2022.1 factory image) boots
U-Boot but configures a different PS PLL/clock plan than the new 2024.2 XSA;
Linux then faults with an `SError` (e.g. in `xintc_read` at `0x80010000`) on the
first PL register access.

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
calls `select_target`, which sources `mpsoc/ps/<target>/profile.sh` and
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
   the Yocto build consumes the XSA from `build_pl`.

## PL <-> PS contract for hello-world

For KR260 the contract between PL and software is:

| Item | Address/path | Purpose |
| --- | --- | --- |
| PL bitstream | `system.bit` / `boot.bin` | Extracted from the XSA; embedded in QSPI `boot.bin` and also loadable by `boot.scr` as a fallback |
| AXI GPIO | `0x80000000` | Existing board PMOD GPIO |
| AXI INTC | `0x80010000` | Existing interrupt controller |
| `my_module` | `0x80020000` | AXI-Lite registers + loadable counter (DT node from XSA + `my_module.dtso` overlay) |
| Webserver GUI | `http://<board-ip>:8080/` | `mpsoc-webserver.service`, controls the `my_module` registers |
| AXI DMA S_AXI_LITE | `0x80030000` | DMA control registers |
| DMA device | `/dev/mpsoc_dma` | Kernel helper for safe DMA loopback |
| DMA DDR path | PS `S_AXI_HP0_FPD` | DMA MM2S/S2MM memory access |

`mpsoc-hello` discovers the AXI-Lite register block from the
`my_module` device-tree node and maps it with UIO (falling back to `/dev/mem`); the
`mpsoc-dma` kernel module discovers the AXI DMA base from the device-tree DMA
node before mapping its registers. The module uses `dma_alloc_coherent` and
polls the DMA status registers with a timeout, so no extra device-tree
interrupt changes are required for the demo. The `mpsoc-webserver` GUI and
`test-my-module` script also locate the register block from the `my_module`
device-tree node and share the module's register access code
(`mpsoc/ps/modules/my_module/sw/python/my_module.py`). Overrides (`--base`,
`--count`, `dma_base=...`) remain available for debugging.

## Adding a new board (checklist)

1. Create `mpsoc/pl/<board>/scripts/` and add board-specific Vivado scripts
   that output an XSA. Reuse `mpsoc/pl/modules/` and `mpsoc/ps/modules/` where useful.
2. Create `mpsoc/ps/<board>/profile.sh` based on `kr260/profile.sh`; set
   `MPSOC_IMPLEMENTED=1` only when the target actually builds.
3. Add `mpsoc/ps/<board>/conf/mpsoc-target.conf.in` with `MACHINE` and
   `MPSOC_XSA_PATH` placeholders (plus any board-specific image/boot overrides).
4. Add U-Boot script template(s) under `mpsoc/ps/<board>/boot/`.
5. Put the board's AXI-Lite/DMA addresses into the profile; adjust the app only
   if the board needs a different driver/access mechanism.
6. Add `mpsoc/ps/<board>/README.md` and update `doc/targets.md`.
7. Validate with `status <board>`, `build_pl <board>`, Yocto build and boot,
   then `hello <board>`.

Common-script rule: before finishing a board port, search for hardcoded target
names/paths in `mpsoc/ps/common` (for example `grep -R kr260 mpsoc/ps/common`)
and remove anything that belongs in the board folder.

# Architecture

How the repo is organized. Combines `architecture.md`, `repository_layout.md`, and `modules.md`.

## Repository architecture

The goal is to keep one copy of the common build logic and one small folder per
board, so adding a board does not copy/paste the whole flow.

### Directory rules

```text
mpsoc/
  pl/
    modules/       # Target-agnostic reusable PL modules/units
      my_module/
        README.md
        my_module.dtso
        rtl/
        sim/
      mpsoc_0_top/ # Target-agnostic top level for the mpsoc_0_top image
        README.md
        rtl/mpsoc_0_top.vhd
    images/        # Target-specific PL wrappers, mirroring images/<image>/<target>/
      mpsoc_0_top/
        kr260/
          README.md
          scripts/syn_par.tcl
          scripts/build_targets.tcl
          scripts/build.sh
          ip/block_diagram.tcl
          src/mpsoc_0_top_kr260.vhd
          src/mpsoc_0_top_kr260.xdc
        zcu102/ genesyszuev5/  # planned target placeholders
    common/        # Shared PL docs and Tcl/build conventions
  ps/
    modules/       # Reusable PS modules (same names as PL modules)
      my_module/
        README.md
        module.json
        sw/
        scripts/
    images/        # Images: target-agnostic composition + target wrappers
      mpsoc_0_top/
        README.md
        image.conf
        sw/app/    # Integration app/service sources
        kr260/     # Target-specific PS wrapper
          profile.sh
          conf/mpsoc-target.conf.in
          boot/cmd.scr boot/cmd-nfs.scr
          README.md
        zcu102/ genesyszuev5/  # planned target placeholders
    common/        # Shared scripts, config templates, Yocto layer, shared apps
    python/        # Shared webserver/GUI and host tests
```

`<board>` is currently `kr260`, with placeholders for `zcu102` and
`genesyszuev5`. Images may add target wrappers as they are ported.

#### What belongs in modules, images, common, and target folders

Modules (`mpsoc/pl/modules/<module>/` + `mpsoc/ps/modules/<module>/`):

- A module is a reusable functional unit, split along the PL/PS boundary with
  the module name as the shared key. On the PL side: `README.md`,
  `rtl/<module>.vhd`, optional `<module>.dtso`, `sim/`. On the PS side:
  `README.md`, `module.json` (for register blocks), `sw/`, `scripts/`.
  The PL top-level module (`mpsoc_0_top`) is target-agnostic and has no
  register contract; block contracts such as `my_module` carry `module.json`
  and `module.dtso`. `module.json` holds the logical register map/interface;
  physical base/size and clock live in board profile settings
  (`MPSOC_AXI_LITE_BASE/SIZE`, `MPSOC_PL_CLOCK_HZ`).
- Images (`mpsoc/ps/images/<image>/`) compose modules into a product:
  `image.conf` lists modules/version requirements/overlays/packages/test
  commands/owner, and `sw/app/` holds the integration app/service/tests.
  Images are board-agnostic; target-specific wrappers live under
  `mpsoc/ps/images/<image>/<target>/` (PS profile/conf/boot) and
  `mpsoc/pl/images/<image>/<target>/` (Vivado `syn_par.tcl` + VHDL top such as
  `mpsoc_0_top_kr260.vhd` + constraints such as `mpsoc_0_top_kr260.xdc`). The
  block diagram definition lives under
  `mpsoc/pl/images/<image>/<target>/ip/block_diagram.tcl` and is instantiated
  by the VHDL top.
- The PL wrapper instantiates the target-agnostic top module of the same name
  (`mpsoc/pl/modules/<image>/rtl/<image>.vhd`), following the same pattern as
  the `modules/` + `images/<image>/<target>/` layout.
- Targets select an image via the target wrapper's `profile.sh` (`MPSOC_IMAGE`);
  `ps/common/scripts/images.sh` loads `image.conf`, which enables modules
  through `MPSOC_MODULES`. `modules.sh` resolves PL/PS module paths and loads
  enabled host scripts.
- Yocto recipes stay in the `meta-mpsoc` layer as thin packaging wrappers that
  reference `${MPSOC_PL_MODULES_DIR}/<module>/...`,
  `${MPSOC_PS_MODULES_DIR}/<module>/...`, `${MPSOC_PL_IMAGES_DIR}/<image>/...`,
  `${MPSOC_IMAGES_DIR}/<image>/...`, or target wrapper paths.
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
- `scripts/main.sh`: canonical top-level commands (`build_all`, `build_pl`, `build_ps`, `build_*`, `image_build`, `validate`, `ci`, ...).
- `scripts/module_meta.py`: module metadata validation and DT overlay generation.
- `scripts/images.sh`: image.conf discovery/loading/validation.
- `scripts/quality.sh`: `module_test`, `validate`, local host-side `ci`
  (implemented targets only; no hosted CI workflow and no Vivado/Yocto/hardware
  runs), `image_build`, and `image_test`.
- `conf/mpsoc-common.conf.in`: common Yocto `local.conf` fragment template
  (renders `@MPSOC_IMAGE_PACKAGES@` from the selected image).
- `images/<image>/sw/app/`: image integration apps/services (for example
  `mpsoc-hello`), which consume module libraries from `ps/modules/<module>/sw/cpp`
  and/or `sw/python`.
- `apps/mpsoc-dma/mpsoc_dma.c`: generic AXI DMA loopback kernel helper.
- `python/`: `webserver.py` + `static/` (shared register GUI webserver),
  `module_registry.py` (descriptor discovery), and host tests.
  Module-specific helpers/adapters live in the module's `sw/` tree (for example
  `ps/modules/my_module/sw/python/my_module.py`, which reads `module.json` for
  register metadata, device-tree discovery, UIO mapping, and `test_my_module.py`).
- `meta-mpsoc/`: Yocto layer packaging the common app and kernel module plus:
  - `recipes-bsp/hdf/external-hdf_%.bbappend`, which points `HDF_URI` at the
    target's locally built XSA (`MPSOC_XSA_PATH`).
  - `recipes-bsp/device-tree/device-tree.bbappend`, which builds the enabled
    module overlay (currently `my_module.dtso` from
    `${MPSOC_PL_MODULES_DIR}/my_module`) and bundles it into the generated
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

#### What belongs in a board folder

PL target wrapper folder (`mpsoc/pl/images/<image>/<board>/`):

- `scripts/syn_par.tcl` (or equivalent) that builds the board's PL and exports
  an XSA.
- `src/<image>_<board>.vhd`: board wrapper instantiating the target-agnostic
  top module `mpsoc/pl/modules/<image>/rtl/<image>.vhd`.
- Any board-specific constraints, Tcl, or block-design settings.

PS target wrapper folder (`mpsoc/ps/images/<image>/<board>/`):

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

### Target profile mechanism

`source setupProj.sh` loads the common libraries. Any target-taking command
first calls `mpsoc_select_target`, which locates the target wrapper profile at
`mpsoc/ps/images/<image>/<target>/profile.sh` and validates required variables.
Common code must never mention a board name, machine name, or device path
directly.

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

### PL <-> PS contract for hello-world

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

### Adding a new board (checklist)

1. Create the display target wrapper on the PL side:
   `mpsoc/pl/images/<image>/<board>/` with `scripts/syn_par.tcl`,
   `scripts/build_targets.tcl`, `scripts/build.sh`, and
   `src/<image>_<board>.vhd` instantiating the target-agnostic top module
   `mpsoc/pl/modules/<image>/rtl/<image>.vhd`. Reuse the split
   `pl/modules/` and `ps/modules/` trees where useful.
2. Create the target wrapper on the PS side:
   `mpsoc/ps/images/<image>/<board>/profile.sh` based on
   `kr260/profile.sh`; set `MPSOC_IMPLEMENTED=1` only when the target actually
   builds.
3. Add `mpsoc/ps/images/<image>/<board>/conf/mpsoc-target.conf.in` with
   `MACHINE` and `MPSOC_XSA_PATH` placeholders (plus any board-specific
   image/boot overrides).
4. Add U-Boot script template(s) under
   `mpsoc/ps/images/<image>/<board>/boot/`.
5. Put the board's AXI-Lite/DMA addresses into the profile; adjust the app only
   if the board needs a different driver/access mechanism.
6. Add `mpsoc/ps/images/<image>/<board>/README.md` and update
   `doc/targets.md`.
7. Validate with `build_pl <board>`, Yocto build and boot, then
   `hello <board>` (and `validate <board>` where supported).

Common-script rule: before finishing a board port, search for hardcoded target
names/paths in `mpsoc/ps/common` (for example `grep -R kr260 mpsoc/ps/common`)
and remove anything that belongs in the board folder.

## Repository layout

```text
setupProj.sh                  Thin entrypoint to source (loads helpers)
mpsoc/
  pl/
    modules/                  Target-agnostic reusable PL modules
      my_module/
        README.md             PL-side overview and integration notes
        my_module.dtso        Generated PL<->PS DT overlay (board mapping applied)
        rtl/                  VHDL AXI4-Lite module
        sim/                  GHDL testbench + runner
      mpsoc_0_top/
        README.md             Target-agnostic PL top level
        rtl/mpsoc_0_top.vhd
    images/                   Target-specific PL wrappers (images/<image>/<target>/)
      mpsoc_0_top/
        kr260/
          README.md
          ip/block_diagram.tcl
          scripts/            syn_par.tcl, build_targets.tcl, build.sh (builds XSA)
          src/mpsoc_0_top_kr260.vhd
          src/mpsoc_0_top_kr260.xdc
        zcu102/ genesyszuev5/ # planned target placeholders
    common/                   Shared PL docs/conventions
  ps/
    modules/                  Reusable PS modules (same names as PL modules)
      my_module/
        README.md             PS-side overview, software and usage notes
        module.json           Register/interface/owner descriptor
        sw/                   Reusable C++/Python libs, tests, demo app
        scripts/              Host helpers loaded for enabled modules
    images/                   Images: composition + target-specific PS wrappers
      mpsoc_0_top/
        README.md             Image overview
        image.conf            Modules, requirements, overlays, packages, tests, owner
        sw/app/               Integration self-test app (mpsoc-hello)
        kr260/
          profile.sh          Target profile
          conf/               Yocto config fragment
          boot/               U-Boot script templates
          README.md           KR260 target notes
        zcu102/ genesyszuev5/ # planned target placeholders
    common/                   Shared scripts, config templates, Yocto layer + shared apps
      scripts/                Build/boot helpers, modules.sh, images.sh, quality.sh, module_meta.py
      conf/                   Common local.conf fragment template
      apps/                   mpsoc-dma (shared non-module kernel helper)
      meta-mpsoc/             Yocto layer: thin recipes, bitstream, boot.scr, BOOT.bin
    python/                   Shared webserver/GUI, module_registry.py, host tests
doc/
  setup.md                    ELI5 build/boot/test walkthrough
  architecture.md             How modules/images/targets fit together
  targets.md                  Per-board quick reference + adding a board checklist
  build.md                    One-shot build + detailed step-by-step flow
  useful_overrides.md         Environment variable overrides
  prerequisites.md            Host/software/hardware prerequisites
  available_targets.md        Implemented and planned target list
  modules.md                  Module/image layout, metadata, tests, CI, how to add
  scripts.md                  Script hierarchy and command dispatch
  more_documentation.md       Links to the detailed docs
```

Targets select an image through the target wrapper profile (`MPSOC_IMAGE`);
the image's `image.conf` explicitly enables modules (`MPSOC_MODULES`), packages,
overlays, requirements, and test commands. Module artifacts are split along the
PL/PS boundary: `mpsoc/pl/modules/<name>/` owns RTL, simulation, and the DT
overlay; `mpsoc/ps/modules/<name>/` owns `module.json`, reusable software, and
host scripts. Integration SW lives under `mpsoc/ps/images/<image>/sw/`. The
Yocto layer keeps thin packaging recipes that reference
`MPSOC_PL_MODULES_DIR`, `MPSOC_PS_MODULES_DIR`, `MPSOC_PL_IMAGES_DIR`,
`MPSOC_IMAGES_DIR`, and board target wrapper paths.

## Modules and images

* A module is a reusable functional unit split across the PL and PS trees; the
  module name is the shared key between the two sides.
* `my_module` is an example register-block module.
* `mpsoc_0_top` is the example target-agnostic PL top-level module.

```text
mpsoc/pl/modules/my_module/
  README.md                PL-side overview and integration notes
  my_module.dtso           generated from module.json + board base/size
  rtl/my_module.vhd
  sim/
    README.md
    tb_my_module.vhd
    run_ghdl.sh

mpsoc/ps/modules/my_module/
  README.md                PS-side overview, software/usage notes
  module.json              single source of truth for registers/interface
  sw/python/my_module.py   reusable Python library (reads module.json)
  sw/cpp/include/my_module.hpp  reusable C++ API/constants
  sw/cpp/my_module.cpp     reusable C++ library (DT/UIO/mmap/register API)
  sw/tests/test_my_module.py    unit test
  sw/apps/my_module_cli.cpp     thin demo app using library
  scripts/my_module.sh     host helper
```

### Images and modules

An image composes modules into an application, and target-specific wrappers
instantiate the target-agnostic PL top level of the same name:

```text
mpsoc/pl/modules/mpsoc_0_top/
  README.md
  rtl/mpsoc_0_top.vhd        target-agnostic PL top level

mpsoc/pl/images/mpsoc_0_top/kr260/
  README.md
  scripts/syn_par.tcl        target Vivado build script
  scripts/build_targets.tcl
  scripts/build.sh
  ip/block_diagram.tcl       block diagram definition (instantiates mpsoc_0_top)
  src/mpsoc_0_top_kr260.vhd  target VHDL top instantiating the block diagram
  src/mpsoc_0_top_kr260.xdc  target constraints

mpsoc/ps/images/mpsoc_0_top/
  README.md
  image.conf                 explicit module/overlay/package composition
  sw/app/mpsoc-hello.cpp     integration self-test app
  kr260/                     target-specific PS wrapper
    profile.sh
    conf/mpsoc-target.conf.in
    boot/cmd.scr
    boot/cmd-nfs.scr
    README.md
  zcu102/ genesyszuev5/      planned target placeholders
```

Targets select an image via `MPSOC_IMAGE` in their target wrapper profile
(KR260 selects `mpsoc_0_top`). `image.conf` sets module composition
(`MPSOC_IMAGE_MODULES`, `MPSOC_IMAGE_MODULE_REQUIREMENTS`), DT overlays
(`MPSOC_IMAGE_DT_OVERLAYS`), Yocto packages (`MPSOC_IMAGE_PACKAGES`, rendered
into `IMAGE_INSTALL`), and on-board test commands
(`MPSOC_IMAGE_TEST_COMMANDS`). It also carries `MPSOC_IMAGE_OWNER` and
`MPSOC_IMAGE_TOP`. `MPSOC_IMAGE_MODULES` defaults `MPSOC_MODULES`; modules can
still be explicitly overridden with `MPSOC_MODULES`.

### Enabling a module

Modules are enabled by the selected image's `image.conf`, or explicitly via
`MPSOC_MODULES`:

```bash
MPSOC_IMAGE_MODULES="${MPSOC_IMAGE_MODULES:-my_module}"
```

`mpsoc/ps/common/scripts/modules.sh` provides path helpers
(`mpsoc_pl_modules_dir`, `mpsoc_ps_modules_dir`, `mpsoc_pl_module_dir`,
`mpsoc_ps_module_dir`, `mpsoc_module_dir`, `mpsoc_list_modules`,
`mpsoc_module_enabled`) and loads `scripts/*.sh` from each enabled module's PS
directory. `mpsoc/ps/common/scripts/images.sh` resolves/loads/validates
`ps/images/<image>/image.conf` and target wrapper profiles.
`build_pl` exports `MPSOC_MODULES`/`MPSOC_PL_MODULES_DIR` so target Vivado
scripts can resolve enabled module `rtl/` sources. Yocto recipes stay in
`meta-mpsoc` as thin packaging wrappers referencing
`${MPSOC_PL_MODULES_DIR}/<name>/...`, `${MPSOC_PS_MODULES_DIR}/<name>/...`,
and `${MPSOC_IMAGES_DIR}/<image>/...`.

### Metadata and contracts

* `module.json` (on the PS side) is the single source of truth for the module
  register map, compatible string, UIO name, register count, ID/reset value,
  and owner. PL-only top-level modules (such as `mpsoc_0_top`) do not carry a
  register contract.
* `module_meta.py validate` cross-checks `module.json` against PL VHDL constants
  (`NUM_REGS`, counter index, magic, `FREQ_HZ` vs board clock), Python helper
  consumption, C++ constants, and the generated PL DT overlay.
* `module_meta.py render-dt <module> --base <base> --size <size> --output ...`
  regenerates the overlay (under `mpsoc/pl/modules/<module>/`). Physical
  addresses live in the board profile
  (`MPSOC_AXI_LITE_BASE`/`MPSOC_AXI_LITE_SIZE`); the board clock lives in
  `MPSOC_PL_CLOCK_HZ`; the module descriptor stays address/board-agnostic.
* The shared webserver discovers module descriptors (`module_registry.py`) and
  loads the matching module adapter instead of hardcoding module metadata.
* Modules export reusable C++/Python libraries under `sw/cpp/` and `sw/python/`;
  image apps link/compile against those libraries (for example `mpsoc-hello`
  includes `my_module.hpp`) instead of duplicating discovery/register logic.

### Test layers and commands

* Unit: `module_test <module>` — metadata validation, GHDL simulation,
  module Python tests, and C++ compile checks.
* Image: `validate <target>` (contracts + image composition + board-leakage
  checks), `image_build <image> <target>`, and
  `image_test <image> <target>` (runs `MPSOC_IMAGE_TEST_COMMANDS`).
* Board: existing `hello`, `my_module`, `webserver*`, and boot
  checks.
* Local CI: `ci <target>` is a local host-side check; there is no hosted CI
  workflow configured in this repo. It requires an implemented target
  (currently `kr260`; `zcu102` and `genesyszuev5` are placeholders and fail
  target selection). It runs shell syntax checks, Python host tests, all module
  tests, image app compiles, and `validate <target>`. It does **not** run
  Vivado, Yocto, or hardware tests; use `build_all <target>`,
  `image_test <image> <target>`, and the hardware helpers for those.

### Adding a module

1. Copy the split module tree to new names:
   `mpsoc/pl/modules/my_module/` -> `mpsoc/pl/modules/<new_name>/` and
   `mpsoc/ps/modules/my_module/` -> `mpsoc/ps/modules/<new_name>/`, then rename
   identifiers/files (`module.json`, `rtl/<new_name>.vhd`, `<new_name>.dtso`,
   `sw/cpp/include/<new_name>.hpp`, `sw/cpp/<new_name>.cpp`,
   `sw/python/<new_name>.py`, `sw/apps/<new_name>_cli.cpp`,
   `sw/tests/test_<new_name>.py`, `scripts/<new_name>.sh`).
   Regenerate the overlay with `module_meta.py render-dt`.
2. Add the module name to `MPSOC_IMAGE_MODULES` (and any version requirement
   to `MPSOC_IMAGE_MODULE_REQUIREMENTS`) in the selected
   `mpsoc/ps/images/<image>/image.conf`, plus its package in
   `MPSOC_IMAGE_PACKAGES` and overlay in `MPSOC_IMAGE_DT_OVERLAYS`.
3. Wire the new RTL/overlay in the target PL script and `device-tree.bbappend`
   (overlay at `${MPSOC_PL_MODULES_DIR}/<new_name>/<new_name>.dtso`), and add
   thin Yocto recipe(s) for module SW under `meta-mpsoc` referencing
   `${MPSOC_PS_MODULES_DIR}/<new_name>/...`.
4. Add module package names to `IMAGE_INSTALL` (or a target fragment) and a
   `main.sh` wrapper for the module host command.
5. Verify in order: `module_test <new_name>`, `validate <target>`,
   `ci <target>`, PL build, Yocto build, boot, then `image_test`.

### Adding an image or target wrapper

1. Create `mpsoc/ps/images/<image>/image.conf` and `README.md`; add
   `sw/app/` integration sources and list modules/packages/tests.
2. Add a target-agnostic PL top module at
   `mpsoc/pl/modules/<image>/rtl/<image>.vhd` (or reuse an existing top).
3. Add target-specific wrapper directories on both sides:
   - PL: `mpsoc/pl/images/<image>/<target>/` with `scripts/syn_par.tcl` and
     `src/<image>_<target>.vhd` instantiating `<image>`.
   - PS: `mpsoc/ps/images/<image>/<target>/` with `profile.sh`, `conf/`, and
     `boot/` templates.
4. The target profile sets `MPSOC_IMAGE`, `MPSOC_PL_SCRIPT_DIR`,
   `MPSOC_XSA_FILE`, and the board settings; `validate <target>` checks the
   image composition and module contracts.

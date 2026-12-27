# Modules and images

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

## Images and modules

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

## Enabling a module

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

## Metadata and contracts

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

## Test layers and commands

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

## Adding a module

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

## Adding an image or target wrapper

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

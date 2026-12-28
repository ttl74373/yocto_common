# Commands
* All user-facing commands come from sourcing `setupProj.sh` once in bash
* Commands are hierarchically related as follows
```text
setupProj.sh
├ Build
│ ├ build_all <target> -> ps/common/scripts/main.sh:mpsoc_build_all_run — build PL then PS end-to-end
│ │ ├ build_pl <target> -> pl/common/scripts/pl.sh:mpsoc_pl_build — build PL, emit XSA and SDT artifacts
│ │ │ ├ mpsoc_select_target <target> -> ps/common/scripts/common.sh:mpsoc_select_target — load profile, image.conf, module scripts
│ │ │ ├ exports MPSOC_PL_MODULES_DIR, MPSOC_IMAGE*, MPSOC_MODULES, etc. — pass build env to Vivado/Tcl
│ │ │ ├ cd "$MPSOC_PL_SCRIPT_DIR" — enter target wrapper scripts directory
│ │ │ │ └ tclsh build_targets.tcl — invoke target PL wrapper
│ │ │ │   └ vivado -mode batch -source syn_par.tcl — build Vivado project and XSA
│ │ │ │     ├ adds module RTL from mpsoc/pl/modules/<module>/rtl/ — include enabled module RTL
│ │ │ │     ├ adds target VHDL top from src/<image>_<target>.vhd — instantiate target wrapper chain
│ │ │ │     ├ adds target XDC from src/<image>_<target>.xdc — apply board constraints
│ │ │ │     ├ sources target ip/block_diagram.tcl — create design_1 block diagram
│ │ │ │     ├ generates wrapper for design_1.bd — create block diagram HDL wrapper
│ │ │ │     └ writes <image>_<target>.xsa to MPSOC_XSA_FILE — export hardware platform XSA
│ │ │ └ mpsoc_sdt_generate 1 -> pl/common/scripts/pl.sh:mpsoc_sdt_generate — convert XSA to SDT artifacts
│ │ │   └ xsct sdtgen — generate system-top.dts, pl.dtsi, psu_init.c/h
│ │ └ build_ps <target> -> ps/common/scripts/main.sh:mpsoc_build_ps_run — build Yocto image/firmware and publish artifacts
│ │   ├ install_yocto -> ps/common/scripts/yocto.sh:mpsoc_install_dependencies — install host deps and repo tool
│ │   │ ├ dpkg-query -W -f='${Status}' <pkg> — check required Ubuntu packages
│ │   │ ├ sudo apt-get update && sudo apt-get install -y <missing> — install missing packages (conditional)
│ │   │ └ curl .../repo > ~/.bin/repo && chmod a+rx — fetch Google repo tool (if missing)
│ │   ├ build_yocto_repo -> ps/common/scripts/yocto.sh:mpsoc_repo_init_sync — init/sync Xilinx Yocto manifest
│ │   │ ├ repo init -u <MPSOC_YOCTO_MANIFEST_URL> -b <MPSOC_YOCTO_MANIFEST_BRANCH> — init manifest (if .repo absent)
│ │   │ └ repo sync — fetch/update Yocto layers
│ │   ├ config_yocto_project -> ps/common/scripts/yocto.sh:mpsoc_configure_yocto — generate SDT config and configure Yocto build/layer
│ │   │ ├ mpsoc_sdt_generate 0 -> pl/common/scripts/pl.sh:mpsoc_sdt_generate — regenerate SDT artifacts if XSA changed
│ │   │ │ └ xsct sdtgen — convert XSA to System Device Tree artifacts
│ │   │ ├ source ./setupsdk — initialize Xilinx Yocto SDK environment
│ │   │ ├ mpsoc_machineconf_generate 1 -> ps/common/scripts/yocto.sh:mpsoc_machineconf_generate — run gen-machineconf parse-sdt
│ │   │ │ └ gen-machineconf parse-sdt — generate machine conf, Linux/FSBL/PMU DTS and multiconfigs
│ │   │ ├ mpsoc_render_template + cat > conf/mpsoc-local.conf — render common+target config
│ │   │ ├ append 'include conf/mpsoc-local.conf' to conf/local.conf — add managed include (if absent)
│ │   │ └ bitbake-layers show-layers / add-layer <meta-mpsoc> — add meta-mpsoc layer (if absent)
│ │   ├ build_yocto_project -> ps/common/scripts/yocto.sh:mpsoc_build_image — bitbake image/kernel/DTB + publish artifacts
│ │   │ ├ mpsoc_sdt_generate 0 -> pl/common/scripts/pl.sh:mpsoc_sdt_generate — regenerate SDT artifacts if XSA changed
│ │   │ │ └ xsct sdtgen — convert XSA to System Device Tree artifacts
│ │   │ ├ source ./setupsdk — initialize Xilinx Yocto SDK environment
│ │   │ ├ mpsoc_machineconf_generate 0 -> ps/common/scripts/yocto.sh:mpsoc_machineconf_generate — refresh generated machine DTS if needed
│ │   │ │ └ gen-machineconf parse-sdt — regenerate machine conf, domain DTS and multiconfigs
│ │   │ ├ bitbake -c cleanall linux-libc-headers — clean libc headers (if MPSOC_CLEAN_HEADERS=1)
│ │   │ ├ mpsoc_prepare_host_tar — use legacy host tar when needed for pseudo 1.9.0
│ │   │ ├ bitbake <MPSOC_YOCTO_IMAGE_NAME> — build image, kernel, DTB, apps
│ │   │ └ mpsoc_netboot_publish — publish Image/DTB/bitstream/boot scripts/rootfs automatically
│ │   ├ create_bootbin -> ps/common/scripts/yocto.sh:mpsoc_build_bootbin — build QSPI boot firmware
│ │   │ ├ mpsoc_sdt_generate 0 -> pl/common/scripts/pl.sh:mpsoc_sdt_generate — regenerate SDT artifacts if XSA changed
│ │   │ │ └ xsct sdtgen — convert XSA to System Device Tree artifacts
│ │   │ ├ source ./setupsdk — initialize Xilinx Yocto SDK environment
│ │   │ ├ mpsoc_machineconf_generate 0 -> ps/common/scripts/yocto.sh:mpsoc_machineconf_generate — refresh generated machine DTS if needed
│ │   │ │ └ gen-machineconf parse-sdt — regenerate machine conf, domain DTS and multiconfigs
│ │   │ ├ bitbake xilinx-bootbin — build FSBL/PMUFW/bitstream/ATF/U-Boot bundle
│ │   │ └ verify boot.bin in deploy dir — confirm BOOT.bin output
│ │   └ deploy_buildartifacts -> ps/common/scripts/deploy.sh:mpsoc_deploy_tftp — publish TFTP/boot artifacts and NFS refresh
│ │     ├ find deploy files — locate Image, system.dtb, system.bit, rootfs, boot.bin
│ │     ├ unzip -p <XSA> '*.bit' — extract bitstream fallback if deploy copy missing
│ │     ├ render boot templates + mkimage -A arm64 -T script -C none — build boot.scr/boot-sd.scr/boot-local.scr
│ │     ├ cp/mv -> $MPSOC_NETBOOT_DIR — publish artifacts (sudo if dir not writable)
│ │     └ sudo tar -xzf rootfs.tar.gz -C $MPSOC_NFS_EXPORT_DIR + sudo exportfs -ra — refresh NFS root (if enabled)
│ └ image_build <image> <target> -> ps/common/scripts/quality.sh:mpsoc_image_build_run — validate image then run build_all
├ Deploy / boot
│ ├ netboot <target> -> ps/common/scripts/deploy.sh:netboot — publish netboot artifacts and print boot steps
│ ├ pxe_server <target> -> ps/common/scripts/deploy.sh:pxe_server — configure TFTP/NFS and publish
│ ├ boot_scr <target> -> ps/common/scripts/deploy.sh:boot_scr — render/mkimage boot.scr from template
│ ├ boot <target> <mode> -> ps/common/scripts/boot.sh:boot — switch SD/TFTP boot mode
│ ├ boot_status <target> -> ps/common/scripts/boot.sh:boot_status — report which boot artifacts are ready
│ ├ sd <target> ... -> ps/common/scripts/sdcard.sh:sd — flash .wic and/or update boot script on SD
│ ├ qspi <target> ... -> ps/common/scripts/qspi.sh:qspi — stage boot.bin as QSPI update marker
│ ├ kr260_provision / qspi_recover -> ps/common/scripts/qspi.sh:mpsoc_stage_qspi_recovery — stage/run serial QSPI rescue flow
│ └ nfs <target> -> ps/common/scripts/deploy.sh:nfs — configure NFS root export
└ Tests / CI
│ ├ module_test <module> -> ps/common/scripts/quality.sh:mpsoc_module_test_run — metadata, GHDL sim, SW tests, C++ compile
│ ├ validate <target> -> ps/common/scripts/quality.sh:mpsoc_validate_run — validate modules/image composition/board leakage
│ ├ ci <target> -> ps/common/scripts/quality.sh:ci — local host-side checks (no Vivado/Yocto/hw)
│ └ image_test <image> <target> -> ps/common/scripts/quality.sh:image_test — run image's on-board test commands
```


## Command descriptions

### Build commands

- `build_all <target>`
  - Runs `build_pl <target>` then `build_ps <target>` for the selected target.
  - Publishes the final netboot/TFTP artifacts.
- `build_pl <target>`
  - Sources Xilinx/Vivado settings (`MPSOC_XILINX_TOOLS_PATH`).
  - Runs `tclsh build_targets.tcl` in `mpsoc/pl/images/<image>/<target>/scripts/`.
  - Runs Vivado synthesis + implementation and exports the XSA to `MPSOC_XSA_FILE`.
  - Runs `sdtgen` to generate System Device Tree artifacts in `MPSOC_SDT_DIR`.
- `build_ps <target>`
  - Selects the target, then runs `install_yocto`, `build_yocto_repo`,
    `config_yocto_project`, `build_yocto_project`, `create_bootbin`, and
    `deploy_buildartifacts` in order.
  - Publishes the final TFTP/netboot artifacts; used standalone or by `build_all`.
- `image_build <image> <target>`
  - Loads and validates the image composition, then runs `build_all <target>`.
- `install_yocto`
  - Checks Ubuntu host packages needed by Vivado/Yocto.
  - Installs any missing packages with `apt-get`.
  - Downloads/ensures the Google `repo` tool in `~/.bin/repo`.
- `build_yocto_repo <target>`
  - Selects the target and ensures `MPSOC_YOCTO_DIR` exists.
  - Runs `repo init -u <manifest> -b <branch>` if `.repo` is missing.
  - Runs `repo sync` in `MPSOC_YOCTO_DIR` (for example `~/yocto-work`).
- `config_yocto_project <target>`
  - Generates/refreshes System Device Tree artifacts from the target XSA.
  - Sources `${MPSOC_YOCTO_DIR}/setupsdk` and runs `gen-machineconf parse-sdt`
    to generate the machine conf, Linux/FSBL/PMU DTS, and FSBL/PMU multiconfigs.
  - Renders `mpsoc-common.conf.in` and the target
    `conf/mpsoc-target.conf.in` into `conf/mpsoc-local.conf`.
  - Adds the managed `include conf/mpsoc-local.conf` to `conf/local.conf`.
  - Adds `mpsoc/ps/common/meta-mpsoc` via `bitbake-layers add-layer` when missing.
- `build_yocto_project <target>`
  - Verifies the Yocto tree is configured and `setupsdk` exists.
  - Refreshes SDT artifacts/machine DTS when the XSA or SDT artifacts changed.
  - Sources `setupsdk` and runs `bitbake ${MPSOC_YOCTO_IMAGE_NAME}` to build the
    image, kernel, U-Boot, device tree, bitstream, and apps.
  - Publishes TFTP artifacts (`Image`, `system.dtb`, `system.bit`, boot scripts,
    rootfs, boot firmware) and refreshes the NFS export when present.
  - Optional `MPSOC_CLEAN_HEADERS=1` runs
    `bitbake -c cleanall linux-libc-headers` first.
- `create_bootbin <target>`
  - Refreshes SDT artifacts/machine DTS when the XSA or SDT artifacts changed.
  - Sources `setupsdk`.
  - Runs `bitbake xilinx-bootbin`.
  - Assembles FSBL + PMUFW + bitstream + ATF + U-Boot into `boot.bin` and
    verifies the deploy output.
- `deploy_buildartifacts <target>`
  - Finds deploy artifacts (`Image`, `system.dtb`, `system.bit`, rootfs,
    `boot.bin`), extracting the bitstream from the XSA if needed.
  - Renders `boot.scr`/`boot-sd.scr`/`boot-local.scr` with `mkimage`.
  - Copies artifacts to the TFTP/netboot directory (using `sudo` if the
    directory is not writable).
  - Refreshes the NFS export unless `MPSOC_NFS_AUTO_REFRESH=0`.

### Deploy / boot commands

- `netboot <target>`
  - Publishes netboot artifacts and prints manual U-Boot network boot steps.
- `pxe_server <target>`
  - Publishes artifacts, configures the host TFTP and NFS server (prompted/sudo),
    republishes artifacts, and prints boot instructions.
- `boot_scr <target> [output]`
  - Renders the target boot script template (`MPSOC_BOOT_SCRIPT`) with current
    profile values and converts it with `mkimage`; default output is
    `${MPSOC_YOCTO_DIR:-/tmp}/boot.scr`.
- `boot <target> <mode> [device|boot_dir]`
  - Switches boot mode: `local`, `netboot`, `netboot-sd`, `qspi`, or `status`.
  - Delegates card boot-script updates to `sd`, QSPI staging to `qspi`, and
    status reporting to `boot_status`.
- `boot_status <target>`
  - Reports which deploy-dir and published netboot artifacts are present
    (`Image`, DTB, bitstream, `.wic`, `boot.bin`, rootfs, and boot scripts) and
    prints mode-switching commands.
- `sd <target> [device] [--local|--netboot|--netboot-sd|--wic] [--update-boot]`
  - Flashes the target `.wic` to an SD/USB device, or with `--update-boot`
    mounts the existing boot partition and updates only its boot script.
  - Accepts the device via argument, `MPSOC_SD_DEV`, or an interactive prompt.
- `qspi <target> [boot_dir]`
  - Stages `boot.bin` as `qspi_update.bin` (building `boot.bin` if needed) plus
    the kernel/DTB/bitstream/boot files on a mounted FAT boot partition for the
    QSPI auto-update flow.
- `kr260_provision <target> [boot_dir]` / `qspi_recover <target> [boot_dir]`
  - Stages a PL-disabled rescue DTB, `boot.bin`, and `flash_unlock`/`flashcp`
    tools, then runs the prompted serial QSPI recovery flow.
- `nfs <target>`
  - Installs/configures the NFS server if needed and populates
    `MPSOC_NFS_EXPORT_DIR` from the target rootfs tarball (prompted/sudo).

### Test / CI commands

- `module_test <module>`
  - Validates module metadata/contracts when `module.json` exists.
  - Runs the module GHDL simulation if `sim/run_ghdl.sh` is executable, module
    Python SW tests with `--simulate`, and compiles module C++ libraries/apps.
  - Produces a `PASS` line on success.
- `validate <target>`
  - Selects the target and validates module metadata/contracts and image
    composition (`image.conf`, module requirements, overlays).
  - Checks PL/PS module and image SW sources for board-specific names.
- `ci <target>`
  - Runs local host-side checks only (no hosted workflow, no Vivado/Yocto/hw).
  - Checks documented build functions exist, shell syntax, host Python tests,
    all module tests, image app compilation, and calls `validate <target>`.
  - Requires an implemented target (currently `kr260`).
- `image_test <image> <target>`
  - Loads the image, selects/validates the target, and runs each semicolon-separated
    command in `MPSOC_IMAGE_TEST_COMMANDS` on the board over SSH.
  - Reports a `PASS` line when every remote command succeeds.

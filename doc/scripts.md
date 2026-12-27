# Script hierarchy

All user-facing commands come from sourcing `setupProj.sh` once in bash. The
public command names in `main.sh` are thin dispatchers over the internal
`mpsoc_*` functions in the feature scripts.

## Entry point and loading

```text
setupProj.sh
├ sets DIR_YOCTO_COMMON, DIR_MPSOC, PATH
├ sources Vivado settings (MPSOC_XILINX_TOOLS_PATH or /opt/Xilinx/Vivado/2024.2)
└ sources mpsoc/ps/common/scripts/*.sh in this order:
  ├ common.sh      logging, target loading, templates, common helpers
  ├ modules.sh     PL/PS module discovery and module script loading
  ├ images.sh      image discovery/loading/validation and target wrappers
  ├ quality.sh     module_test, validate, ci, image_build, image_test
  ├ pl.sh          PL build launcher (Vivado Tcl)
  ├ yocto.sh       host deps, repo sync, Yocto config, bitbake, boot.bin
  ├ deploy.sh      TFTP/NFS publish, boot scripts, netboot/PXE setup
  ├ sdcard.sh      SD card flash/update
  ├ qspi.sh        QSPI update/recovery staging
  ├ boot.sh        boot mode status/switching
  ├ hello.sh       serial console, board help, on-target hello test
  ├ webserver.sh   webserver URL/restart/register test helpers
  └ main.sh        public commands, help, status, shell completion
```

When a target is selected, common code additionally loads:

```text
mpsoc/ps/images/<image>/<target>/profile.sh     target wrapper settings
mpsoc/ps/images/<image>/image.conf              image composition manifest
mpsoc/ps/modules/<module>/scripts/*.sh          host helpers for enabled modules
```

## Command hierarchy

```text
setupProj.sh
├ Targets and images
│ ├ list_targets -> common.sh:mpsoc_list_targets — list available targets
│ ├ list_images -> images.sh:mpsoc_list_images — list available images
│ ├ select_target -> common.sh:mpsoc_select_target — load target profile and image config
│ └ status -> main.sh:status — select target and print resolved settings
├ Build
│ ├ build_all <target> -> main.sh:mpsoc_build_all_run — build PL then PS end-to-end
│ │ ├ build_pl <target> -> main.sh:mpsoc_build_pl_run -> pl.sh:mpsoc_pl_build — build PL and emit XSA
│ │ │ ├ mpsoc_select_target <target> -> common.sh:mpsoc_select_target — load profile, image.conf, module scripts
│ │ │ ├ exports MPSOC_PL_MODULES_DIR, MPSOC_IMAGE*, MPSOC_MODULES, etc. — pass build env to Vivado/Tcl
│ │ │ └ cd "$MPSOC_PL_SCRIPT_DIR" — enter target wrapper scripts directory
│ │ │   └ tclsh build_targets.tcl — invoke target PL wrapper
│ │ │     └ vivado -mode batch -source syn_par.tcl — build Vivado project and XSA
│ │ │       ├ adds module RTL from mpsoc/pl/modules/<module>/rtl/ — include enabled module RTL
│ │ │       ├ adds target VHDL top from src/<image>_<target>.vhd — instantiate target wrapper chain
│ │ │       ├ adds target XDC from src/<image>_<target>.xdc — apply board constraints
│ │ │       ├ sources target ip/block_diagram.tcl — create design_1 block diagram
│ │ │       ├ generates wrapper for design_1.bd — create block diagram HDL wrapper
│ │ │       └ writes <image>_<target>.xsa to MPSOC_XSA_FILE — export hardware platform XSA
│ │ └ build_ps <target> -> main.sh:mpsoc_build_ps_run — build Yocto image/firmware and publish artifacts
│ │   ├ install_yocto -> yocto.sh:mpsoc_install_dependencies — install host deps and repo tool
│ │   │ ├ dpkg-query -W -f='${Status}' <pkg> — check required Ubuntu packages
│ │   │ ├ sudo apt-get update && sudo apt-get install -y <missing> — install missing packages (conditional)
│ │   │ └ curl .../repo > ~/.bin/repo && chmod a+rx — fetch Google repo tool (if missing)
│ │   ├ build_yocto_repo -> yocto.sh:mpsoc_repo_init_sync — init/sync Xilinx Yocto manifest
│ │   │ ├ repo init -u <MPSOC_YOCTO_MANIFEST_URL> -b <MPSOC_YOCTO_MANIFEST_BRANCH> — init manifest (if .repo absent)
│ │   │ └ repo sync — fetch/update Yocto layers
│ │   ├ config_yocto_project -> yocto.sh:mpsoc_configure_yocto — configure Yocto build and layer
│ │   │ ├ source ./setupsdk — initialize Xilinx Yocto SDK environment
│ │   │ ├ mpsoc_render_template + cat > conf/mpsoc-local.conf — render common+target config
│ │   │ ├ append 'include conf/mpsoc-local.conf' to conf/local.conf — add managed include (if absent)
│ │   │ └ bitbake-layers show-layers / add-layer <meta-mpsoc> — add meta-mpsoc layer (if absent)
│ │   ├ build_yocto_project -> yocto.sh:mpsoc_build_image — bitbake image/kernel/DTB + publish artifacts
│ │   │ ├ source ./setupsdk — initialize Xilinx Yocto SDK environment
│ │   │ ├ bitbake -c cleanall linux-libc-headers — clean libc headers (if MPSOC_CLEAN_HEADERS=1)
│ │   │ ├ mpsoc_prepare_host_tar — use legacy host tar when needed for pseudo 1.9.0
│ │   │ ├ bitbake <MPSOC_YOCTO_IMAGE_NAME> — build image, kernel, DTB, apps
│ │   │ └ mpsoc_netboot_publish — publish Image/DTB/bitstream/boot scripts/rootfs automatically
│ │   ├ create_bootbin -> yocto.sh:mpsoc_build_bootbin — build QSPI boot firmware
│ │   │ ├ source ./setupsdk — initialize Xilinx Yocto SDK environment
│ │   │ ├ bitbake xilinx-bootbin — build FSBL/PMUFW/bitstream/ATF/U-Boot bundle
│ │   │ └ verify boot.bin in deploy dir — confirm BOOT.bin output
│ │   └ deploy_buildartifacts -> deploy.sh:mpsoc_deploy_tftp — publish TFTP/boot artifacts and NFS refresh
│ │     ├ find deploy files — locate Image, system.dtb, system.bit, rootfs, boot.bin
│ │     ├ unzip -p <XSA> '*.bit' — extract bitstream fallback if deploy copy missing
│ │     ├ render boot templates + mkimage -A arm64 -T script -C none — build boot.scr/boot-sd.scr/boot-local.scr
│ │     ├ cp/mv -> $MPSOC_NETBOOT_DIR — publish artifacts (sudo if dir not writable)
│ │     └ sudo tar -xzf rootfs.tar.gz -C $MPSOC_NFS_EXPORT_DIR + sudo exportfs -ra — refresh NFS root (if enabled)
│ └ image_build <image> <target> -> quality.sh:mpsoc_image_build_run — validate image then run build_all
├ Deploy / boot
│ ├ netboot <target> -> deploy.sh:mpsoc_netboot_run — publish netboot artifacts and print boot steps
│ ├ pxe_server <target> -> deploy.sh:mpsoc_pxe_server_setup — configure TFTP/NFS and publish
│ ├ boot_scr <target> -> main.sh:mpsoc_build_boot_scr — render/mkimage boot.scr from template
│ ├ boot <target> <mode> -> boot.sh:mpsoc_boot_run — switch SD/TFTP boot mode
│ ├ boot_status <target> -> boot.sh:mpsoc_boot_status_run — report which boot artifacts are ready
│ ├ sd <target> ... -> sdcard.sh:mpsoc_sd_flash — flash .wic and/or update boot script on SD
│ ├ qspi <target> ... -> qspi.sh:mpsoc_stage_qspi_update — stage boot.bin as QSPI update marker
│ ├ kr260_provision / qspi_recover -> qspi.sh:mpsoc_stage_qspi_recovery — stage/run serial QSPI rescue flow
│ └ nfs <target> -> deploy.sh:mpsoc_nfs_setup — configure NFS root export
├ Tests / CI
│ ├ module_test <module> -> quality.sh:mpsoc_module_test_run — metadata, GHDL sim, SW tests, C++ compile
│ ├ validate <target> -> quality.sh:mpsoc_validate_run — validate modules/image composition/board leakage
│ ├ ci <target> -> quality.sh:mpsoc_ci_run — local host-side checks (no Vivado/Yocto/hw)
│ └ image_test <image> <target> -> quality.sh:mpsoc_image_test_run — run image's on-board test commands
└ Hardware / board helpers
  ├ serial <target> -> hello.sh:mpsoc_serial_console — open serial console via minicom
  ├ board <target> -> hello.sh:mpsoc_board_prompts — print board setup/programming steps
  ├ hello <target> -> hello.sh:mpsoc_hello_run — run mpsoc-hello selftest over SSH
  ├ my_module <target> [opts] -> ps/modules/my_module/scripts/my_module.sh:mpsoc_my_module_run — run my_module counter app over SSH
  ├ webserver <target> -> webserver.sh:mpsoc_webserver_run — print/open webserver URL (optional restart)
  ├ webserver_restart <target> -> webserver.sh:mpsoc_webserver_restart_run — restart webserver service over SSH
  └ webserver_test <target> -> webserver.sh:mpsoc_webserver_test_run — run test-my-module over SSH
```

## Module and image hooks

- Module path helpers and script loading: `modules.sh` (`mpsoc_load_module_scripts`).
- Image/target discovery and validation: `images.sh` (`mpsoc_target_profile_path`,
  `mpsoc_load_image`, `mpsoc_validate_image`).
- Metadata validation/rendering: `module_meta.py validate`, `render-dt`, and
  `describe`; called from `quality.sh` and available as a direct host tool.
- Module tests invoked by `module_test`/`ci`: GHDL `sim/run_ghdl.sh`, Python
  `sw/tests/test_*.py`, and C++ compile of `sw/cpp` + `sw/apps`.
- Image tests invoked by `image_test`: commands listed in
  `MPSOC_IMAGE_TEST_COMMANDS` from `image.conf` (for example `hello` and
  `my_module`).

mpsoc_help() {
  cat <<'EOF'
MPSOC single-command build helpers (source setupProj.sh first)

Targets:
  mpsoc_list_targets              List available target profiles
  mpsoc_select_target <target>    Load a target profile (kr260)
  mpsoc_status                    Show the currently loaded target settings

Build:
  mpsoc_pl [target]               Build the PL in Vivado and export the XSA
  mpsoc_deps                      Install Ubuntu host dependencies
  mpsoc_repo [target]             repo init/sync the Xilinx Yocto manifest
  mpsoc_configure [target]        Install local.conf config + meta-mpsoc layer
  mpsoc_yocto_build [target]      Build the Yocto image
  mpsoc_bootbin [target]          Build QSPI boot firmware (BOOT.bin) from the XSA
  mpsoc_yocto [target]            Configure + build Yocto
  mpsoc_build_all [target]        PL -> deps -> repo -> Yocto -> BOOT.bin -> TFTP deploy
  mpsoc_system_build <system> [target]
                                  Build a composed system end-to-end

Deploy / boot:
  mpsoc_deploy [target]           Publish all netboot artifacts to TFTP/netboot dir
  mpsoc_netboot [target]          Publish netboot artifacts and print U-Boot boot steps
  mpsoc_pxe_server [target]       Prompted TFTP+NFS host setup plus artifact publish
  mpsoc_boot_status [target]      Show which QSPI/SD/netboot artifacts are ready
  mpsoc_boot <target> <mode>      Switch boot mode: local|netboot|netboot-sd|qspi
  mpsoc_boot_scr [target]         Generate boot.scr from the target cmd.scr
  mpsoc_sd [target] [--local|--netboot|--netboot-sd] [--update-boot]
                                  Flash .wic and/or update boot.scr on the card
  mpsoc_qspi [target] [boot_dir]  Stage boot.bin marker + boot files for QSPI auto-update
  mpsoc_kr260_provision [target] [boot_dir]
                                  One-time prompted KR260 provisioning/recovery flow
  mpsoc_nfs [target]              Optional prompt-driven NFS root setup

Product tests / CI:
  mpsoc_module_test <module>      Validate metadata + GHDL + SW unit tests + C++ compile
  mpsoc_validate [target]         Validate module contracts, system composition, no board leakage
  mpsoc_ci [target]               Run all host-side CI checks
  mpsoc_system_test <system> [target]
                                  Run the system's configured on-board test commands

Hardware / test:
  mpsoc_serial [target]           Open minicom on the target serial port
  mpsoc_board [target]            Print ELI5 board setup steps
  mpsoc_hello [target]            Run mpsoc-hello selftest on the board over SSH
  mpsoc_my_module [target] [opts] Run my_module example on the board over SSH
  mpsoc_webserver [target]        Show/open the my_module register GUI URL
  mpsoc_webserver_restart [tgt]   Restart mpsoc-webserver.service on the board
  mpsoc_webserver_test [target]   Run the register write/read/verify test over SSH

Environment overrides:
  MPSOC_NONINTERACTIVE=1          Prefer defaults / avoid prompts
  MPSOC_ASSUME_YES=1              Auto-confirm prompts (use carefully)
  MPSOC_SD_DEV=/dev/sdX           SD device for non-interactive flashing
  MPSOC_YOCTO_DIR=...             Yocto build area (default ~/kr260_yocto)
  MPSOC_XSA_FILE=...              Reuse an existing XSA
  MPSOC_CLEAN_HEADERS=1           Clean linux-libc-headers before bitbake

Examples:
  source setupProj.sh
  mpsoc_build_all kr260
  mpsoc_hello kr260
  mpsoc_my_module kr260 --load 0x1000 --iterations 5
  mpsoc_webserver kr260 --open
EOF
}

mpsoc_status() {
  mpsoc_select_target "${1:-}" || return 1
  mpsoc_log "Target:        ${MPSOC_TARGET}"
  mpsoc_log "Description:   ${MPSOC_TARGET_DESCRIPTION:-}"
  mpsoc_log "Machine:       ${MPSOC_MACHINE}"
  mpsoc_log "Yocto dir:     ${MPSOC_YOCTO_DIR}"
  mpsoc_log "Yocto image:   ${MPSOC_IMAGE_NAME}"
  mpsoc_log "XSA file:      ${MPSOC_XSA_FILE}"
  mpsoc_log "PL scripts:    ${MPSOC_PL_SCRIPT_DIR}"
  mpsoc_log "System:        ${MPSOC_SYSTEM:-}"
  mpsoc_log "Modules:       ${MPSOC_MODULES:-}"
  mpsoc_log "Modules dir:   $(mpsoc_modules_dir)"
  mpsoc_log "Deploy dir:    $(mpsoc_deploy_dir)"
  mpsoc_log "Boot firmware: $(mpsoc_deploy_dir)/boot.bin"
  mpsoc_log "Bitstream:     ${MPSOC_BITSTREAM_NAME} @ ${MPSOC_BITSTREAM_ADDR}"
  mpsoc_log "TFTP dir:      ${MPSOC_TFTP_DIR}"
  mpsoc_log "Netboot dir:   $(mpsoc_netboot_dir)"
  mpsoc_log "Local SD scr:  $(mpsoc_netboot_dir)/${MPSOC_LOCAL_BOOT_SCR_NAME:-boot-local.scr}"
  mpsoc_log "Host TFTP IP:  ${MPSOC_HOST_TFTP_IP}"
  mpsoc_log "NFS export:    ${MPSOC_NFS_EXPORT_DIR} (auto refresh: ${MPSOC_NFS_AUTO_REFRESH:-1})"
  mpsoc_log "Board host:    ${MPSOC_BOARD_HOST}"
  mpsoc_log "Board IP:      ${MPSOC_BOARD_IP}"
  mpsoc_log "Serial device: ${MPSOC_SERIAL_DEV}"
  mpsoc_log "AXI-Lite base: ${MPSOC_AXI_LITE_BASE}"
  mpsoc_log "AXI-Lite regs: ${MPSOC_AXI_LITE_REG_COUNT:-9}"
  mpsoc_log "Webserver:     $(mpsoc_webserver_url)"
  mpsoc_log "DMA base:      ${MPSOC_DMA_BASE}"
  mpsoc_log "DMA device:    ${MPSOC_DMA_DEV}"
}

mpsoc_build_boot_scr() {
  mpsoc_select_target "${1:-}" || return 1
  local out="${2:-${MPSOC_YOCTO_DIR:-/tmp}/boot.scr}"
  mpsoc_make_boot_scr "${MPSOC_BOOT_SCRIPT}" "${out}" || return 1
  mpsoc_log "Wrote ${out}"
}

mpsoc_build_all() {
  mpsoc_select_target "${1:-}" || return 1
  mpsoc_pl_build "${MPSOC_TARGET}" || return 1
  mpsoc_install_dependencies || return 1
  mpsoc_repo_init_sync "${MPSOC_TARGET}" || return 1
  mpsoc_build_yocto "${MPSOC_TARGET}" || return 1
  mpsoc_build_bootbin "${MPSOC_TARGET}" || return 1
  mpsoc_log ">>> Publishing final artifacts to TFTP/netboot dir: $(mpsoc_netboot_dir)"
  MPSOC_NFS_AUTO_REFRESH=0 mpsoc_deploy_tftp "${MPSOC_TARGET}" || return 1
  mpsoc_log ">>> Build complete for ${MPSOC_TARGET}."
  mpsoc_log "    Images:    $(mpsoc_deploy_dir)"
  mpsoc_log "    TFTP dir:  $(mpsoc_netboot_dir)"
  mpsoc_log "    Next:      mpsoc_sd ${MPSOC_TARGET}"
}

# Top-level command aliases.
mpsoc_pl() { mpsoc_pl_build "$@"; }
mpsoc_deps() { mpsoc_install_dependencies "$@"; }
mpsoc_repo() { mpsoc_repo_init_sync "$@"; }
mpsoc_configure() { mpsoc_configure_yocto "$@"; }
mpsoc_yocto_build() { mpsoc_build_image "$@"; }
mpsoc_bootbin() { mpsoc_build_bootbin "$@"; }
mpsoc_yocto() { mpsoc_build_yocto "$@"; }
mpsoc_deploy() { mpsoc_deploy_tftp "$@"; }
mpsoc_netboot() { mpsoc_netboot_run "$@"; }
mpsoc_pxe_server() { mpsoc_pxe_server_setup "$@"; }
mpsoc_boot_scr() { mpsoc_build_boot_scr "$@"; }
mpsoc_boot() { mpsoc_boot_run "$@"; }
mpsoc_boot_status() { mpsoc_boot_status_run "$@"; }
mpsoc_sd() { mpsoc_sd_flash "$@"; }
mpsoc_qspi() { mpsoc_stage_qspi_update "$@"; }
mpsoc_kr260_provision() { mpsoc_stage_qspi_recovery "$@"; }
mpsoc_qspi_recover() { mpsoc_stage_qspi_recovery "$@"; }
mpsoc_nfs() { mpsoc_nfs_setup "$@"; }
mpsoc_serial() { mpsoc_serial_console "$@"; }
mpsoc_board() { mpsoc_board_prompts "$@"; }
mpsoc_hello() { mpsoc_hello_run "$@"; }
mpsoc_my_module() { mpsoc_my_module_run "$@"; }
mpsoc_webserver() { mpsoc_webserver_run "$@"; }
mpsoc_webserver_restart() { mpsoc_webserver_restart_run "$@"; }
mpsoc_webserver_test() { mpsoc_webserver_test_run "$@"; }
mpsoc_module_test() { mpsoc_module_test_run "$@"; }
mpsoc_validate() { mpsoc_validate_run "$@"; }
mpsoc_ci() { mpsoc_ci_run "$@"; }
mpsoc_system_build() { mpsoc_system_build_run "$@"; }
mpsoc_system_test() { mpsoc_system_test_run "$@"; }

# Backward-compatible command aliases from the earlier setupProj.sh flow.
build_kria_kr260_boardaware3() { mpsoc_pl_build "${1:-kr260}"; }
install_dependencies() { mpsoc_install_dependencies "$@"; }
init_and_sync_repo() { mpsoc_repo_init_sync "$@"; }
configure_build() { mpsoc_configure_yocto "$@"; }
build_image() { mpsoc_build_image "$@"; }
build_all() { mpsoc_build_all "$@"; }
deploy_to_tftp() { mpsoc_deploy_tftp "$@"; }
create_sdcard() { mpsoc_sd_flash "$@"; }
create_sd_card() { mpsoc_sd_flash "$@"; }

help() {
  cat <<'EOF'
MPSOC product helpers (source setupProj.sh first)

Targets:
  list_targets              List available target profiles
  select_target <target>    Load a target profile (kr260)
  status <target>            Show the target settings

Build hierarchy:
  build_all <target>              End to end: build_pl then build_ps
  build_pl <target>               Build PL only (Vivado -> XSA); standalone
  build_ps <target>               Build PS only: install_yocto -> build_yocto_repo
                                  -> config_yocto_project -> build_yocto_project
                                  -> create_bootbin -> deploy_buildartifacts; standalone
  system_build <system> <target>  Select system and run build_all

Build primitives:
  install_yocto                   Install Ubuntu host dependencies and repo tool
  build_yocto_repo <target>       repo init/sync the Xilinx Yocto manifest
  config_yocto_project <target>   Source setupsdk; render local.conf fragments; add meta-mpsoc layer
  build_yocto_project <target>    Bitbake the Yocto image; publish TFTP and refresh NFS root
  create_bootbin <target>         Bitbake xilinx-bootbin -> BOOT.bin
  deploy_buildartifacts <target>  Render boot scripts; publish TFTP/NFS artifacts

Deploy / boot:
  netboot <target>          Publish netboot artifacts and print U-Boot boot steps
  pxe_server <target>       Prompted TFTP+NFS host setup plus artifact publish
  boot_status <target>      Show which QSPI/SD/netboot artifacts are ready
  boot <target> <mode>      Switch boot mode: local|netboot|netboot-sd|qspi
  boot_scr <target>         Generate boot.scr from the target cmd.scr
  sd <target> [--local|--netboot|--netboot-sd] [--update-boot]
                                  Flash .wic and/or update boot.scr on the card
  qspi <target> [boot_dir]  Stage boot.bin marker + boot files for QSPI auto-update
  kr260_provision <target> [boot_dir]
                                  One-time prompted KR260 provisioning/recovery flow
  nfs <target>              Optional prompt-driven NFS root setup

Product tests / CI:
  module_test <module>      Validate metadata + GHDL + SW unit tests + C++ compile
  validate <target>         Validate module contracts, system composition, no board leakage
  ci <target>               Run all host-side CI checks
  system_test <system> <target>
                                  Run the system's configured on-board test commands

Hardware / test:
  serial <target>           Open minicom on the target serial port
  board <target>            Print ELI5 board setup steps
  hello <target>            Run mpsoc-hello selftest on the board over SSH
  module <module> <target> [opts] Run a module's host helper on the board
  my_module <target> [opts] Run my_module example on the board over SSH
  webserver <target>        Show/open the my_module register GUI URL
  webserver_restart <target>   Restart mpsoc-webserver.service on the board
  webserver_test <target>   Run the register write/read/verify test over SSH

Environment overrides:
  MPSOC_NONINTERACTIVE=1          Prefer defaults / avoid prompts
  MPSOC_ASSUME_YES=1              Auto-confirm prompts (use carefully)
  MPSOC_SD_DEV=/dev/sdX           SD device for non-interactive flashing
  MPSOC_YOCTO_DIR=...             Yocto build area (default ~/kr260_yocto)
  MPSOC_XSA_FILE=...              Reuse an existing XSA
  MPSOC_CLEAN_HEADERS=1           Clean linux-libc-headers before bitbake

Examples:
  source setupProj.sh
  build_all kr260
  hello kr260
  my_module kr260 --load 0x1000 --iterations 5
  webserver kr260 --open
EOF
}

status() {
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
  mpsoc_log "PL modules:    $(mpsoc_pl_modules_dir)"
  mpsoc_log "PS modules:    $(mpsoc_ps_modules_dir)"
  mpsoc_log "Contracts:     $(mpsoc_contracts_dir)"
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

mpsoc_build_pl_run() {
  mpsoc_select_target "${1:-}" || return 1
  mpsoc_pl_build "${MPSOC_TARGET}"
}

mpsoc_build_ps_run() {
  mpsoc_select_target "${1:-}" || return 1
  local target="${MPSOC_TARGET}"
  install_yocto || return 1
  build_yocto_repo "${target}" || return 1
  config_yocto_project "${target}" || return 1
  build_yocto_project "${target}" || return 1
  create_bootbin "${target}" || return 1
  mpsoc_log ">>> Publishing final artifacts to TFTP/netboot dir: $(mpsoc_netboot_dir)"
  MPSOC_NFS_AUTO_REFRESH=0 deploy_buildartifacts "${target}" || return 1
  mpsoc_log ">>> PS build complete for ${target}."
  mpsoc_log "    Images:    $(mpsoc_deploy_dir)"
  mpsoc_log "    TFTP dir:  $(mpsoc_netboot_dir)"
  mpsoc_log "    Next:      sd ${target}"
}

mpsoc_build_all_run() {
  if [ -z "${1:-}" ]; then
    mpsoc_err "Please specify one of the following supported targets:"
    local listed_target
    for listed_target in $(mpsoc_list_targets); do
      printf '  %s\n' "${listed_target}" >&2
    done
    return 2
  fi
  mpsoc_select_target "${1}" || return 1
  local target="${MPSOC_TARGET}"
  mpsoc_pl_build "${target}" || return 1
  mpsoc_build_ps_run "${target}" || return 1
  mpsoc_log ">>> Build complete for ${target}."
  mpsoc_log "    Images:    $(mpsoc_deploy_dir)"
  mpsoc_log "    TFTP dir:  $(mpsoc_netboot_dir)"
}

# Canonical top-level commands.
list_targets() { mpsoc_list_targets "$@"; }
select_target() { mpsoc_select_target "$@"; }
build_all() { mpsoc_build_all_run "$@"; }
build_pl() { mpsoc_build_pl_run "$@"; }
build_ps() { mpsoc_build_ps_run "$@"; }
system_build() { mpsoc_system_build_run "$@"; }
install_yocto() { mpsoc_install_dependencies "$@"; }
build_yocto_repo() { mpsoc_repo_init_sync "$@"; }
config_yocto_project() { mpsoc_configure_yocto "$@"; }
build_yocto_project() { mpsoc_build_image "$@"; }
create_bootbin() { mpsoc_build_bootbin "$@"; }
deploy_buildartifacts() { mpsoc_deploy_tftp "$@"; }

netboot() { mpsoc_netboot_run "$@"; }
pxe_server() { mpsoc_pxe_server_setup "$@"; }
boot_scr() { mpsoc_build_boot_scr "$@"; }
boot() { mpsoc_boot_run "$@"; }
boot_status() { mpsoc_boot_status_run "$@"; }
sd() { mpsoc_sd_flash "$@"; }
qspi() { mpsoc_stage_qspi_update "$@"; }
kr260_provision() { mpsoc_stage_qspi_recovery "$@"; }
qspi_recover() { mpsoc_stage_qspi_recovery "$@"; }
nfs() { mpsoc_nfs_setup "$@"; }
serial() { mpsoc_serial_console "$@"; }
board() { mpsoc_board_prompts "$@"; }
hello() { mpsoc_hello_run "$@"; }
module() {
  local module_name="${1:-}"
  local target="${2:-}"
  if [ -z "${module_name}" ] || [ -z "${target}" ]; then
    mpsoc_err "Usage: module <module> <target> [args]"
    return 2
  fi
  shift 2
  mpsoc_select_target "${target}" || return 1
  local module_fn="mpsoc_${module_name}_run"
  if ! declare -F "${module_fn}" >/dev/null 2>&1; then
    local script
    for script in "$(mpsoc_ps_module_dir "${module_name}")"/scripts/*.sh; do
      [ -f "${script}" ] || continue
      # shellcheck disable=SC1090
      source "${script}" || return 1
    done
  fi
  if ! declare -F "${module_fn}" >/dev/null 2>&1; then
    mpsoc_err "Module '${module_name}' helper (${module_fn}) is not available."
    return 1
  fi
  "${module_fn}" "${target}" "$@"
}
my_module() {
  mpsoc_select_target "${1:-}" || return 1
  if ! declare -F mpsoc_my_module_run >/dev/null 2>&1; then
    mpsoc_err "Module 'my_module' helper is not available for target ${MPSOC_TARGET}."
    return 1
  fi
  mpsoc_my_module_run "$@"
}
webserver() { mpsoc_webserver_run "$@"; }
webserver_restart() { mpsoc_webserver_restart_run "$@"; }
webserver_test() { mpsoc_webserver_test_run "$@"; }
module_test() { mpsoc_module_test_run "$@"; }
validate() { mpsoc_validate_run "$@"; }
ci() { mpsoc_ci_run "$@"; }
system_test() { mpsoc_system_test_run "$@"; }

_mpsoc_complete_targets() {
  local cur="${COMP_WORDS[COMP_CWORD]}"
  if [ "${COMP_CWORD}" -eq 1 ]; then
    local targets
    targets=$(mpsoc_list_targets 2>/dev/null || true)
    COMPREPLY=($(compgen -W "${targets}" -- "${cur}"))
  else
    COMPREPLY=()
  fi
}

_mpsoc_complete_system_targets() {
  local cur="${COMP_WORDS[COMP_CWORD]}"
  if [ "${COMP_CWORD}" -eq 1 ]; then
    local systems
    systems=$(mpsoc_list_systems 2>/dev/null || true)
    COMPREPLY=($(compgen -W "${systems}" -- "${cur}"))
  elif [ "${COMP_CWORD}" -eq 2 ]; then
    local targets
    targets=$(mpsoc_list_targets 2>/dev/null || true)
    COMPREPLY=($(compgen -W "${targets}" -- "${cur}"))
  else
    COMPREPLY=()
  fi
}

if command -v complete >/dev/null 2>&1; then
  for _mpsoc_cmd in build_all build_pl build_ps build_yocto_repo \
                   config_yocto_project build_yocto_project create_bootbin \
                   deploy_buildartifacts netboot pxe_server \
                   boot_status boot boot_scr sd qspi kr260_provision \
                   qspi_recover nfs serial board hello module my_module webserver \
                   webserver_restart webserver_test validate ci select_target \
                   status; do
    complete -F _mpsoc_complete_targets "${_mpsoc_cmd}" 2>/dev/null || true
  done
  for _mpsoc_cmd in system_build system_test; do
    complete -F _mpsoc_complete_system_targets "${_mpsoc_cmd}" 2>/dev/null || true
  done
  unset _mpsoc_cmd
fi

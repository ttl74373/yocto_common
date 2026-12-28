help() {
  cat <<'EOF'
MPSOC product helpers (source setupProj.sh first)

Build hierarchy:
  build_all <target>              End to end: build_pl then build_ps
  build_pl <target>               Build PL only (Vivado -> XSA); standalone
  build_ps <target>               Build PS only: install_host_deps -> sync_yocto_repo
                                  -> configure_yocto_build -> build_yocto_image
                                  -> build_bootbin -> publish_boot_artifacts; standalone
  image_build <image> <target>  Select image and run build_all

Build primitives:
  install_host_deps                   Install Ubuntu host dependencies and repo tool
  sync_yocto_repo <target>       repo init/sync the Xilinx Yocto manifest
  configure_yocto_build <target>   Source setupsdk; render local.conf fragments; add meta-mpsoc layer
  build_yocto_image <target>    Bitbake the Yocto image; publish TFTP and refresh NFS root
  build_bootbin <target>         Bitbake xilinx-bootbin -> BOOT.bin
  publish_boot_artifacts <target>  Render boot scripts; publish TFTP/NFS artifacts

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
  validate <target>         Validate module contracts, image composition, no board leakage
  ci <target>               Run local host-side CI checks (implemented targets; no Vivado/Yocto/hw)
  image_test <image> <target>
                                  Run the image's configured on-board test commands

Environment overrides:
  MPSOC_NONINTERACTIVE=1          Prefer defaults / avoid prompts
  MPSOC_ASSUME_YES=1              Auto-confirm prompts (use carefully)
  MPSOC_SD_DEV=/dev/sdX           SD device for non-interactive flashing
  MPSOC_YOCTO_DIR=...             Yocto build area (default ~/yocto-work)
  MPSOC_XSA_FILE=...              Reuse an existing XSA
  MPSOC_CLEAN_HEADERS=1           Clean linux-libc-headers before bitbake

Examples:
  source setupProj.sh
  build_all kr260
  validate kr260
  ci kr260
EOF
}

mpsoc_build_ps_run() {
  mpsoc_select_target "${1:-}" || return 1
  local target="${MPSOC_TARGET}"
  install_host_deps || return 1
  sync_yocto_repo "${target}" || return 1
  configure_yocto_build "${target}" || return 1
  build_yocto_image "${target}" || return 1
  build_bootbin "${target}" || return 1
  mpsoc_log ">>> Publishing final artifacts to TFTP/netboot dir: $(mpsoc_netboot_dir)"
  MPSOC_NFS_AUTO_REFRESH=0 publish_boot_artifacts "${target}" || return 1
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
build_all() { mpsoc_build_all_run "$@"; }
build_pl() { mpsoc_pl_build "$@"; }
build_ps() { mpsoc_build_ps_run "$@"; }
image_build() { mpsoc_image_build_run "$@"; }
install_host_deps() { mpsoc_install_dependencies "$@"; }
sync_yocto_repo() { mpsoc_repo_init_sync "$@"; }
configure_yocto_build() { mpsoc_configure_yocto "$@"; }
build_yocto_image() { mpsoc_build_image "$@"; }
build_bootbin() { mpsoc_build_bootbin "$@"; }
publish_boot_artifacts() { mpsoc_netboot_publish "$@"; }

kr260_provision() { mpsoc_stage_qspi_recovery "$@"; }
qspi_recover() { mpsoc_stage_qspi_recovery "$@"; }
module_test() { mpsoc_module_test_run "$@"; }
validate() { mpsoc_validate_run "$@"; }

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

_mpsoc_complete_image_targets() {
  local cur="${COMP_WORDS[COMP_CWORD]}"
  if [ "${COMP_CWORD}" -eq 1 ]; then
    local images
    images=$(mpsoc_list_images 2>/dev/null || true)
    COMPREPLY=($(compgen -W "${images}" -- "${cur}"))
  elif [ "${COMP_CWORD}" -eq 2 ]; then
    local targets
    targets=$(mpsoc_list_targets 2>/dev/null || true)
    COMPREPLY=($(compgen -W "${targets}" -- "${cur}"))
  else
    COMPREPLY=()
  fi
}

if command -v complete >/dev/null 2>&1; then
  for _mpsoc_cmd in build_all build_pl build_ps sync_yocto_repo \
                   configure_yocto_build build_yocto_image build_bootbin \
                   publish_boot_artifacts netboot pxe_server \
                   boot_status boot boot_scr sd qspi kr260_provision \
                   qspi_recover nfs validate ci; do
    complete -F _mpsoc_complete_targets "${_mpsoc_cmd}" 2>/dev/null || true
  done
  for _mpsoc_cmd in image_build image_test; do
    complete -F _mpsoc_complete_image_targets "${_mpsoc_cmd}" 2>/dev/null || true
  done
  unset _mpsoc_cmd
fi

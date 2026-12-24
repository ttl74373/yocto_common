mpsoc_boot_help() {
  cat <<'EOF'
Boot method helper (QSPI, SD card, and network boot)

Usage:
  mpsoc_boot <target> <mode> [device|boot_dir]
  mpsoc_boot_status [target]

Modes:
  local          Switch/update an existing SD/USB card to local SD boot
                 (boot-local.scr; kernel, DTB, bitstream, and rootfs from SD)
  netboot        Publish artifacts and switch the card to TFTP + NFS root
  netboot-sd     Publish artifacts and switch the card to TFTP + SD root
  qspi           Stage a QSPI boot firmware update (boot.bin/qspi_update.bin)
  status         Show which boot artifacts and scripts are ready

For local/netboot/netboot-sd the optional device argument (or MPSOC_SD_DEV)
is the SD/USB card; only boot.scr on the card is updated (no .wic rewrite).
Use mpsoc_sd <target> [--local|--netboot|--netboot-sd] to write a fresh .wic.
EOF
}

mpsoc_boot_file_state() {
  local path="$1"
  if [ -e "${path}" ]; then
    printf 'found (%s)' "$(stat -Lc '%s bytes' "${path}" 2>/dev/null || printf 'present')"
  else
    printf 'missing'
  fi
}

mpsoc_boot_status_run() {
  mpsoc_select_target "${1:-}" || return 1
  local deploy_dir netboot_dir
  deploy_dir=$(mpsoc_deploy_dir)
  netboot_dir=$(mpsoc_netboot_dir)

  mpsoc_log ">>> Boot status for ${MPSOC_TARGET}"
  mpsoc_log "Deploy dir:  ${deploy_dir}"
  mpsoc_log "Netboot dir: ${netboot_dir}"
  mpsoc_log "NFS export:  ${MPSOC_NFS_EXPORT_DIR}"
  mpsoc_log ""
  mpsoc_log "Build artifacts (deploy dir):"
  mpsoc_log "  SD .wic image:       $(mpsoc_boot_file_state "$(mpsoc_try_find_deploy_file "${MPSOC_SD_IMAGE_GLOB}" 2>/dev/null || printf '%s/%s' "${deploy_dir}" "${MPSOC_SD_IMAGE_GLOB}")")"
  mpsoc_log "  QSPI boot.bin:       $(mpsoc_boot_file_state "${deploy_dir}/boot.bin")"
  mpsoc_log "  Image/DTB/bitstream: $(mpsoc_boot_file_state "${deploy_dir}/${MPSOC_KERNEL_IMAGE_NAME}") / $(mpsoc_boot_file_state "${deploy_dir}/${MPSOC_DTB_NAME}") / $(mpsoc_boot_file_state "${deploy_dir}/${MPSOC_BITSTREAM_NAME}")"
  mpsoc_log "  Local boot script:   $(mpsoc_boot_file_state "$(mpsoc_try_find_deploy_file "boot.scr" 2>/dev/null || printf '%s/boot.scr' "${deploy_dir}")")"
  mpsoc_log ""
  mpsoc_log "Published boot files (netboot dir):"
  mpsoc_log "  Local SD script:     $(mpsoc_boot_file_state "${netboot_dir}/${MPSOC_LOCAL_BOOT_SCR_NAME:-boot-local.scr}")"
  mpsoc_log "  TFTP + SD script:    $(mpsoc_boot_file_state "${netboot_dir}/${MPSOC_BOOT_SCR_SD_NAME:-boot-sd.scr}")"
  mpsoc_log "  TFTP + NFS script:   $(mpsoc_boot_file_state "${netboot_dir}/${MPSOC_BOOT_SCR_NAME}")"
  mpsoc_log "  Image:               $(mpsoc_boot_file_state "${netboot_dir}/${MPSOC_KERNEL_IMAGE_NAME}")"
  mpsoc_log "  DTB:                 $(mpsoc_boot_file_state "${netboot_dir}/${MPSOC_DTB_NAME}")"
  mpsoc_log "  Bitstream:           $(mpsoc_boot_file_state "${netboot_dir}/${MPSOC_BITSTREAM_NAME}")"
  mpsoc_log "  Rootfs tarball:      $(mpsoc_boot_file_state "${netboot_dir}/${MPSOC_ROOTFS_ARCHIVE_NAME:-rootfs.tar.gz}")"
  mpsoc_log "  QSPI firmware:       $(mpsoc_boot_file_state "${netboot_dir}/${MPSOC_BOOTBIN_NAME:-boot.bin}")"
  mpsoc_log ""
  mpsoc_log "Switch boot modes:"
  mpsoc_log "  Offline SD:    mpsoc_boot ${MPSOC_TARGET} local [device]"
  mpsoc_log "  Netboot NFS:   mpsoc_boot ${MPSOC_TARGET} netboot [device]"
  mpsoc_log "  Netboot SD:    mpsoc_boot ${MPSOC_TARGET} netboot-sd [device]"
  mpsoc_log "  QSPI update:   mpsoc_boot ${MPSOC_TARGET} qspi [boot_dir]"
  mpsoc_log "  See also: doc/boot.md"
}

mpsoc_boot_card_mode() {
  local target="$1" mode_flag="$2"
  shift 2 || true
  local dev=""
  if [ "$#" -gt 0 ] && [ "${1#-}" = "$1" ]; then
    dev="$1"
    shift
  fi
  if [ -n "${dev}" ]; then
    export MPSOC_SD_DEV="${dev}"
  fi

  if [ "${mode_flag}" = "--local" ]; then
    mpsoc_select_target "${target}" || return 1
    local netboot_dir
    netboot_dir=$(mpsoc_netboot_dir)
    if ! mpsoc_publish_local_boot_scr "${netboot_dir}"; then
      mpsoc_err "Local SD boot script not found in $(mpsoc_deploy_dir)."
      mpsoc_err "Build the image with 'mpsoc_yocto_build ${MPSOC_TARGET}' first."
      return 1
    fi
    mpsoc_log ">>> Local SD boot script ready: ${netboot_dir}/${MPSOC_LOCAL_BOOT_SCR_NAME:-boot-local.scr}"
  else
    mpsoc_netboot_publish "${target}" || return 1
  fi
  mpsoc_sd_flash "${target}" --update-boot "${mode_flag}" "$@"
}

mpsoc_boot_run() {
  local target="${1:-}" mode="${2:-}"
  case "${target}" in
    -h|--help|help)
      mpsoc_boot_help
      return 0
      ;;
  esac
  if [ -z "${target}" ] || [ -z "${mode}" ]; then
    mpsoc_boot_help
    return 1
  fi
  shift 2 || true
  case "${mode}" in
    status)
      mpsoc_boot_status_run "${target}"
      ;;
    qspi)
      mpsoc_stage_qspi_update "${target}" "$@"
      ;;
    local|sd|offline)
      mpsoc_boot_card_mode "${target}" "--local" "$@"
      ;;
    netboot|nfs)
      mpsoc_boot_card_mode "${target}" "--netboot" "$@"
      ;;
    netboot-sd|tftp-sd)
      mpsoc_boot_card_mode "${target}" "--netboot-sd" "$@"
      ;;
    -h|--help|help)
      mpsoc_boot_help
      ;;
    *)
      mpsoc_err "Unknown boot mode: ${mode}"
      mpsoc_boot_help
      return 2
      ;;
  esac
}

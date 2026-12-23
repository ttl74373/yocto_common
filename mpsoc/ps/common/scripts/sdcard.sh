mpsoc_sd_flash() {
  mpsoc_select_target "${1:-}" || return 1
  local wic
  wic=$(mpsoc_find_deploy_file "${MPSOC_SD_IMAGE_GLOB}") || return 1

  local dev="${MPSOC_SD_DEV:-}"
  if [ -z "${dev}" ]; then
    if [ ! -t 0 ]; then
      mpsoc_err "Set MPSOC_SD_DEV=/dev/sdX for non-interactive SD flashing."
      return 1
    fi
    mpsoc_log ">>> Available block devices:"
    lsblk -dn -o NAME,SIZE,TYPE,RM,TRAN,MODEL 2>/dev/null || true
    printf '\n'
    read -r -p "Enter SD card block device (for example /dev/sdb): " dev || return 1
  fi
  if [ ! -b "${dev}" ]; then
    mpsoc_err "Not a block device: ${dev}"
    return 1
  fi

  local real_dev root_src root_disk
  real_dev=$(readlink -f "${dev}") || return 1
  root_src=$(findmnt -n -o SOURCE / 2>/dev/null || true)
  if [ -n "${root_src}" ]; then
    root_disk="/dev/$(lsblk -no PKNAME "${root_src}" 2>/dev/null | head -n 1)"
    if [ "${real_dev}" = "${root_src}" ] || [ "${real_dev}" = "${root_disk}" ]; then
      mpsoc_err "Refusing to write to the host root disk (${real_dev})."
      return 1
    fi
  fi

  mpsoc_log ">>> About to write:"
  mpsoc_log "    Image:  ${wic}"
  mpsoc_log "    Device: ${real_dev}"
  lsblk -o NAME,SIZE,TYPE,RM,TRAN,MODEL "${real_dev}" 2>/dev/null || true
  mpsoc_log "    WARNING: this erases the entire device."
  if ! mpsoc_confirm "Erase ${real_dev} and write the image?"; then
    mpsoc_log "SD card flash cancelled."
    return 1
  fi

  local part
  while IFS= read -r part; do
    [ -n "${part}" ] || continue
    [ "${part}" = "${real_dev}" ] && continue
    mpsoc_sudo umount "${part}" 2>/dev/null || true
  done < <(lsblk -ln -o PATH "${real_dev}" 2>/dev/null)

  mpsoc_log ">>> Writing image (this takes several minutes)..."
  date
  time mpsoc_sudo dd if="${wic}" of="${real_dev}" bs=4M status=progress conv=fsync || {
    mpsoc_err "dd failed while writing the SD card."
    return 1
  }
  mpsoc_sudo sync || true
  date
  mpsoc_log ">>> SD card written. Remove it safely and insert it into the board."
}

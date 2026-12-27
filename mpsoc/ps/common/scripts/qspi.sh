mpsoc_qspi_find_boot_dir() {
  local d mp
  if [ -n "${MPSOC_BOOT_MOUNT:-}" ] && [ -d "${MPSOC_BOOT_MOUNT}" ]; then
    printf '%s\n' "${MPSOC_BOOT_MOUNT}"
    return 0
  fi
  for d in "/media/${USER}/boot" "/run/media/${USER}/boot"; do
    if [ -d "${d}" ]; then
      printf '%s\n' "${d}"
      return 0
    fi
  done
  mp=$(lsblk -rno LABEL,MOUNTPOINT 2>/dev/null | awk '$1 == "boot" && $2 != "" { print $2; exit }')
  if [ -n "${mp}" ] && [ -d "${mp}" ]; then
    printf '%s\n' "${mp}"
    return 0
  fi
  return 1
}

qspi() {
  mpsoc_select_target "${1:-}" || return 1
  local boot_dir="${2:-}"
  if [ -z "${boot_dir}" ]; then
    boot_dir=$(mpsoc_qspi_find_boot_dir) || {
      mpsoc_err "No mounted FAT boot partition found."
      mpsoc_err "Mount the card's boot partition, or pass it explicitly: qspi ${MPSOC_TARGET} /path/to/boot"
      return 1
    }
  fi
  if [ ! -d "${boot_dir}" ]; then
    mpsoc_err "Boot partition directory does not exist: ${boot_dir}"
    return 1
  fi

  local deploy_dir bootbin bootscr kernel dtb bitstream bitstream_tmp=""
  deploy_dir=$(mpsoc_deploy_dir)
  bootbin=$(mpsoc_try_find_deploy_file "boot.bin") || {
    mpsoc_warn "boot.bin not found in ${deploy_dir}; building it with bootbin..."
    mpsoc_build_bootbin "${MPSOC_TARGET}" || return 1
    bootbin=$(mpsoc_find_deploy_file "boot.bin") || return 1
  }
  bootscr=$(mpsoc_find_deploy_file "${MPSOC_BOOT_SCR_NAME}") || return 1
  kernel=$(mpsoc_find_deploy_file "${MPSOC_KERNEL_IMAGE_NAME}") || return 1
  dtb=$(mpsoc_find_deploy_file "${MPSOC_DTB_NAME}") || return 1
  bitstream=$(mpsoc_try_find_deploy_file "${MPSOC_BITSTREAM_NAME}") || {
    bitstream_tmp=$(mktemp) || return 1
    mpsoc_extract_bitstream "${MPSOC_XSA_FILE}" "${bitstream_tmp}" || {
      rm -f "${bitstream_tmp}"
      return 1
    }
    bitstream="${bitstream_tmp}"
  }

  local bootbin_real bootbin_size erase_size
  bootbin_real=$(readlink -f "${bootbin}") || return 1
  bootbin_size=$(stat -c '%s' "${bootbin_real}") || return 1
  erase_size=$((MPSOC_QSPI_ERASE_SIZE))
  if [ "${bootbin_size}" -gt "${erase_size}" ]; then
    mpsoc_err "boot.bin is ${bootbin_size} bytes, larger than MPSOC_QSPI_ERASE_SIZE=${MPSOC_QSPI_ERASE_SIZE} (${erase_size} bytes)."
    mpsoc_err "The KR260 factory layout boots boot.bin from the Image A slot (0x${MPSOC_QSPI_UPDATE_OFFSET#0x}, size ${MPSOC_QSPI_ERASE_SIZE} bytes); shrink boot.bin or update the slot layout."
    return 1
  fi

  mpsoc_log ">>> Staging boot files and QSPI update marker in ${boot_dir}:"
  mpsoc_log "    ${MPSOC_BOOT_SCR_NAME}, ${MPSOC_KERNEL_IMAGE_NAME}, ${MPSOC_DTB_NAME}, ${MPSOC_BITSTREAM_NAME}, ${MPSOC_QSPI_UPDATE_NAME} (${bootbin_size} bytes)"
  if ! mpsoc_confirm "Copy these files into ${boot_dir}?"; then
    mpsoc_log "QSPI staging cancelled."
    return 1
  fi

  cp -Lv "${bootbin}" "${boot_dir}/${MPSOC_QSPI_UPDATE_NAME}" || return 1
  cp -Lv "${bootscr}" "${boot_dir}/${MPSOC_BOOT_SCR_NAME}" || return 1
  cp -Lv "${kernel}" "${boot_dir}/${MPSOC_KERNEL_IMAGE_NAME}" || return 1
  cp -Lv "${dtb}" "${boot_dir}/${MPSOC_DTB_NAME}" || return 1
  cp -Lv "${bitstream}" "${boot_dir}/${MPSOC_BITSTREAM_NAME}" || return 1
  rm -f "${bitstream_tmp}"
  sync || true

  local mountpoint=""
  mountpoint=$(findmnt -rn -o TARGET --target "${boot_dir}" 2>/dev/null | head -n 1 || true)
  if [ -n "${mountpoint}" ] && [ "${mountpoint}" = "${boot_dir}" ]; then
    if mpsoc_confirm "Unmount ${boot_dir} now?"; then
      mpsoc_sudo umount "${boot_dir}" || {
        mpsoc_err "Failed to unmount ${boot_dir}"
        return 1
      }
      mpsoc_log ">>> Unmounted ${boot_dir}."
    else
      mpsoc_log "    Remember to unmount ${boot_dir} before removing the card."
    fi
  fi

  mpsoc_log ">>> QSPI update staged in ${boot_dir}."
  mpsoc_log "    Next: remove the card, insert it into the KR260, and power-cycle the board."
  mpsoc_log "    U-Boot's boot.scr will find ${MPSOC_QSPI_UPDATE_NAME}, write it to the QSPI Image A slot, delete the marker, and reset once."
  mpsoc_log "    The second boot will use the new 2024.2 firmware and start Linux. Do not interrupt the QSPI write."
}

mpsoc_find_mtd_utils_bin() {
  local name="$1" f link root candidate
  if [ -n "${MPSOC_MTD_UTILS_DIR:-}" ] && [ -x "${MPSOC_MTD_UTILS_DIR}/${name}" ]; then
    printf '%s\n' "${MPSOC_MTD_UTILS_DIR}/${name}"
    return 0
  fi
  for f in \
    "${MPSOC_YOCTO_DIR}"/build/tmp/work/*/core-image-minimal/*/rootfs/usr/sbin/"${name}" \
    "${MPSOC_YOCTO_DIR}"/build/tmp/work/*/core-image-minimal/*/rootfs/usr/sbin/"${name}.mtd-utils"; do
    [ -e "${f}" ] || continue
    if [ -x "${f}" ]; then
      printf '%s\n' "${f}"
      return 0
    fi
    if [ -L "${f}" ]; then
      link=$(readlink "${f}")
      root="${f%/usr/sbin/*}"
      case "${link}" in
        /*) candidate="${root}${link}" ;;
        *)  candidate="$(dirname "${f}")/${link}" ;;
      esac
      if [ -x "${candidate}" ]; then
        printf '%s\n' "${candidate}"
        return 0
      fi
    fi
  done
  return 1
}

mpsoc_make_rescue_dtb() {
  local src="$1" dst="$2" dts
  mpsoc_require_cmd dtc || return 1
  mpsoc_require_cmd python3 || return 1
  dts=$(mktemp) || return 1
  if ! dtc -I dtb -O dts "${src}" -o "${dts}" 2>/dev/null; then
    rm -f "${dts}"
    mpsoc_err "Failed to decompile DTB: ${src}"
    return 1
  fi
  if ! python3 - "${dts}" <<'PY'
import sys
path = sys.argv[1]
text = open(path).read()
for header in (
    "pl-bus {",
    "interrupt-controller@80010000 {",
    "dma@80030000 {",
    "gpio@80000000 {",
):
    idx = text.find(header)
    if idx < 0:
        raise SystemExit("node not found in DTB: " + header)
    brace = text.index("{", idx)
    text = text[:brace + 1] + '\n\t\tstatus = "disabled";' + text[brace + 1:]

for header in (
    "zyxclmm_drm {",
):
    idx = text.find(header)
    if idx >= 0:
        brace = text.index("{", idx)
        text = text[:brace + 1] + '\n\t\tstatus = "disabled";' + text[brace + 1:]

for header in (
    "my_module@80020000 {",
    "mpsoc_axi_regs@80020000 {",
):
    idx = text.find(header)
    if idx >= 0:
        brace = text.index("{", idx)
        text = text[:brace + 1] + '\n\t\tstatus = "disabled";' + text[brace + 1:]

open(path, "w").write(text)
PY
  then
    rm -f "${dts}"
    mpsoc_err "Failed to disable PL nodes in rescue DTB"
    return 1
  fi
  if ! dtc -I dts -O dtb -o "${dst}" "${dts}" 2>/dev/null; then
    rm -f "${dts}" "${dst}"
    mpsoc_err "Failed to compile rescue DTB: ${dst}"
    return 1
  fi
  rm -f "${dts}"
}

mpsoc_stage_qspi_recovery() {
  mpsoc_select_target "${1:-}" || return 1
  local boot_dir="${2:-}"
  mpsoc_require_cmd python3 || return 1

  local deploy_dir bootbin bootscr kernel dtb bitstream
  deploy_dir=$(mpsoc_deploy_dir)
  bootbin=$(mpsoc_try_find_deploy_file "boot.bin") || {
    mpsoc_warn "boot.bin not found in ${deploy_dir}; building it with bootbin..."
    mpsoc_build_bootbin "${MPSOC_TARGET}" || return 1
    bootbin=$(mpsoc_find_deploy_file "boot.bin") || return 1
  }
  bootscr=$(mpsoc_find_deploy_file "${MPSOC_BOOT_SCR_NAME}") || return 1
  kernel=$(mpsoc_find_deploy_file "${MPSOC_KERNEL_IMAGE_NAME}") || return 1
  dtb=$(mpsoc_find_deploy_file "${MPSOC_DTB_NAME}") || return 1
  bitstream=$(mpsoc_try_find_deploy_file "${MPSOC_BITSTREAM_NAME}") || {
    local tmp_bs
    tmp_bs=$(mktemp) || return 1
    mpsoc_extract_bitstream "${MPSOC_XSA_FILE}" "${tmp_bs}" || {
      rm -f "${tmp_bs}"
      return 1
    }
    bitstream="${tmp_bs}"
  }

  local rescue_dir flash_unlock="" flashcp="" rc=0
  rescue_dir=$(mktemp -d) || return 1
  mpsoc_make_rescue_dtb "$(readlink -f "${dtb}")" "${rescue_dir}/system.dtb" || {
    rm -rf "${rescue_dir}"
    return 1
  }
  cp -L "${bootbin}" "${rescue_dir}/boot.bin" || rc=1
  if [ "${rc}" -eq 0 ]; then
    flash_unlock=$(mpsoc_find_mtd_utils_bin flash_unlock) || true
    flashcp=$(mpsoc_find_mtd_utils_bin flashcp) || true
    if [ -z "${flash_unlock}" ] || [ -z "${flashcp}" ]; then
      mpsoc_warn "mtd-utils binaries (flash_unlock/flashcp) were not found in the Yocto build rootfs."
      mpsoc_warn "They will be expected on the board (included via IMAGE_INSTALL += mtd-utils)."
    else
      cp "${flash_unlock}" "${rescue_dir}/flash_unlock" || rc=1
      cp "${flashcp}" "${rescue_dir}/flashcp" || rc=1
    fi
  fi
  if [ "${rc}" -ne 0 ]; then
    rm -rf "${rescue_dir}"
    return 1
  fi

  if [ -z "${boot_dir}" ]; then
    mpsoc_log ""
    mpsoc_log ">>> RESCUE QSPI UPDATE: a card swap is needed."
    mpsoc_log "    1. Power off the KR260 and remove the SD card/USB boot media."
    mpsoc_log "    2. Insert it into this build machine and wait for the FAT 'boot' partition to mount."
    read -r -p "Press Enter once the boot partition is mounted... " _ || { rm -rf "${rescue_dir}"; return 1; }
    boot_dir=$(mpsoc_qspi_find_boot_dir) || {
      read -r -p "Enter path to the mounted FAT boot partition: " boot_dir || { rm -rf "${rescue_dir}"; return 1; }
    }
  fi
  if [ ! -d "${boot_dir}" ]; then
    mpsoc_err "Boot partition directory does not exist: ${boot_dir}"
    rm -rf "${rescue_dir}"
    return 1
  fi

  mpsoc_log ">>> Staging rescue files in ${boot_dir}:"
  mpsoc_log "    system.dtb (PL-disabled rescue, QSPI partitions preserved), system.dtb.new (current new DTB), boot.bin, boot.scr, Image, system.bit"
  if ! mpsoc_confirm "Copy rescue files into ${boot_dir}?"; then
    mpsoc_log "QSPI rescue staging cancelled."
    rm -rf "${rescue_dir}"
    return 1
  fi

  cp -Lv "${dtb}" "${boot_dir}/${MPSOC_DTB_NAME}.new" || rc=1
  [ "${rc}" -eq 0 ] && { cp -Lv "${rescue_dir}/system.dtb" "${boot_dir}/${MPSOC_DTB_NAME}" || rc=1; }
  [ "${rc}" -eq 0 ] && { cp -Lv "${rescue_dir}/boot.bin" "${boot_dir}/boot.bin" || rc=1; }
  if [ "${rc}" -eq 0 ] && [ -n "${flash_unlock}" ]; then
    cp -Lv "${rescue_dir}/flash_unlock" "${boot_dir}/flash_unlock" || rc=1
    cp -Lv "${rescue_dir}/flashcp" "${boot_dir}/flashcp" || rc=1
  fi
  [ "${rc}" -eq 0 ] && { cp -Lv "${bootscr}" "${boot_dir}/${MPSOC_BOOT_SCR_NAME}" || rc=1; }
  [ "${rc}" -eq 0 ] && { cp -Lv "${kernel}" "${boot_dir}/${MPSOC_KERNEL_IMAGE_NAME}" || rc=1; }
  [ "${rc}" -eq 0 ] && { cp -Lv "${bitstream}" "${boot_dir}/${MPSOC_BITSTREAM_NAME}" || rc=1; }
  [ "${rc}" -eq 0 ] && rm -f "${boot_dir}/${MPSOC_QSPI_UPDATE_NAME}"
  if [ "${rc}" -ne 0 ]; then
    mpsoc_err "Failed to stage rescue files."
    rm -rf "${rescue_dir}"
    return 1
  fi
  sync || true
  rm -rf "${rescue_dir}"

  local mountpoint=""
  mountpoint=$(findmnt -rn -o TARGET --target "${boot_dir}" 2>/dev/null | head -n 1 || true)
  if [ -n "${mountpoint}" ] && [ "${mountpoint}" = "${boot_dir}" ]; then
    if mpsoc_confirm "Unmount ${boot_dir} now?"; then
      mpsoc_sudo umount "${boot_dir}" || {
        mpsoc_err "Failed to unmount ${boot_dir}"
        return 1
      }
      mpsoc_log ">>> Unmounted ${boot_dir}."
    else
      mpsoc_log "    Remember to unmount ${boot_dir} before removing the card."
    fi
  fi

  if [ "${MPSOC_RECOVER_STAGE_ONLY:-0}" = "1" ]; then
    mpsoc_log ">>> Rescue staging complete (MPSOC_RECOVER_STAGE_ONLY=1)."
    return 0
  fi

  mpsoc_require_cmd python3 || return 1
  local serial="${MPSOC_SERIAL_DEV}"
  if [ ! -e "${serial}" ]; then
    mpsoc_err "Serial device not found: ${serial}"
    mpsoc_err "Set MPSOC_SERIAL_DEV to the KR260 serial console device and retry."
    return 1
  fi
  local log="${MPSOC_QSPI_RECOVER_LOG:-/tmp/mpsoc_kr260_provision.log}"

  mpsoc_log ""
  mpsoc_log ">>> Now move the card to the KR260:"
  mpsoc_log "    - Insert the card into the KR260."
  mpsoc_log "    - Connect the serial console (${serial}) if not already connected."
  mpsoc_log "    - Power-cycle the KR260, then press Enter here right away."
  read -r -p "Press Enter once the board is powered on... " _ || return 1

  mpsoc_log ">>> Driving the serial console rescue flow (log: ${log})..."
  if ! python3 "${DIR_MPSOC}/ps/common/scripts/qspi_recover.py" \
      --serial "${serial}" \
      --timeout "${MPSOC_QSPI_RECOVER_TIMEOUT:-240}" \
      --logfile "${log}"; then
    mpsoc_err "Serial rescue flow failed. See ${log} for the transcript."
    return 1
  fi
  mpsoc_log ">>> QSPI rescue completed; the board is running the new firmware."
}

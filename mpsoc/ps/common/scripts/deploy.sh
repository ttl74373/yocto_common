mpsoc_try_find_deploy_file() {
  local pattern="$1"
  local deploy_dir
  deploy_dir=$(mpsoc_deploy_dir)
  if [ ! -d "${deploy_dir}" ]; then
    return 1
  fi
  local match=""
  match=$(find "${deploy_dir}" -maxdepth 1 \( -type f -o -type l \) -name "${pattern}" 2>/dev/null | sort | tail -n 1)
  if [ -z "${match}" ]; then
    return 1
  fi
  printf '%s\n' "${match}"
}

mpsoc_find_deploy_file() {
  local pattern="$1"
  local match=""
  match=$(mpsoc_try_find_deploy_file "${pattern}") || {
    mpsoc_err "No file matching '${pattern}' in $(mpsoc_deploy_dir)"
    return 1
  }
  printf '%s\n' "${match}"
}

mpsoc_make_boot_scr() {
  local input="$1"
  local output="$2"
  mpsoc_require_cmd mkimage || return 1
  if [ ! -f "${input}" ]; then
    mpsoc_err "Boot script template not found: ${input}"
    return 1
  fi
  local tmp_src
  tmp_src=$(mktemp) || return 1
  mpsoc_render_template "${input}" "${tmp_src}" || {
    rm -f "${tmp_src}"
    return 1
  }
  rm -f "${output}"
  if ! mkimage -A arm64 -T script -C none -n "mpsoc boot script" \
      -d "${tmp_src}" "${output}" >/dev/null; then
    rm -f "${tmp_src}"
    mpsoc_err "mkimage failed while creating ${output}"
    return 1
  fi
  chmod 0644 "${output}" || true
  rm -f "${tmp_src}"
}

mpsoc_extract_bitstream() {
  local xsa="$1"
  local output="$2"
  mpsoc_require_cmd unzip || return 1
  if [ ! -f "${xsa}" ]; then
    mpsoc_err "XSA file not found: ${xsa}"
    return 1
  fi
  rm -f "${output}"
  if ! unzip -p "${xsa}" '*.bit' >"${output}" 2>/dev/null; then
    mpsoc_err "Failed to extract a .bit file from ${xsa}"
    rm -f "${output}"
    return 1
  fi
  if [ ! -s "${output}" ]; then
    mpsoc_err "Extracted bitstream is empty: ${xsa}"
    rm -f "${output}"
    return 1
  fi
}

mpsoc_deploy_tftp() {
  mpsoc_select_target "${1:-}" || return 1
  local kernel dtb deploy_dir
  deploy_dir=$(mpsoc_deploy_dir)
  kernel=$(mpsoc_find_deploy_file "${MPSOC_KERNEL_IMAGE_NAME}") || return 1
  dtb=$(mpsoc_try_find_deploy_file "${MPSOC_DTB_NAME}") || {
    mpsoc_warn "${MPSOC_DTB_NAME} not found; trying a machine-specific DTB."
    dtb=$(mpsoc_find_deploy_file "*${MPSOC_MACHINE}*.dtb") || return 1
  }

  local bitstream bitstream_tmp=""
  bitstream=$(mpsoc_try_find_deploy_file "${MPSOC_BITSTREAM_NAME}") || {
    mpsoc_warn "${MPSOC_BITSTREAM_NAME} not found in deploy dir; extracting from ${MPSOC_XSA_FILE}."
    bitstream_tmp=$(mktemp) || return 1
    mpsoc_extract_bitstream "${MPSOC_XSA_FILE}" "${bitstream_tmp}" || {
      rm -f "${bitstream_tmp}"
      return 1
    }
    bitstream="${bitstream_tmp}"
  }

  local tftp_dir="${MPSOC_TFTP_DIR:-/var/lib/tftpboot/${MPSOC_TARGET_NAME}_yocto}"
  local boot_scr
  boot_scr=$(mktemp) || { rm -f "${bitstream_tmp}"; return 1; }
  if ! mpsoc_make_boot_scr "${MPSOC_BOOT_SCRIPT}" "${boot_scr}"; then
    rm -f "${boot_scr}" "${bitstream_tmp}"
    return 1
  fi

  mpsoc_log ">>> Deploying ${MPSOC_TARGET} boot artifacts to ${tftp_dir}..."
  mpsoc_ensure_dir "${tftp_dir}" || { rm -f "${boot_scr}" "${bitstream_tmp}"; return 1; }
  mpsoc_copy_file "${kernel}" "${tftp_dir}/${MPSOC_KERNEL_IMAGE_NAME}" || { rm -f "${boot_scr}" "${bitstream_tmp}"; return 1; }
  mpsoc_copy_file "${dtb}" "${tftp_dir}/${MPSOC_DTB_NAME}" || { rm -f "${boot_scr}" "${bitstream_tmp}"; return 1; }
  mpsoc_copy_file "${bitstream}" "${tftp_dir}/${MPSOC_BITSTREAM_NAME}" || { rm -f "${boot_scr}" "${bitstream_tmp}"; return 1; }
  mpsoc_copy_file "${boot_scr}" "${tftp_dir}/${MPSOC_BOOT_SCR_NAME}" || { rm -f "${boot_scr}" "${bitstream_tmp}"; return 1; }
  rm -f "${boot_scr}" "${bitstream_tmp}"
  mpsoc_log ">>> TFTP deployment complete (kernel, DTB, ${MPSOC_BITSTREAM_NAME}, ${MPSOC_BOOT_SCR_NAME})."
  mpsoc_log "    Image deploy dir was: ${deploy_dir}"
}

mpsoc_nfs_setup() {
  mpsoc_select_target "${1:-}" || return 1
  local export_dir="${MPSOC_NFS_EXPORT_DIR:-/srv/nfs/${MPSOC_TARGET_NAME}_rootfs}"
  local export_subnet="${MPSOC_BOARD_IP%.*}.0/24"
  local rootfs=""
  rootfs=$(mpsoc_try_find_deploy_file "${MPSOC_IMAGE_NAME}-${MPSOC_MACHINE}*.rootfs.tar.gz") || \
  rootfs=$(mpsoc_try_find_deploy_file "${MPSOC_IMAGE_NAME}-${MPSOC_MACHINE}*.tar.gz") || {
    mpsoc_err "Could not find a rootfs tarball for ${MPSOC_TARGET} in $(mpsoc_deploy_dir)"
    return 1
  }

  mpsoc_log ">>> NFS root setup will:"
  mpsoc_log "    - install nfs-kernel-server if missing"
  mpsoc_log "    - unpack ${rootfs} into ${export_dir}"
  mpsoc_log "    - allow ${export_subnet} to mount ${export_dir}"
  if ! mpsoc_confirm "Proceed with NFS setup?"; then
    mpsoc_log "NFS setup cancelled."
    return 1
  fi

  if ! command -v exportfs >/dev/null 2>&1; then
    mpsoc_require_cmd apt-get || return 1
    mpsoc_sudo apt-get update || return 1
    mpsoc_sudo apt-get install -y nfs-kernel-server || return 1
  fi

  mpsoc_sudo mkdir -p "${export_dir}" || return 1
  mpsoc_sudo tar -xzf "${rootfs}" -C "${export_dir}" || return 1

  local exports_line="${export_dir} ${export_subnet}(rw,sync,no_root_squash,no_subtree_check)"
  if ! grep -qsF "${exports_line}" /etc/exports; then
    printf '%s\n' "${exports_line}" | mpsoc_sudo tee -a /etc/exports >/dev/null || return 1
    mpsoc_log "    Added /etc/exports entry."
  else
    mpsoc_log "    /etc/exports already has this entry."
  fi
  mpsoc_sudo systemctl restart nfs-kernel-server || return 1
  mpsoc_log ">>> NFS export ready: ${export_dir} -> ${export_subnet}"
  if [ -f "${MPSOC_BOOT_SCRIPT_NFS:-}" ]; then
    local nfs_boot_scr
    nfs_boot_scr=$(mktemp) || return 1
    if mpsoc_make_boot_scr "${MPSOC_BOOT_SCRIPT_NFS}" "${nfs_boot_scr}"; then
      mpsoc_copy_file "${nfs_boot_scr}" "${MPSOC_TFTP_DIR:-/var/lib/tftpboot/${MPSOC_TARGET_NAME}_yocto}/${MPSOC_BOOT_SCR_NAME}" || true
    fi
    rm -f "${nfs_boot_scr}"
  fi
}

boot_scr() {
  mpsoc_select_target "${1:-}" || return 1
  local out="${2:-${MPSOC_YOCTO_DIR:-/tmp}/boot.scr}"
  mpsoc_make_boot_scr "${MPSOC_BOOT_SCRIPT}" "${out}" || return 1
  mpsoc_log "Wrote ${out}"
}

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

mpsoc_publish_file() {
  local src="$1"
  local dest="$2"
  if [ ! -f "${src}" ]; then
    mpsoc_err "Publish source not found: ${src}"
    return 1
  fi
  local dir tmp
  dir=$(dirname "${dest}")
  mpsoc_ensure_dir "${dir}" || return 1
  tmp="${dest}.tmp.$$"
  if [ -w "${dir}" ]; then
    cp -L -- "${src}" "${tmp}" || { rm -f "${tmp}"; return 1; }
    chmod 0644 "${tmp}" || true
    mv -f -- "${tmp}" "${dest}" || { rm -f "${tmp}"; return 1; }
  else
    mpsoc_sudo cp -L -- "${src}" "${tmp}" || { mpsoc_sudo rm -f "${tmp}"; return 1; }
    mpsoc_sudo chmod 0644 "${tmp}" || true
    mpsoc_sudo mv -f -- "${tmp}" "${dest}" || { mpsoc_sudo rm -f "${tmp}"; return 1; }
  fi
}

mpsoc_find_rootfs_archive() {
  mpsoc_try_find_deploy_file "${MPSOC_YOCTO_IMAGE_NAME}-${MPSOC_MACHINE}*.rootfs.tar.gz" || \
    mpsoc_try_find_deploy_file "${MPSOC_YOCTO_IMAGE_NAME}-${MPSOC_MACHINE}*.tar.gz"
}

mpsoc_nfs_refresh_export() {
  mpsoc_select_target "${1:-}" || return 1
  if [ "${MPSOC_NFS_AUTO_REFRESH:-1}" != "1" ]; then
    return 0
  fi
  local export_dir="${MPSOC_NFS_EXPORT_DIR:-/srv/nfs/${MPSOC_TARGET_NAME}_rootfs}"
  if [ ! -d "${export_dir}" ]; then
    return 0
  fi
  local rootfs=""
  rootfs=$(mpsoc_find_rootfs_archive) || return 0
  case "${export_dir}" in
    ""|"/"|"/srv"|"/srv/nfs"|"/var"|"/home"|"/tmp")
      mpsoc_err "Refusing to refresh unsafe NFS export directory: ${export_dir}"
      return 1
      ;;
  esac
  mpsoc_log ">>> Refreshing NFS root at ${export_dir} from $(basename "${rootfs}")..."
  if ! mpsoc_confirm "Replace the contents of ${export_dir} with the new rootfs?"; then
    mpsoc_log "    Skipped NFS export refresh (set MPSOC_ASSUME_YES=1 to automate)."
    return 0
  fi
  # Refresh in place while preserving directories that the running board may
  # have mounted (proc/sysfs/devtmpfs/tmpfs) and /etc/dropbear host keys.
  # Replacing those directories on the server detaches live mounts and breaks
  # `reboot`/SSH on the board.
  local entries=() entry base
  mapfile -d '' entries < <(find "${export_dir}" -mindepth 1 -maxdepth 1 -print0)
  for entry in "${entries[@]}"; do
    base="${entry##*/}"
    case "${base}" in
      dev|proc|sys|run|tmp)
        # Keep the directory itself (it may be a live mountpoint) but clear
        # stale server-side contents.
        if [ -d "${entry}" ]; then
          mpsoc_sudo find "${entry}" -mindepth 1 -delete || return 1
        fi
        continue
        ;;
      etc)
        if [ -d "${entry}" ]; then
          mpsoc_sudo find "${entry}" -mindepth 1 -maxdepth 1 \
            ! -name dropbear -exec rm -rf -- {} + || return 1
        fi
        ;;
      var)
        if [ -d "${entry}" ]; then
          mpsoc_sudo find "${entry}" -mindepth 1 -maxdepth 1 \
            ! -name volatile -exec rm -rf -- {} + || return 1
        fi
        if [ -d "${entry}/volatile" ]; then
          mpsoc_sudo find "${entry}/volatile" -mindepth 1 -delete || return 1
        fi
        ;;
      *)
        mpsoc_sudo rm -rf -- "${entry}" || return 1
        ;;
    esac
  done
  mpsoc_sudo tar -xzf "${rootfs}" -C "${export_dir}" || return 1
  if command -v exportfs >/dev/null 2>&1; then
    mpsoc_sudo exportfs -ra || return 1
  fi
  mpsoc_log ">>> NFS root refreshed: ${export_dir}"
}

mpsoc_publish_local_boot_scr() {
  local netboot_dir="${1:-$(mpsoc_netboot_dir)}"
  local local_src=""
  local_src=$(mpsoc_try_find_deploy_file "boot.scr") || return 1
  mpsoc_publish_file "${local_src}" "${netboot_dir}/${MPSOC_LOCAL_BOOT_SCR_NAME:-boot-local.scr}"
}

mpsoc_netboot_publish() {
  mpsoc_select_target "${1:-}" || return 1
  local deploy_dir kernel dtb bitstream bitstream_tmp="" netboot_dir rootfs="" bootbin=""
  deploy_dir=$(mpsoc_deploy_dir)
  netboot_dir=$(mpsoc_netboot_dir)

  kernel=$(mpsoc_find_deploy_file "${MPSOC_KERNEL_IMAGE_NAME}") || return 1
  dtb=$(mpsoc_try_find_deploy_file "${MPSOC_DTB_NAME}") || {
    mpsoc_warn "${MPSOC_DTB_NAME} not found; trying a machine-specific DTB."
    dtb=$(mpsoc_find_deploy_file "*${MPSOC_MACHINE}*.dtb") || return 1
  }
  bitstream=$(mpsoc_try_find_deploy_file "${MPSOC_BITSTREAM_NAME}") || {
    mpsoc_warn "${MPSOC_BITSTREAM_NAME} not found in deploy dir; extracting from ${MPSOC_XSA_FILE}."
    bitstream_tmp=$(mktemp) || return 1
    mpsoc_extract_bitstream "${MPSOC_XSA_FILE}" "${bitstream_tmp}" || {
      rm -f "${bitstream_tmp}"
      return 1
    }
    bitstream="${bitstream_tmp}"
  }

  mpsoc_log ">>> Publishing ${MPSOC_TARGET} netboot artifacts to ${netboot_dir}..."
  if ! mpsoc_ensure_dir "${netboot_dir}"; then
    rm -f "${bitstream_tmp}"
    return 1
  fi

  local copy_failed=0
  mpsoc_publish_file "${kernel}" "${netboot_dir}/${MPSOC_KERNEL_IMAGE_NAME}" || copy_failed=1
  mpsoc_publish_file "${dtb}" "${netboot_dir}/${MPSOC_DTB_NAME}" || copy_failed=1
  mpsoc_publish_file "${bitstream}" "${netboot_dir}/${MPSOC_BITSTREAM_NAME}" || copy_failed=1

  local boot_scr
  boot_scr=$(mktemp) || copy_failed=1
  if [ "${copy_failed}" = "0" ]; then
    if mpsoc_make_boot_scr "${MPSOC_BOOT_SCRIPT}" "${boot_scr}"; then
      mpsoc_publish_file "${boot_scr}" "${netboot_dir}/${MPSOC_BOOT_SCR_SD_NAME:-boot-sd.scr}" || copy_failed=1
    else
      copy_failed=1
    fi
  fi
  if [ "${copy_failed}" = "0" ]; then
    local primary_boot_script="${MPSOC_BOOT_SCRIPT_NFS:-${MPSOC_BOOT_SCRIPT}}"
    if mpsoc_make_boot_scr "${primary_boot_script}" "${boot_scr}"; then
      mpsoc_publish_file "${boot_scr}" "${netboot_dir}/${MPSOC_BOOT_SCR_NAME}" || copy_failed=1
    else
      copy_failed=1
    fi
  fi
  rm -f "${boot_scr}"

  if [ "${copy_failed}" = "0" ]; then
    if mpsoc_publish_local_boot_scr "${netboot_dir}"; then
      :
    else
      mpsoc_warn "Yocto deploy boot.scr not found in ${deploy_dir}; local SD boot script not published."
    fi
  fi

  if [ "${copy_failed}" = "0" ]; then
    if rootfs=$(mpsoc_find_rootfs_archive); then
      mpsoc_publish_file "${rootfs}" "${netboot_dir}/${MPSOC_ROOTFS_ARCHIVE_NAME:-rootfs.tar.gz}" || copy_failed=1
    else
      mpsoc_warn "Rootfs tarball not found in ${deploy_dir}; NFS root archive not published."
    fi
  fi
  if [ "${copy_failed}" = "0" ]; then
    if bootbin=$(mpsoc_try_find_deploy_file "boot.bin"); then
      mpsoc_publish_file "${bootbin}" "${netboot_dir}/${MPSOC_BOOTBIN_NAME:-boot.bin}" || copy_failed=1
      if [ "${copy_failed}" = "0" ]; then
        mpsoc_publish_file "${bootbin}" "${netboot_dir}/${MPSOC_QSPI_UPDATE_NAME}" || copy_failed=1
      fi
    else
      mpsoc_warn "boot.bin not found in ${deploy_dir}; run 'create_bootbin ${MPSOC_TARGET}' to publish boot firmware."
    fi
  fi

  rm -f "${bitstream_tmp}"
  if [ "${copy_failed}" != "0" ]; then
    mpsoc_err "Failed to publish one or more netboot artifacts to ${netboot_dir}"
    return 1
  fi

  mpsoc_log ">>> Published to ${netboot_dir}:"
  mpsoc_log "    ${MPSOC_KERNEL_IMAGE_NAME}, ${MPSOC_DTB_NAME}, ${MPSOC_BITSTREAM_NAME}"
  mpsoc_log "    ${MPSOC_BOOT_SCR_NAME} (NFS root), ${MPSOC_BOOT_SCR_SD_NAME:-boot-sd.scr} (TFTP + SD root)"
  if [ -f "${netboot_dir}/${MPSOC_LOCAL_BOOT_SCR_NAME:-boot-local.scr}" ]; then
    mpsoc_log "    ${MPSOC_LOCAL_BOOT_SCR_NAME:-boot-local.scr} (local SD boot)"
  fi
  if [ -f "${netboot_dir}/${MPSOC_ROOTFS_ARCHIVE_NAME:-rootfs.tar.gz}" ]; then
    mpsoc_log "    ${MPSOC_ROOTFS_ARCHIVE_NAME:-rootfs.tar.gz}"
  fi
  if [ -f "${netboot_dir}/${MPSOC_BOOTBIN_NAME:-boot.bin}" ]; then
    mpsoc_log "    ${MPSOC_BOOTBIN_NAME:-boot.bin}, ${MPSOC_QSPI_UPDATE_NAME} (staged; not flashed automatically)"
  fi
  mpsoc_nfs_refresh_export "${MPSOC_TARGET}" || return 1
}

mpsoc_deploy_tftp() {
  mpsoc_netboot_publish "$@"
}

nfs() {
  mpsoc_select_target "${1:-}" || return 1
  local export_dir="${MPSOC_NFS_EXPORT_DIR:-/srv/nfs/${MPSOC_TARGET_NAME}_rootfs}"
  local export_subnet="${MPSOC_NFS_EXPORT_SUBNET:-$(mpsoc_nfs_export_subnet)}"
  local rootfs=""
  rootfs=$(mpsoc_find_rootfs_archive) || {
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
    local nfs_boot_scr netboot_dir
    netboot_dir=$(mpsoc_netboot_dir)
    nfs_boot_scr=$(mktemp) || return 1
    if mpsoc_make_boot_scr "${MPSOC_BOOT_SCRIPT_NFS}" "${nfs_boot_scr}"; then
      mpsoc_publish_file "${nfs_boot_scr}" "${netboot_dir}/${MPSOC_BOOT_SCR_NAME}" || true
    fi
    rm -f "${nfs_boot_scr}"
  fi
}

mpsoc_tftp_server_setup() {
  mpsoc_select_target "${1:-}" || return 1
  local netboot_dir
  netboot_dir=$(mpsoc_netboot_dir)
  mpsoc_ensure_dir "${netboot_dir}" || return 1

  mpsoc_log ">>> TFTP server setup for ${MPSOC_TARGET} (root: ${netboot_dir})..."
  if ! command -v in.tftpd >/dev/null 2>&1 && [ ! -x /usr/sbin/in.tftpd ]; then
    if ! mpsoc_confirm "Install tftpd-hpa?"; then
      mpsoc_warn "tftpd-hpa is not installed; skipping TFTP service configuration."
      return 1
    fi
    mpsoc_require_cmd apt-get || return 1
    mpsoc_sudo apt-get update || return 1
    mpsoc_sudo apt-get install -y tftpd-hpa || return 1
  fi

  local desired_root="${netboot_dir%/}"
  local prefix_no_slash="${MPSOC_TFTP_PATH_PREFIX%/}"
  if [ -n "${prefix_no_slash}" ] && [ "${desired_root%/${prefix_no_slash}}" != "${desired_root}" ]; then
    desired_root="${desired_root%/${prefix_no_slash}}"
  fi
  [ -n "${desired_root}" ] || desired_root="/"
  local conf=/etc/default/tftpd-hpa
  local dir_line="TFTP_DIRECTORY=\"${desired_root}\""
  if [ -f "${conf}" ] && grep -qsF "${dir_line}" "${conf}"; then
    mpsoc_log "    ${conf} already points at ${desired_root} (serves ${netboot_dir} with prefix '${MPSOC_TFTP_PATH_PREFIX:-<none>}')."
  else
    if mpsoc_confirm "Update ${conf} to serve ${desired_root}?"; then
      if [ -f "${conf}" ]; then
        mpsoc_sudo cp -a "${conf}" "${conf}.mpsoc.bak.$(date +%Y%m%d%H%M%S)" || return 1
      fi
      {
        printf 'TFTP_USERNAME="tftp"\n'
        printf 'TFTP_DIRECTORY="%s"\n' "${desired_root}"
        printf 'TFTP_ADDRESS=":69"\n'
        printf 'TFTP_OPTIONS="--secure --create"\n'
      } | mpsoc_sudo tee "${conf}" >/dev/null || return 1
      mpsoc_log "    Updated ${conf} (previous file backed up)."
    else
      mpsoc_warn "Leaving ${conf} unchanged; ensure your TFTP server serves ${desired_root}."
    fi
  fi

  if command -v systemctl >/dev/null 2>&1; then
    mpsoc_sudo systemctl enable tftpd-hpa >/dev/null 2>&1 || true
    mpsoc_sudo systemctl restart tftpd-hpa || return 1
  fi
  mpsoc_log ">>> TFTP server should serve ${desired_root} on UDP port 69 (files under ${MPSOC_TFTP_PATH_PREFIX:-<root>})."
}

mpsoc_netboot_instructions() {
  mpsoc_select_target "${1:-}" || return 1
  local netboot_dir
  netboot_dir=$(mpsoc_netboot_dir)
  cat <<EOF
>>> Network boot artifacts: ${netboot_dir}
    TFTP/server IP:     ${MPSOC_HOST_TFTP_IP}  (override with MPSOC_HOST_TFTP_IP)
    NFS export:         ${MPSOC_NFS_EXPORT_DIR}
    Board addressing:   router DHCP (U-Boot script runs 'dhcp'; BootROM/U-Boot still comes from QSPI/SD)
    Local SD boot script: ${netboot_dir}/${MPSOC_LOCAL_BOOT_SCR_NAME:-boot-local.scr}
    TFTP + SD root script: ${netboot_dir}/${MPSOC_BOOT_SCR_SD_NAME:-boot-sd.scr}
    NFS root boot script: ${netboot_dir}/${MPSOC_BOOT_SCR_NAME}

Manual U-Boot network boot (interrupt U-Boot with Enter during boot):
    setenv serverip ${MPSOC_HOST_TFTP_IP}
    dhcp
    setenv serverip ${MPSOC_HOST_TFTP_IP}
    tftpboot 0x20000000 ${MPSOC_TFTP_PATH_PREFIX}${MPSOC_BOOT_SCR_NAME}
    source 0x20000000

For a card-free post-U-Boot boot, copy ${MPSOC_BOOT_SCR_NAME} (or
${MPSOC_BOOT_SCR_SD_NAME:-boot-sd.scr} to keep the SD root) onto the boot
partition and power-cycle. The NFS script loads ${MPSOC_BITSTREAM_NAME},
${MPSOC_KERNEL_IMAGE_NAME}, and ${MPSOC_DTB_NAME} from TFTP and mounts
${MPSOC_NFS_EXPORT_DIR} over NFS.
EOF
}

netboot() {
  mpsoc_select_target "${1:-}" || return 1
  local target="${MPSOC_TARGET}"
  mpsoc_netboot_publish "${target}" || return 1
  mpsoc_netboot_instructions "${target}"
}

pxe_server() {
  mpsoc_select_target "${1:-}" || return 1
  local target="${MPSOC_TARGET}"
  mpsoc_log ">>> Setting up router-DHCP TFTP + NFS netboot server for ${target}..."
  mpsoc_netboot_publish "${target}" || return 1
  MPSOC_NFS_AUTO_REFRESH=0 mpsoc_tftp_server_setup "${target}" || return 1
  nfs "${target}" || return 1
  MPSOC_NFS_AUTO_REFRESH=0 mpsoc_netboot_publish "${target}" || return 1
  mpsoc_netboot_instructions "${target}"
}

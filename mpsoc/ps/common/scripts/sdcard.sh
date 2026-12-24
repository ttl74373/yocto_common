mpsoc_sd_flash() {
  local target="" boot_mode="wic" boot_only=0 dev_arg=""
  if [ -n "${1:-}" ] && [ "${1#-}" = "$1" ]; then
    target="$1"
    shift
  fi
  while [ "$#" -gt 0 ]; do
    case "$1" in
      --local|--sd) boot_mode="local" ;;
      --netboot) boot_mode="nfs" ;;
      --netboot-sd) boot_mode="sd" ;;
      --wic|--no-netboot) boot_mode="wic" ;;
      --update-boot) boot_only=1 ;;
      -h|--help)
        cat <<'EOF'
Usage: mpsoc_sd [target] [device] [--local | --netboot | --netboot-sd | --wic] [--update-boot]

Flash the target .wic image to an SD/USB device, or update only its boot script.
  --wic          Use the boot.scr inside the .wic (default, SD-local boot)
  --local, --sd  Install the published local SD boot script (boot-local.scr)
  --netboot      Install the published NFS-root network boot script
  --netboot-sd   Install the published TFTP + SD-root script
  --update-boot  Do not write the .wic; mount the existing card boot partition
                 and update boot.scr only (implies --netboot unless another
                 mode is given)

The device can also be set with MPSOC_SD_DEV=/dev/sdX or entered at the prompt.
EOF
        return 0
        ;;
      -*)
        mpsoc_err "Unknown option: $1"
        return 2
        ;;
      *)
        if [ -n "${dev_arg}" ]; then
          mpsoc_err "Unexpected argument: $1"
          return 2
        fi
        dev_arg="$1"
        ;;
    esac
    shift
  done

  mpsoc_select_target "${target}" || return 1
  if [ "${boot_only}" = "1" ] && [ "${boot_mode}" = "wic" ]; then
    boot_mode="nfs"
  fi

  local wic=""
  if [ "${boot_only}" = "0" ]; then
    wic=$(mpsoc_find_deploy_file "${MPSOC_SD_IMAGE_GLOB}") || return 1
  fi

  local netboot_dir="" boot_script_src="" alt_script_src="" alt_script_name=""
  if [ "${boot_mode}" != "wic" ]; then
    netboot_dir=$(mpsoc_netboot_dir)
    if [ "${boot_mode}" = "nfs" ]; then
      boot_script_src="${netboot_dir}/${MPSOC_BOOT_SCR_NAME}"
      alt_script_src="${netboot_dir}/${MPSOC_BOOT_SCR_SD_NAME:-boot-sd.scr}"
      alt_script_name="${MPSOC_BOOT_SCR_SD_NAME:-boot-sd.scr}"
    elif [ "${boot_mode}" = "sd" ]; then
      boot_script_src="${netboot_dir}/${MPSOC_BOOT_SCR_SD_NAME:-boot-sd.scr}"
      alt_script_src="${netboot_dir}/${MPSOC_BOOT_SCR_NAME}"
      alt_script_name="boot-nfs.scr"
    else
      boot_script_src="${netboot_dir}/${MPSOC_LOCAL_BOOT_SCR_NAME:-boot-local.scr}"
      if [ ! -f "${boot_script_src}" ]; then
        boot_script_src=$(mpsoc_try_find_deploy_file "boot.scr") || true
      fi
    fi
    if [ -z "${boot_script_src}" ] || [ ! -f "${boot_script_src}" ]; then
      mpsoc_err "Boot script not found for mode '${boot_mode}' in ${netboot_dir}"
      mpsoc_err "Run 'mpsoc_netboot ${MPSOC_TARGET}' or 'mpsoc_deploy ${MPSOC_TARGET}' first to publish it."
      return 1
    fi
  fi

  local dev="${MPSOC_SD_DEV:-${dev_arg}}"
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

  if [ "${boot_only}" = "0" ]; then
    mpsoc_log ">>> About to write:"
    mpsoc_log "    Image:  ${wic}"
    mpsoc_log "    Device: ${real_dev}"
    lsblk -o NAME,SIZE,TYPE,RM,TRAN,MODEL "${real_dev}" 2>/dev/null || true
    mpsoc_log "    WARNING: this erases the entire device."
    if ! mpsoc_confirm "Erase ${real_dev} and write the image?"; then
      mpsoc_log "SD card flash cancelled."
      return 1
    fi
  else
    mpsoc_log ">>> About to update the boot script on ${real_dev}:"
    mpsoc_log "    Script: ${boot_script_src}"
    if ! mpsoc_confirm "Update ${MPSOC_BOOT_SCR_NAME} on ${real_dev}?"; then
      mpsoc_log "Boot script update cancelled."
      return 1
    fi
  fi

  local part
  while IFS= read -r part; do
    [ -n "${part}" ] || continue
    [ "${part}" = "${real_dev}" ] && continue
    mpsoc_sudo umount "${part}" 2>/dev/null || true
  done < <(lsblk -ln -o PATH "${real_dev}" 2>/dev/null)

  if [ "${boot_only}" = "0" ]; then
    mpsoc_log ">>> Writing image (this takes several minutes)..."
    date
    time mpsoc_sudo dd if="${wic}" of="${real_dev}" bs=4M status=progress conv=fsync || {
      mpsoc_err "dd failed while writing the SD card."
      return 1
    }
    mpsoc_sudo sync || true
    date
  fi

  if [ "${boot_mode}" != "wic" ]; then
    mpsoc_log ">>> Installing ${boot_mode} boot script (${boot_script_src}) on the card boot partition..."
    mpsoc_sudo partprobe "${real_dev}" >/dev/null 2>&1 || \
      mpsoc_sudo blockdev --rereadpt "${real_dev}" >/dev/null 2>&1 || true
    local tries=0 boot_part=""
    while [ "${tries}" -lt 10 ]; do
      boot_part=$(lsblk -ln -o PATH,LABEL "${real_dev}" 2>/dev/null | awk '$2 == "boot" { print $1; exit }')
      if [ -z "${boot_part}" ]; then
        boot_part=$(lsblk -ln -o PATH,TYPE "${real_dev}" 2>/dev/null | awk '$2 == "part" { print $1; exit }')
      fi
      if [ -n "${boot_part}" ] && [ -b "${boot_part}" ]; then
        break
      fi
      boot_part=""
      sleep 0.5
      tries=$((tries + 1))
    done
    if [ -z "${boot_part}" ]; then
      mpsoc_err "Could not find the card's boot partition to install ${MPSOC_BOOT_SCR_NAME}."
      return 1
    fi
    local boot_mnt
    boot_mnt=$(mktemp -d) || return 1
    if ! mpsoc_sudo mount "${boot_part}" "${boot_mnt}"; then
      rmdir "${boot_mnt}" 2>/dev/null || true
      mpsoc_err "Failed to mount ${boot_part}."
      return 1
    fi
    if ! mpsoc_sudo cp -Lv "${boot_script_src}" "${boot_mnt}/${MPSOC_BOOT_SCR_NAME}"; then
      mpsoc_sudo umount "${boot_mnt}" 2>/dev/null || true
      rmdir "${boot_mnt}" 2>/dev/null || true
      return 1
    fi
    if [ -n "${alt_script_src}" ] && [ -f "${alt_script_src}" ]; then
      mpsoc_sudo cp -Lv "${alt_script_src}" "${boot_mnt}/${alt_script_name}" || true
    fi
    mpsoc_sudo sync || true
    if mpsoc_confirm "Unmount ${boot_part} now?"; then
      mpsoc_sudo umount "${boot_mnt}" || {
        mpsoc_err "Failed to unmount ${boot_part}."
        return 1
      }
      rmdir "${boot_mnt}" 2>/dev/null || true
      mpsoc_log ">>> Installed ${MPSOC_BOOT_SCR_NAME} (${boot_mode} mode) and unmounted the card."
    else
      mpsoc_log "    Boot partition mounted at ${boot_mnt}; unmount it before removing the card."
    fi
  fi

  if [ "${boot_only}" = "0" ]; then
    mpsoc_log ">>> SD card written. Remove it safely and insert it into the board."
  else
    mpsoc_log ">>> Boot script updated on ${real_dev}."
  fi
}

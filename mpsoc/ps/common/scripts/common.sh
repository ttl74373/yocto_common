# Shared helpers for the MPSOC setup/build scripts.
# This file is sourced by setupProj.sh and by the other mpsoc/ps/common scripts.

mpsoc_log() {
  printf '%s\n' "$*"
}

mpsoc_warn() {
  printf 'WARNING: %s\n' "$*" >&2
}

mpsoc_err() {
  printf 'ERROR: %s\n' "$*" >&2
}

# Interactive yes/no prompt. In non-interactive mode, only MPSOC_ASSUME_YES=1
# returns success; otherwise the safe default (no) is used.
mpsoc_confirm() {
  local prompt="${1:-Continue?}"
  if [ "${MPSOC_ASSUME_YES:-0}" = "1" ]; then
    return 0
  fi
  if [ ! -t 0 ]; then
    return 1
  fi
  local answer=""
  read -r -p "${prompt} [y/N] " answer || return 1
  [[ "${answer}" =~ ^[Yy] ]]
}

mpsoc_require_cmd() {
  local cmd="$1"
  if ! command -v "${cmd}" >/dev/null 2>&1; then
    mpsoc_err "Required command '${cmd}' was not found in PATH."
    return 1
  fi
}

mpsoc_sudo() {
  if [ "$(id -u)" = "0" ]; then
    "$@"
  else
    sudo "$@"
  fi
}

mpsoc_ensure_dir() {
  local dir="$1"
  if [ -d "${dir}" ]; then
    return 0
  fi
  if mkdir -p "${dir}" 2>/dev/null; then
    return 0
  fi
  mpsoc_sudo mkdir -p "${dir}"
}

mpsoc_copy_file() {
  local src="$1"
  local dest="$2"
  local dir
  dir=$(dirname "${dest}")
  mpsoc_ensure_dir "${dir}" || return 1
  if [ -d "${dir}" ] && [ -w "${dir}" ]; then
    cp -v "${src}" "${dest}" || return 1
  else
    mpsoc_sudo cp -v "${src}" "${dest}" || return 1
  fi
}

mpsoc_sed_escape() {
  local value="$1"
  value="${value//\\/\\\\}"
  value="${value//&/\\&}"
  value="${value//|/\\|}"
  printf '%s' "${value}"
}

# Replace @MPSOC_*@ placeholders in a template file with current variables.
mpsoc_render_template() {
  local template="$1"
  local output="$2"
  if [ ! -f "${template}" ]; then
    mpsoc_err "Template not found: ${template}"
    return 1
  fi
  local content
  content=$(<"${template}")
  local var value escaped
  for var in MPSOC_MACHINE MPSOC_HOSTNAME MPSOC_XSA_FILE MPSOC_UBOOT_IPADDR \
             MPSOC_UBOOT_SERVERIP MPSOC_UBOOT_BOOTARGS MPSOC_NFS_EXPORT_DIR \
             MPSOC_KERNEL_IMAGE_NAME MPSOC_DTB_NAME MPSOC_BITSTREAM_NAME \
             MPSOC_BITSTREAM_ADDR MPSOC_QSPI_UPDATE_NAME \
             MPSOC_QSPI_ERASE_SIZE MPSOC_QSPI_FLASH_SIZE \
             MPSOC_QSPI_UPDATE_OFFSET MPSOC_TFTP_PATH_PREFIX \
             MPSOC_IMAGE_NAME MPSOC_IMAGE_DESCRIPTION MPSOC_IMAGE_OWNER \
             MPSOC_IMAGE_MODULES MPSOC_IMAGE_PACKAGES; do
    value="${!var:-}"
    escaped=$(mpsoc_sed_escape "${value}")
    content="${content//@${var}@/${escaped}}"
  done
  printf '%s\n' "${content}" >"${output}" || return 1
}

mpsoc_source_xilinx() {
  local required="${1:-0}"
  if [ -n "${MPSOC_XILINX_TOOLS_PATH:-}" ] && [ -f "${MPSOC_XILINX_TOOLS_PATH}" ]; then
    mpsoc_log ">>> Enabling Xilinx tools: ${MPSOC_XILINX_TOOLS_PATH}"
    # shellcheck disable=SC1090
    source "${MPSOC_XILINX_TOOLS_PATH}" || return 1
    return 0
  fi
  if [ "${required}" = "1" ]; then
    mpsoc_err "Xilinx settings file not found: ${MPSOC_XILINX_TOOLS_PATH:-<unset>}"
    mpsoc_err "Install Vivado/Vitis 2024.2 or set MPSOC_XILINX_TOOLS_PATH in the target profile."
    return 1
  fi
  mpsoc_warn "Xilinx settings file not found: ${MPSOC_XILINX_TOOLS_PATH:-<unset>}"
  return 0
}

mpsoc_ensure_repo_tool() {
  export PATH="${HOME}/.bin:${PATH}"
  if type -P repo >/dev/null 2>&1; then
    return 0
  fi
  mpsoc_require_cmd curl || return 1
  mkdir -p "${HOME}/.bin"
  mpsoc_log ">>> Downloading the repo tool into ${HOME}/.bin/repo"
  curl -fsSL https://storage.googleapis.com/git-repo-downloads/repo >"${HOME}/.bin/repo" || {
    mpsoc_err "Failed to download repo tool."
    return 1
  }
  chmod a+rx "${HOME}/.bin/repo"
  hash -r 2>/dev/null || true
  if ! type -P repo >/dev/null 2>&1; then
    mpsoc_err "Failed to make the repo tool available."
    return 1
  fi
}

mpsoc_list_targets() {
  local profile target seen=" "
  for profile in "$(mpsoc_images_dir)"/*/*/profile.sh; do
    [ -f "${profile}" ] || continue
    target=$(basename "$(dirname "${profile}")")
    case "${seen}" in
      *" ${target} "*) continue ;;
    esac
    seen="${seen}${target} "
    printf '%s\n' "${target}"
  done
}

mpsoc_default_target() {
  local profile
  for profile in "$(mpsoc_images_dir)"/*/*/profile.sh; do
    [ -f "${profile}" ] || continue
    if grep -q '^MPSOC_IMPLEMENTED=1' "${profile}"; then
      basename "$(dirname "${profile}")"
      return 0
    fi
  done
  mpsoc_list_targets | head -n 1
}

mpsoc_prompt_target() {
  local targets=() t
  mapfile -t targets < <(mpsoc_list_targets)
  if [ "${#targets[@]}" -eq 0 ]; then
    mpsoc_err "No target profiles found under $(mpsoc_images_dir)"
    return 1
  fi
  mpsoc_log "Available targets:"
  for t in "${targets[@]}"; do
    printf '  %s\n' "${t}"
  done
  local default_target
  default_target=$(mpsoc_default_target)
  local answer=""
  read -r -p "Select target [${default_target}]: " answer || return 1
  answer="${answer:-${default_target}}"
  if [[ ! " ${targets[*]} " =~ " ${answer} " ]]; then
    mpsoc_err "Unknown target '${answer}'. Choices: ${targets[*]}"
    return 1
  fi
  printf '%s\n' "${answer}"
}

mpsoc_load_target() {
  local target="${1:-}"
  if [ -z "${target}" ]; then
    mpsoc_err "No target specified."
    return 1
  fi
  local profile image
  profile=$(mpsoc_target_profile_path "${target}") || {
    mpsoc_err "Target '${target}' not found under $(mpsoc_images_dir)."
    return 1
  }
  image=$(basename "$(dirname "$(dirname "${profile}")")")

  # Clear previous target state, keeping explicit user controls/overrides.
  local _v
  for _v in $(compgen -v MPSOC_ 2>/dev/null || true); do
    case "${_v}" in
      MPSOC_ASSUME_YES|MPSOC_NONINTERACTIVE|MPSOC_VERBOSE|\
      MPSOC_CLEAN_HEADERS|MPSOC_SD_DEV|MPSOC_TAR_BIN|\
      MPSOC_TFTP_DIR|MPSOC_TFTP_PATH_PREFIX|MPSOC_NETBOOT_DIR|MPSOC_NFS_EXPORT_DIR|MPSOC_NFS_EXPORT_SUBNET|\
      MPSOC_NFS_AUTO_REFRESH|MPSOC_BOOT_SCR_SD_NAME|MPSOC_LOCAL_BOOT_SCR_NAME|MPSOC_ROOTFS_ARCHIVE_NAME|\
      MPSOC_BOOTBIN_NAME|MPSOC_BOARD_IP|MPSOC_BOARD_HOST|\
      MPSOC_HOST_TFTP_IP|MPSOC_SERIAL_DEV|MPSOC_BOARD_USER|\
      MPSOC_YOCTO_DIR|MPSOC_XSA_FILE|MPSOC_SDT_DIR|MPSOC_SDT_BOARD_DTS|MPSOC_SDT_REQUIRE_MACHINE|MPSOC_SOC_FAMILY|MPSOC_DMA_BASE|MPSOC_DMA_DEV|\
      MPSOC_AXI_LITE_BASE|MPSOC_AXI_LITE_SIZE|MPSOC_AXI_LITE_REG_COUNT|\
      MPSOC_WEBSERVER_PORT|MPSOC_UBOOT_BOOTARGS|\
      MPSOC_XILINX_TOOLS_PATH|MPSOC_YOCTO_IMAGE_NAME|\
      MPSOC_YOCTO_MANIFEST_URL|MPSOC_YOCTO_MANIFEST_BRANCH|\
      MPSOC_BITSTREAM_NAME|MPSOC_BITSTREAM_ADDR|\
      MPSOC_QSPI_UPDATE_NAME|MPSOC_QSPI_ERASE_SIZE|MPSOC_QSPI_FLASH_SIZE|MPSOC_QSPI_UPDATE_OFFSET|MPSOC_BOOT_MOUNT|\
      MPSOC_RECOVER_STAGE_ONLY|MPSOC_RECOVER_TIMEOUT|MPSOC_QSPI_RECOVER_LOG|MPSOC_MTD_UTILS_DIR|\
      MPSOC_MODULES|MPSOC_MODULES_DIR|MPSOC_PL_MODULES_DIR|MPSOC_PS_MODULES_DIR|\
      MPSOC_IMAGE|MPSOC_IMAGES_DIR|MPSOC_PL_IMAGES_DIR|MPSOC_IMAGE_NAME|MPSOC_IMAGE_TOP|\
      MPSOC_IMAGE_DESCRIPTION|MPSOC_IMAGE_OWNER|MPSOC_IMAGE_MODULES|MPSOC_IMAGE_MODULE_REQUIREMENTS|\
      MPSOC_IMAGE_DT_OVERLAYS|MPSOC_IMAGE_PACKAGES|MPSOC_IMAGE_TEST_COMMANDS|MPSOC_PL_CLOCK_HZ|\
      MPSOC_HOSTNAME)
        ;;
      *)
        unset "${_v}"
        ;;
    esac
  done

  MPSOC_TARGET="${target}"
  MPSOC_IMAGE="${image}"
  # shellcheck disable=SC1090
  source "${profile}" || return 1

  if [ -n "${MPSOC_IMAGE:-}" ]; then
    mpsoc_load_image "${MPSOC_IMAGE}" || return 1
  fi

  if [ "${MPSOC_IMPLEMENTED:-0}" != "1" ]; then
    mpsoc_err "${MPSOC_TARGET_DESCRIPTION:-Target ${target}} is not implemented yet."
    [ -n "${MPSOC_IMPLEMENTATION_NOTE:-}" ] && mpsoc_err "${MPSOC_IMPLEMENTATION_NOTE}"
    return 1
  fi

  local required
  for required in MPSOC_MACHINE MPSOC_YOCTO_DIR MPSOC_YOCTO_MANIFEST_URL \
                  MPSOC_YOCTO_MANIFEST_BRANCH MPSOC_YOCTO_IMAGE_NAME MPSOC_XSA_FILE \
                  MPSOC_SDT_DIR \
                  MPSOC_PL_SCRIPT_DIR MPSOC_BOOT_SCRIPT MPSOC_DTB_NAME \
                  MPSOC_KERNEL_IMAGE_NAME; do
    if [ -z "${!required:-}" ]; then
      mpsoc_err "Profile ${profile} is missing required variable ${required}."
      return 1
    fi
  done

  if [ -n "${MPSOC_TFTP_PATH_PREFIX:-}" ]; then
    MPSOC_TFTP_PATH_PREFIX="${MPSOC_TFTP_PATH_PREFIX#/}"
    case "${MPSOC_TFTP_PATH_PREFIX}" in
      */) ;;
      *) MPSOC_TFTP_PATH_PREFIX="${MPSOC_TFTP_PATH_PREFIX}/" ;;
    esac
  fi

  : "${MPSOC_SD_IMAGE_GLOB:=${MPSOC_YOCTO_IMAGE_NAME}-${MPSOC_MACHINE}*.wic}"
  : "${MPSOC_BOOT_SCR_NAME:=boot.scr}"
  : "${MPSOC_BOOT_SCR_SD_NAME:=boot-sd.scr}"
  : "${MPSOC_LOCAL_BOOT_SCR_NAME:=boot-local.scr}"
  : "${MPSOC_ROOTFS_ARCHIVE_NAME:=rootfs.tar.gz}"
  : "${MPSOC_BOOTBIN_NAME:=boot.bin}"
  : "${MPSOC_BITSTREAM_NAME:=system.bit}"
  : "${MPSOC_BITSTREAM_ADDR:=0x04000000}"
  : "${MPSOC_QSPI_UPDATE_NAME:=qspi_update.bin}"
  : "${MPSOC_QSPI_ERASE_SIZE:=0xd00000}"
  : "${MPSOC_QSPI_FLASH_SIZE:=0x4000000}"
  : "${MPSOC_QSPI_UPDATE_OFFSET:=0x200000}"
  : "${MPSOC_TFTP_DIR:=/var/lib/tftpboot/${MPSOC_TARGET_NAME:-${target}}_yocto}"
  : "${MPSOC_NETBOOT_DIR:=${MPSOC_TFTP_DIR}}"
  : "${MPSOC_NFS_EXPORT_DIR:=/srv/nfs/${MPSOC_TARGET_NAME:-${target}}_rootfs}"
  : "${MPSOC_NFS_AUTO_REFRESH:=1}"
  : "${MPSOC_HOSTNAME:=${MPSOC_MACHINE}}"
  : "${MPSOC_BOARD_IP:=192.168.0.50}"
  : "${MPSOC_BOARD_HOST:=${MPSOC_HOSTNAME}.local}"
  : "${MPSOC_HOST_TFTP_IP:=192.168.0.100}"
  : "${MPSOC_SERIAL_DEV:=/dev/ttyUSB3}"
  : "${MPSOC_BOARD_USER:=root}"
  : "${MPSOC_AXI_LITE_BASE:=0x80020000}"
  : "${MPSOC_AXI_LITE_REG_COUNT:=9}"
  : "${MPSOC_DMA_BASE:=0x80030000}"
  : "${MPSOC_DMA_DEV:=/dev/mpsoc_dma}"
  : "${MPSOC_WEBSERVER_PORT:=8080}"
  : "${MPSOC_UBOOT_IPADDR:=${MPSOC_BOARD_IP}}"
  : "${MPSOC_UBOOT_SERVERIP:=${MPSOC_HOST_TFTP_IP}}"
  : "${MPSOC_UBOOT_BOOTARGS:=root=/dev/mmcblk1p2 rw rootwait console=ttyPS1,115200 earlycon}"
  : "${MPSOC_MODULES:=}"

  mpsoc_load_module_scripts || return 1
}

mpsoc_select_target() {
  local target="${1:-}"
  if [ -z "${target}" ]; then
    mpsoc_err "Missing target argument. Available targets: $(mpsoc_list_targets | tr '\n' ' ')"
    return 2
  fi
  if [ "${MPSOC_TARGET:-}" = "${target}" ] && [ -n "${MPSOC_MACHINE:-}" ]; then
    return 0
  fi
  mpsoc_load_target "${target}"
}

mpsoc_require_target() {
  if [ -z "${MPSOC_TARGET:-}" ] || [ -z "${MPSOC_MACHINE:-}" ]; then
    mpsoc_err "No target loaded. Run a target-taking command (for example build_all <target>) first."
    return 1
  fi
}

mpsoc_require_xsa() {
  mpsoc_require_target || return 1
  if [ ! -f "${MPSOC_XSA_FILE}" ]; then
    mpsoc_err "XSA file not found: ${MPSOC_XSA_FILE}"
    mpsoc_err "Run 'build_pl ${MPSOC_TARGET}' first, or set MPSOC_XSA_FILE to an existing XSA."
    return 1
  fi
}

mpsoc_deploy_dir() {
  printf '%s\n' "${MPSOC_YOCTO_DIR}/build/tmp/deploy/images/${MPSOC_MACHINE}"
}

mpsoc_netboot_dir() {
  printf '%s\n' "${MPSOC_NETBOOT_DIR:-${MPSOC_TFTP_DIR:-/var/lib/tftpboot/${MPSOC_TARGET_NAME:-${MPSOC_TARGET}}_yocto}}"
}

mpsoc_board_addr() {
  if [ -n "${MPSOC_BOARD_HOST:-}" ]; then
    printf '%s\n' "${MPSOC_BOARD_HOST}"
  else
    printf '%s\n' "${MPSOC_BOARD_IP}"
  fi
}

mpsoc_nfs_export_subnet() {
  local server_ip="${MPSOC_HOST_TFTP_IP:-${MPSOC_BOARD_IP}}"
  printf '%s.0/24\n' "${server_ip%.*}"
}

mpsoc_install_dependencies() {
  mpsoc_log ">>> Checking Ubuntu host dependencies for Yocto/Vivado builds..."
  local packages=(
    gawk wget git diffstat unzip texinfo gcc build-essential
    chrpath socat cpio python3 python3-pip python3-pexpect xz-utils
    debianutils iputils-ping python3-git python3-jinja2 libegl1-mesa
    libsdl1.2-dev pylint xterm zstd libssl-dev bc rsync curl
    device-tree-compiler u-boot-tools
  )
  local missing=()
  local pkg
  local pkg_ok
  if command -v dpkg-query >/dev/null 2>&1; then
    for pkg in "${packages[@]}"; do
      pkg_ok=0
      if dpkg-query -W -f='${Status}' "${pkg}" 2>/dev/null | grep -q 'install ok installed'; then
        pkg_ok=1
      else
        case "${pkg}" in
          device-tree-compiler) command -v dtc >/dev/null 2>&1 && pkg_ok=1 ;;
          u-boot-tools) command -v mkimage >/dev/null 2>&1 && pkg_ok=1 ;;
        esac
      fi
      if [ "${pkg_ok}" != "1" ]; then
        missing+=("${pkg}")
      fi
    done
  else
    missing=("${packages[@]}")
  fi

  if [ "${#missing[@]}" -eq 0 ]; then
    mpsoc_log ">>> Host dependencies already installed."
  else
    mpsoc_log ">>> Installing missing host dependencies: ${missing[*]}"
    mpsoc_require_cmd apt-get || return 1
    mpsoc_sudo apt-get update || return 1
    mpsoc_sudo apt-get install -y "${missing[@]}" || return 1
  fi
  mpsoc_ensure_repo_tool || return 1
}

mpsoc_repo_init_sync() {
  mpsoc_select_target "${1:-}" || return 1
  if ! type -P repo >/dev/null 2>&1; then
    mpsoc_err "The 'repo' tool is not installed. Run 'install_yocto' first."
    return 1
  fi
  mpsoc_log ">>> Initializing and syncing Yocto manifest for ${MPSOC_TARGET}..."
  mkdir -p "${MPSOC_YOCTO_DIR}" || return 1
  (
    cd "${MPSOC_YOCTO_DIR}" || exit 1
    if [ ! -d .repo ]; then
      command repo init -u "${MPSOC_YOCTO_MANIFEST_URL}" -b "${MPSOC_YOCTO_MANIFEST_BRANCH}" || exit 1
    fi
    date
    time command repo sync
  ) || {
    mpsoc_err "repo init/sync failed."
    return 1
  }
  mpsoc_log ">>> Yocto manifest synced in ${MPSOC_YOCTO_DIR}"
}

mpsoc_host_tar_needs_legacy() {
  command -v dpkg-query >/dev/null 2>&1 || return 1
  local version
  version=$(dpkg-query -W -f='${Version}' tar 2>/dev/null || true)
  case "${version}" in
    1.34+dfsg-1ubuntu0.1.22.04.[4-9]*|1.34+dfsg-1ubuntu0.1.22.04.[1-9][0-9]*)
      return 0 ;;
    1.35+dfsg-3ubuntu0.[2-9]*|1.35+dfsg-3ubuntu0.[1-9][0-9]*)
      return 0 ;;
  esac
  return 1
}

# Older pseudo (1.9.0 in the rel-v2024.2 Yocto tree) cannot handle the *at()
# syscalls used by newer Ubuntu tar packages. When the host tar is known to be
# incompatible, use a cached legacy tar 1.34 binary for BitBake hosttools.
mpsoc_prepare_host_tar() {
  local legacy_tar="${MPSOC_TAR_BIN:-}"
  local cache_dir="${HOME}/.cache/yocto_common/tar-legacy"
  local cache="${cache_dir}/tar"

  if [ -n "${legacy_tar}" ]; then
    if [ ! -x "${legacy_tar}" ]; then
      mpsoc_err "MPSOC_TAR_BIN is not executable: ${legacy_tar}"
      return 1
    fi
  elif mpsoc_host_tar_needs_legacy; then
    if [ ! -x "${cache}" ]; then
      local tmp
      tmp=$(mktemp -d) || return 1
      mpsoc_log "    Host tar is incompatible with pseudo 1.9.0; fetching legacy tar 1.34..."
      if ! curl -fsSL "https://launchpad.net/ubuntu/+archive/primary/+files/tar_1.34+dfsg-1ubuntu0.1.22.04.3_amd64.deb" -o "${tmp}/tar.deb"; then
        rm -rf "${tmp}"
        mpsoc_warn "Could not download legacy tar; set MPSOC_TAR_BIN to a compatible tar binary."
        return 0
      fi
      if ! dpkg-deb -x "${tmp}/tar.deb" "${tmp}/root"; then
        rm -rf "${tmp}"
        mpsoc_warn "Could not extract legacy tar; set MPSOC_TAR_BIN to a compatible tar binary."
        return 0
      fi
      mkdir -p "${cache_dir}" || { rm -rf "${tmp}"; return 1; }
      cp "${tmp}/root/bin/tar" "${cache}" || { rm -rf "${tmp}"; return 1; }
      chmod 0755 "${cache}" || true
      rm -rf "${tmp}"
    fi
    legacy_tar="${cache}"
  else
    return 0
  fi

  local hosttools="${TMPDIR:-${PWD}/tmp}/hosttools"
  mkdir -p "${hosttools}" || return 1
  ln -sfn "${legacy_tar}" "${hosttools}/tar" || return 1
  export PATH="$(dirname "${legacy_tar}"):${PATH}"
  mpsoc_log "    Using legacy tar for BitBake hosttools: ${legacy_tar}"
}

# Skip regeneration when the machine config and all standard domain DTS files
# already exist and are newer than the SDT system-top.dts input.
mpsoc_machineconf_needs_generate() {
  local build_dir="${MPSOC_YOCTO_DIR}/build"
  local conf_dir="${build_dir}/conf"
  local machine="${MPSOC_MACHINE}"
  [ -f "${MPSOC_SDT_DIR}/system-top.dts" ] || return 0
  [ -f "${conf_dir}/machine/${machine}.conf" ] || return 0
  [ -f "${conf_dir}/dts/${machine}/cortexa53-linux.dts" ] || return 0
  [ -f "${conf_dir}/dts/${machine}/${machine}-cortexa53-fsbl.dts" ] || return 0
  [ -f "${conf_dir}/dts/${machine}/${machine}-microblaze-pmu.dts" ] || return 0
  [ -f "${conf_dir}/multiconfig/${machine}-cortexa53-fsbl.conf" ] || return 0
  [ -f "${conf_dir}/multiconfig/${machine}-microblaze-pmu.conf" ] || return 0
  [ "${MPSOC_SDT_DIR}/system-top.dts" -nt "${conf_dir}/dts/${machine}/cortexa53-linux.dts" ] && return 0
  return 1
}

# Run gen-machineconf parse-sdt inside an already-sourced setupsdk environment
# to generate the machine conf, Linux/FSBL/PMU domain DTS, and multiconfigs.
mpsoc_machineconf_generate() {
  local force="${1:-0}"
  if [ "${force}" != "1" ] && ! mpsoc_machineconf_needs_generate; then
    return 0
  fi
  if [ -z "${MPSOC_SDT_DIR:-}" ] || [ ! -f "${MPSOC_SDT_DIR}/system-top.dts" ]; then
    mpsoc_err "SDT artifacts not found at ${MPSOC_SDT_DIR:-<unset>}; run 'build_pl ${MPSOC_TARGET}' first."
    return 1
  fi
  mpsoc_require_cmd gen-machineconf || {
    mpsoc_err "gen-machineconf not found in PATH; source the Xilinx Yocto setupsdk environment first."
    return 1
  }

  local build_dir="${MPSOC_YOCTO_DIR}/build"
  local conf_dir="${build_dir}/conf"
  local out_dir="${build_dir}/mpsoc-sdt-gen"
  local tmp_local args=()
  tmp_local=$(mktemp) || return 1
  args=(parse-sdt --hw-description "${MPSOC_SDT_DIR}" -c "${conf_dir}" \
        -l "${tmp_local}" --machine-name "${MPSOC_MACHINE}" --output "${out_dir}")
  if [ -n "${MPSOC_SDT_REQUIRE_MACHINE:-}" ]; then
    args+=(--require-machine "${MPSOC_SDT_REQUIRE_MACHINE}")
  fi
  if [ -n "${MPSOC_SOC_FAMILY:-}" ]; then
    args+=(--soc-family "${MPSOC_SOC_FAMILY}")
  fi

  mpsoc_log ">>> Generating SDT machine configuration ${MPSOC_MACHINE} (gen-machineconf parse-sdt)..."
  # Start from a clean output/config state so changed profile values (such as
  # MACHINE) are not masked by gen-machineconf's cached system config.
  rm -rf "${out_dir}"
  if ! gen-machineconf "${args[@]}"; then
    rm -f "${tmp_local}"
    mpsoc_err "gen-machineconf parse-sdt failed."
    return 1
  fi
  rm -f "${tmp_local}"

  local required
  for required in \
    "${conf_dir}/machine/${MPSOC_MACHINE}.conf" \
    "${conf_dir}/dts/${MPSOC_MACHINE}/cortexa53-linux.dts" \
    "${conf_dir}/dts/${MPSOC_MACHINE}/${MPSOC_MACHINE}-cortexa53-fsbl.dts" \
    "${conf_dir}/dts/${MPSOC_MACHINE}/${MPSOC_MACHINE}-microblaze-pmu.dts" \
    "${conf_dir}/multiconfig/${MPSOC_MACHINE}-cortexa53-fsbl.conf" \
    "${conf_dir}/multiconfig/${MPSOC_MACHINE}-microblaze-pmu.conf"; do
    if [ ! -s "${required}" ]; then
      mpsoc_err "gen-machineconf did not produce ${required}"
      return 1
    fi
  done
  mpsoc_log ">>> Generated SDT machine configuration: ${conf_dir}/machine/${MPSOC_MACHINE}.conf"
}

mpsoc_configure_yocto() {
  mpsoc_select_target "${1:-}" || return 1
  mpsoc_source_xilinx 1 || return 1

  local common_template="${DIR_MPSOC}/ps/common/conf/mpsoc-common.conf.in"
  local target_template="$(mpsoc_image_dir "${MPSOC_IMAGE}")/${MPSOC_TARGET}/conf/mpsoc-target.conf.in"
  local layer_dir="${DIR_MPSOC}/ps/common/meta-mpsoc"
  if [ ! -f "${target_template}" ]; then
    mpsoc_err "Target config template not found: ${target_template}"
    return 1
  fi
  if [ ! -f "${MPSOC_YOCTO_DIR}/setupsdk" ]; then
    mpsoc_err "'setupsdk' not found in ${MPSOC_YOCTO_DIR}. Run 'build_yocto_repo ${MPSOC_TARGET}' first."
    return 1
  fi
  mpsoc_sdt_generate 0 || return 1

  mpsoc_log ">>> Configuring Yocto build for ${MPSOC_TARGET} (${MPSOC_MACHINE})..."
  (
    cd "${MPSOC_YOCTO_DIR}" || exit 1
    # shellcheck disable=SC1091
    set --
    source ./setupsdk || exit 1
    [ -f conf/local.conf ] || {
      mpsoc_err "conf/local.conf not found after sourcing setupsdk."
      exit 1
    }
    mpsoc_machineconf_generate 1 || exit 1
    mpsoc_render_template "${common_template}" conf/mpsoc-common.conf || exit 1
    mpsoc_render_template "${target_template}" conf/mpsoc-target.conf || exit 1
    cat conf/mpsoc-common.conf conf/mpsoc-target.conf >conf/mpsoc-local.conf || exit 1

    if ! grep -q '^include conf/mpsoc-local.conf' conf/local.conf; then
      {
        printf '\n# Managed by yocto_common mpsoc scripts\n'
        printf 'include conf/mpsoc-local.conf\n'
      } >>conf/local.conf || exit 1
      mpsoc_log "    Added managed include to conf/local.conf"
    fi

    if [ -d "${layer_dir}" ]; then
      if ! bitbake-layers show-layers 2>/dev/null | grep -q 'meta-mpsoc'; then
        bitbake-layers add-layer "${layer_dir}" || exit 1
        mpsoc_log "    Added layer: ${layer_dir}"
      fi
    else
      mpsoc_warn "Layer directory not found: ${layer_dir}"
    fi
  ) || {
    mpsoc_err "Yocto configuration failed."
    return 1
  }
  mpsoc_log ">>> Yocto build configured."
}

mpsoc_yocto_check_configured() {
  local conf_dir="${MPSOC_YOCTO_DIR}/build/conf"
  if [ ! -f "${conf_dir}/mpsoc-local.conf" ] ||
     ! grep -qs '^include conf/mpsoc-local.conf' "${conf_dir}/local.conf" ||
     ! grep -qs 'meta-mpsoc' "${conf_dir}/bblayers.conf"; then
    mpsoc_err "Yocto is not configured for ${MPSOC_TARGET}. Run 'config_yocto_project ${MPSOC_TARGET}' then 'build_yocto_project ${MPSOC_TARGET}'."
    return 1
  fi
}

mpsoc_build_image() {
  mpsoc_select_target "${1:-}" || return 1
  mpsoc_source_xilinx 1 || return 1
  if [ ! -f "${MPSOC_YOCTO_DIR}/setupsdk" ]; then
    mpsoc_err "'setupsdk' not found in ${MPSOC_YOCTO_DIR}. Run 'build_yocto_repo ${MPSOC_TARGET}' first."
    return 1
  fi
  mpsoc_require_xsa || return 1
  mpsoc_sdt_generate 0 || return 1
  mpsoc_yocto_check_configured || return 1

  mpsoc_log ">>> Building Yocto image ${MPSOC_YOCTO_IMAGE_NAME} for ${MPSOC_MACHINE}..."
  mpsoc_log "    This can take 1.5 to 4 hours on a clean build."
  (
    cd "${MPSOC_YOCTO_DIR}" || exit 1
    # shellcheck disable=SC1091
    set --
    source ./setupsdk || exit 1
    mpsoc_machineconf_generate 0 || exit 1
    if [ "${MPSOC_CLEAN_HEADERS:-0}" = "1" ]; then
      mpsoc_log "    Cleaning linux-libc-headers before build (MPSOC_CLEAN_HEADERS=1)"
      bitbake -c cleanall linux-libc-headers || exit 1
    fi
    mpsoc_prepare_host_tar || exit 1
    date
    time bitbake "${MPSOC_YOCTO_IMAGE_NAME}"
  ) || {
    mpsoc_err "Yocto build failed."
    return 1
  }

  local deploy_dir
  deploy_dir=$(mpsoc_deploy_dir)
  if [ ! -d "${deploy_dir}" ]; then
    mpsoc_err "Build finished but deploy directory does not exist: ${deploy_dir}"
    return 1
  fi
  mpsoc_log ">>> Yocto build complete. Images: ${deploy_dir}"
  # A successful build always updates TFTP/netboot artifacts and refreshes the
  # NFS root when it exists; no confirmation prompt is needed for build output.
  MPSOC_ASSUME_YES=1 mpsoc_netboot_publish "${MPSOC_TARGET}" || return 1
  mpsoc_log ">>> Netboot artifacts published: $(mpsoc_netboot_dir)"
}

mpsoc_build_bootbin() {
  mpsoc_select_target "${1:-}" || return 1
  mpsoc_source_xilinx 1 || return 1
  if [ ! -f "${MPSOC_YOCTO_DIR}/setupsdk" ]; then
    mpsoc_err "'setupsdk' not found in ${MPSOC_YOCTO_DIR}. Run 'build_yocto_repo ${MPSOC_TARGET}' first."
    return 1
  fi
  mpsoc_require_xsa || return 1
  mpsoc_sdt_generate 0 || return 1

  mpsoc_log ">>> Building QSPI boot firmware (BOOT.bin) for ${MPSOC_MACHINE}..."
  (
    cd "${MPSOC_YOCTO_DIR}" || exit 1
    # shellcheck disable=SC1091
    set --
    source ./setupsdk || exit 1
    mpsoc_machineconf_generate 0 || exit 1
    mpsoc_prepare_host_tar || exit 1
    date
    time bitbake xilinx-bootbin
  ) || {
    mpsoc_err "BOOT.bin build failed."
    return 1
  }

  local bootbin
  bootbin=$(mpsoc_try_find_deploy_file "boot.bin") || {
    mpsoc_err "BOOT.bin was not produced in $(mpsoc_deploy_dir)"
    return 1
  }
  mpsoc_log ">>> QSPI boot firmware ready: ${bootbin}"
}

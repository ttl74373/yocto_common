mpsoc_install_dependencies() {
  mpsoc_log ">>> Installing Ubuntu host dependencies for Yocto/Vivado builds..."
  mpsoc_require_cmd apt-get || return 1
  local packages=(
    gawk wget git diffstat unzip texinfo gcc build-essential
    chrpath socat cpio python3 python3-pip python3-pexpect xz-utils
    debianutils iputils-ping python3-git python3-jinja2 libegl1-mesa
    libsdl1.2-dev pylint xterm zstd libssl-dev bc rsync curl
    device-tree-compiler u-boot-tools
  )
  mpsoc_sudo apt-get update || return 1
  mpsoc_sudo apt-get install -y "${packages[@]}" || return 1
  mpsoc_ensure_repo_tool || return 1
}

mpsoc_repo_init_sync() {
  mpsoc_select_target "${1:-}" || return 1
  mpsoc_require_cmd repo || {
    mpsoc_err "The 'repo' tool is not installed. Run 'mpsoc_install_dependencies' first."
    return 1
  }
  mpsoc_log ">>> Initializing and syncing Yocto manifest for ${MPSOC_TARGET}..."
  mkdir -p "${MPSOC_YOCTO_DIR}" || return 1
  (
    cd "${MPSOC_YOCTO_DIR}" || exit 1
    if [ ! -d .repo ]; then
      repo init -u "${MPSOC_YOCTO_MANIFEST_URL}" -b "${MPSOC_YOCTO_MANIFEST_BRANCH}" || exit 1
    fi
    date
    time repo sync
  ) || {
    mpsoc_err "repo init/sync failed."
    return 1
  }
  mpsoc_log ">>> Yocto manifest synced in ${MPSOC_YOCTO_DIR}"
}

mpsoc_configure_yocto() {
  mpsoc_select_target "${1:-}" || return 1
  mpsoc_source_xilinx 1 || return 1
  mpsoc_require_xsa || return 1

  local common_template="${DIR_MPSOC}/ps/common/conf/mpsoc-common.conf.in"
  local target_template="${DIR_MPSOC}/ps/${MPSOC_TARGET}/conf/mpsoc-target.conf.in"
  local layer_dir="${DIR_MPSOC}/ps/common/meta-mpsoc"
  if [ ! -f "${target_template}" ]; then
    mpsoc_err "Target config template not found: ${target_template}"
    return 1
  fi
  if [ ! -f "${MPSOC_YOCTO_DIR}/setupsdk" ]; then
    mpsoc_err "'setupsdk' not found in ${MPSOC_YOCTO_DIR}. Run 'mpsoc_repo_init_sync ${MPSOC_TARGET}' first."
    return 1
  fi

  mpsoc_log ">>> Configuring Yocto build for ${MPSOC_TARGET} (${MPSOC_MACHINE})..."
  (
    cd "${MPSOC_YOCTO_DIR}" || exit 1
    # shellcheck disable=SC1091
    source ./setupsdk || exit 1
    [ -f conf/local.conf ] || {
      mpsoc_err "conf/local.conf not found after sourcing setupsdk."
      exit 1
    }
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

mpsoc_build_image() {
  mpsoc_select_target "${1:-}" || return 1
  mpsoc_source_xilinx 1 || return 1
  if [ ! -f "${MPSOC_YOCTO_DIR}/setupsdk" ]; then
    mpsoc_err "'setupsdk' not found in ${MPSOC_YOCTO_DIR}. Run repo sync first."
    return 1
  fi

  mpsoc_log ">>> Building Yocto image ${MPSOC_IMAGE_NAME} for ${MPSOC_MACHINE}..."
  mpsoc_log "    This can take 1.5 to 4 hours on a clean build."
  (
    cd "${MPSOC_YOCTO_DIR}" || exit 1
    # shellcheck disable=SC1091
    source ./setupsdk || exit 1
    if [ "${MPSOC_CLEAN_HEADERS:-0}" = "1" ]; then
      mpsoc_log "    Cleaning linux-libc-headers before build (MPSOC_CLEAN_HEADERS=1)"
      bitbake -c cleanall linux-libc-headers || exit 1
    fi
    date
    time bitbake "${MPSOC_IMAGE_NAME}"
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
}

mpsoc_build_yocto() {
  mpsoc_select_target "${1:-}" || return 1
  mpsoc_configure_yocto "${MPSOC_TARGET}" || return 1
  mpsoc_build_image "${MPSOC_TARGET}" || return 1
}

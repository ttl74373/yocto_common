mpsoc_pl_build() {
  mpsoc_select_target "${1:-}" || return 1
  mpsoc_source_xilinx 1 || return 1
  mpsoc_require_cmd tclsh || return 1
  if [ ! -d "${MPSOC_PL_SCRIPT_DIR}" ]; then
    mpsoc_err "PL script directory not found: ${MPSOC_PL_SCRIPT_DIR}"
    return 1
  fi

  mpsoc_log ">>> Building PL for ${MPSOC_TARGET_DESCRIPTION:-${MPSOC_TARGET}}..."
  mpsoc_log "    Scripts: ${MPSOC_PL_SCRIPT_DIR}"
  mpsoc_log "    XSA output: ${MPSOC_XSA_FILE}"
  (
    cd "${MPSOC_PL_SCRIPT_DIR}" || exit 1
    export DIR_YOCTO_COMMON DIR_MPSOC MPSOC_XSA_FILE MPSOC_MODULES \
      MPSOC_PL_MODULES_DIR MPSOC_PS_MODULES_DIR MPSOC_CONTRACTS_DIR \
      MPSOC_SYSTEM MPSOC_SYSTEMS_DIR MPSOC_AXI_LITE_BASE MPSOC_AXI_LITE_SIZE
    date
    time tclsh build_targets.tcl
  ) || {
    mpsoc_err "PL build failed."
    return 1
  }

  if [ ! -f "${MPSOC_XSA_FILE}" ]; then
    mpsoc_err "PL build finished but XSA was not created at ${MPSOC_XSA_FILE}"
    return 1
  fi
  mpsoc_log ">>> PL build complete: ${MPSOC_XSA_FILE}"
}

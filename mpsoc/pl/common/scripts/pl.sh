# Print sdtgen output without XSCT's own CLI deprecation banner. The Yocto
# build uses the SDT workflow; sdtgen is only invoked here to convert the
# target XSA into the System Device Tree artifacts that Yocto consumes.
mpsoc_sdt_print_log() {
  local log="$1"
  [ -f "${log}" ] || return 0
  sed -e '/^Warning: XSCT is deprecated/d' \
      -e '/^We recommend using the new Python command-line tool/d' \
      -e '/^- Run "vitis /d' \
      "${log}"
}

mpsoc_sdt_generate() {
  local force="${1:-0}"
  if [ -z "${MPSOC_XSA_FILE:-}" ]; then
    mpsoc_err "MPSOC_XSA_FILE is not set; cannot generate System Device Tree artifacts."
    return 1
  fi
  if [ ! -f "${MPSOC_XSA_FILE}" ]; then
    mpsoc_err "XSA file not found: ${MPSOC_XSA_FILE}"
    return 1
  fi
  if [ -z "${MPSOC_SDT_DIR:-}" ]; then
    mpsoc_err "MPSOC_SDT_DIR must be set in the target profile."
    return 1
  fi

  if [ "${force}" != "1" ] &&
     [ -f "${MPSOC_SDT_DIR}/system-top.dts" ] &&
     [ "${MPSOC_SDT_DIR}/system-top.dts" -nt "${MPSOC_XSA_FILE}" ]; then
    return 0
  fi

  mpsoc_require_cmd xsct || {
    mpsoc_err "xsct not found in PATH; source Xilinx Vitis/Vivado settings first."
    return 1
  }
  mpsoc_require_cmd sed || return 1

  local tmpdir tcl log board
  tmpdir=$(mktemp -d) || return 1
  tcl="${tmpdir}/generate_sdt.tcl"
  log="${tmpdir}/generate_sdt.log"
  board="${MPSOC_SDT_BOARD_DTS:-}"

  cat >"${tcl}" <<'TCL'
set xsa $::env(MPSOC_SDT_XSA)
set outdir $::env(MPSOC_SDT_OUT)
set board $::env(MPSOC_SDT_BOARD_DTS)
set params [list -xsa $xsa -dir $outdir]
if {$board ne ""} {
    lappend params -board_dts $board
}
sdtgen set_dt_param {*}$params
sdtgen generate_sdt
exit
TCL

  mpsoc_log ">>> Generating System Device Tree artifacts from $(basename "${MPSOC_XSA_FILE}")..."
  rm -rf "${MPSOC_SDT_DIR}"
  mkdir -p "${MPSOC_SDT_DIR}" || {
    rm -rf "${tmpdir}"
    return 1
  }
  if ! MPSOC_SDT_XSA="${MPSOC_XSA_FILE}" \
       MPSOC_SDT_OUT="${MPSOC_SDT_DIR}" \
       MPSOC_SDT_BOARD_DTS="${board}" \
       xsct "${tcl}" >"${log}" 2>&1; then
    mpsoc_sdt_print_log "${log}" >&2
    rm -rf "${tmpdir}"
    mpsoc_err "sdtgen failed while generating System Device Tree artifacts."
    return 1
  fi
  mpsoc_sdt_print_log "${log}"
  rm -rf "${tmpdir}"

  local required
  for required in system-top.dts pl.dtsi pcw.dtsi psu_init.c psu_init.h; do
    if [ ! -s "${MPSOC_SDT_DIR}/${required}" ]; then
      mpsoc_err "SDT generation did not produce ${MPSOC_SDT_DIR}/${required}"
      return 1
    fi
  done

  # Keep the pl-bus node name used by the module overlay and recovery helpers.
  if grep -q 'amba_pl: pl-bus {' "${MPSOC_SDT_DIR}/pl.dtsi"; then
    :
  elif grep -q 'amba_pl: amba_pl {' "${MPSOC_SDT_DIR}/pl.dtsi"; then
    sed -i '0,/amba_pl: amba_pl {/s//amba_pl: pl-bus {/' "${MPSOC_SDT_DIR}/pl.dtsi" || return 1
  else
    mpsoc_err "Unexpected pl.dtsi layout: missing amba_pl node."
    return 1
  fi

  mpsoc_log ">>> System Device Tree artifacts: ${MPSOC_SDT_DIR}"
}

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
    export DIR_YOCTO_COMMON DIR_MPSOC MPSOC_XSA_FILE MPSOC_MODULES MPSOC_PL_MODULES_DIR MPSOC_PS_MODULES_DIR MPSOC_IMAGE MPSOC_IMAGES_DIR MPSOC_PL_IMAGES_DIR MPSOC_IMAGE_TOP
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
  mpsoc_sdt_generate 1 || return 1
}

# Product-level test, validation, CI, and system build commands.

mpsoc_module_test_run() {
  local module="${1:-}"
  if [ -z "${module}" ]; then
    mpsoc_err "Usage: module_test <module>"
    return 2
  fi
  local module_dir
  module_dir=$(mpsoc_module_dir "${module}")
  if [ ! -d "${module_dir}" ]; then
    mpsoc_err "Module '${module}' not found at ${module_dir}"
    return 1
  fi

  local base="${MPSOC_AXI_LITE_BASE:-0x80020000}"
  local size="${MPSOC_AXI_LITE_SIZE:-0x10000}"
  local clock="${MPSOC_PL_CLOCK_HZ:-99999000}"
  mpsoc_log ">>> Validating module metadata: ${module}"
  python3 "${DIR_MPSOC}/ps/common/scripts/module_meta.py" validate "${module}" \
    --base "${base}" --size "${size}" --clock-hz "${clock}" || return 1

  if [ -x "${module_dir}/sim/run_ghdl.sh" ]; then
    if command -v ghdl >/dev/null 2>&1; then
      mpsoc_log ">>> Running RTL unit simulation: ${module}"
      (cd "${module_dir}/sim" && ./run_ghdl.sh) || return 1
    else
      mpsoc_warn "ghdl not found; skipping RTL simulation for ${module}"
    fi
  fi

  local py_test
  for py_test in "${module_dir}"/sw/tests/test_*.py; do
    [ -f "${py_test}" ] || continue
    mpsoc_log ">>> Running module SW test: ${py_test}"
    python3 "${py_test}" --simulate || return 1
  done

  local out_dir cpp_lib
  out_dir=$(mktemp -d) || return 1
  for cpp_lib in "${module_dir}"/sw/cpp/*.cpp; do
    [ -f "${cpp_lib}" ] || continue
    mpsoc_log ">>> Compiling module library: ${cpp_lib}"
    g++ -std=c++17 -O2 -Wall -Wextra -I "${module_dir}/sw/cpp/include" -c "${cpp_lib}" -o "${out_dir}/$(basename "${cpp_lib}" .cpp).o" || {
      rm -rf "${out_dir}"
      return 1
    }
  done
  local cpp_src
  for cpp_src in "${module_dir}"/sw/apps/*.cpp; do
    [ -f "${cpp_src}" ] || continue
    mpsoc_log ">>> Compiling module app: ${cpp_src}"
    g++ -std=c++17 -O2 -Wall -Wextra -I "${module_dir}/sw/cpp/include" \
      "${cpp_src}" "${module_dir}"/sw/cpp/*.cpp -o "${out_dir}/$(basename "${cpp_src}" .cpp)" || {
      rm -rf "${out_dir}"
      return 1
    }
  done
  rm -rf "${out_dir}"
  mpsoc_log ">>> PASS: module ${module}"
}

mpsoc_validate_run() {
  local target="${1:-${MPSOC_TARGET:-}}"
  if [ -n "${target}" ]; then
    mpsoc_select_target "${target}" || return 1
  fi
  local base="${MPSOC_AXI_LITE_BASE:-0x80020000}"
  local size="${MPSOC_AXI_LITE_SIZE:-0x10000}"
  local clock="${MPSOC_PL_CLOCK_HZ:-99999000}"
  mpsoc_log ">>> Validating module metadata and contracts..."
  python3 "${DIR_MPSOC}/ps/common/scripts/module_meta.py" validate \
    --base "${base}" --size "${size}" --clock-hz "${clock}" || return 1

  if [ -n "${MPSOC_SYSTEM:-}" ]; then
    mpsoc_log ">>> Validating system composition: ${MPSOC_SYSTEM}"
    mpsoc_validate_system "${MPSOC_SYSTEM}" || return 1
  fi

  mpsoc_log ">>> Checking for board-specific leakage in modules/systems..."
  local leaked
  leaked=$(grep -RInE 'kr260|k26-smk|zcu102|genesyszuev5' \
    "${DIR_MPSOC}/modules" "${DIR_MPSOC}/systems" \
    --include='*.vhd' --include='*.v' --include='*.cpp' --include='*.c' \
    --include='*.py' --include='*.sh' --include='*.tcl' --include='*.json' \
    --include='*.conf' --include='*.dtso' 2>/dev/null || true)
  if [ -n "${leaked}" ]; then
    printf '%s\n' "${leaked}" >&2
    mpsoc_err "Board-specific names found in modules/systems sources."
    return 1
  fi
  mpsoc_log ">>> PASS: validation"
}

mpsoc_system_build_run() {
  local system="${1:-}"
  local target="${2:-}"
  if [ -z "${system}" ]; then
    mpsoc_err "Usage: system_build <system> [target]"
    return 2
  fi
  if [ -z "${target}" ]; then
    target=$(mpsoc_default_target)
  fi
  MPSOC_SYSTEM="${system}"
  export MPSOC_SYSTEM
  unset MPSOC_MODULES
  mpsoc_load_system "${system}" || return 1
  mpsoc_validate_system "${system}" || return 1
  mpsoc_build_all_run "${target}"
}

mpsoc_system_test_run() {
  local system="${1:-}"
  local target="${2:-}"
  if [ -z "${system}" ]; then
    mpsoc_err "Usage: system_test <system> [target]"
    return 2
  fi
  if [ -z "${target}" ]; then
    target=$(mpsoc_default_target)
  fi
  MPSOC_SYSTEM="${system}"
  export MPSOC_SYSTEM
  unset MPSOC_MODULES
  mpsoc_select_target "${target}" || return 1
  mpsoc_validate_system "${MPSOC_SYSTEM}" || return 1
  local cmd
  for cmd in ${MPSOC_SYSTEM_TEST_COMMANDS:-}; do
    if ! declare -F "${cmd}" >/dev/null 2>&1; then
      mpsoc_err "System ${system} references unknown test command: ${cmd}"
      return 1
    fi
    mpsoc_log ">>> System test: ${cmd} (${MPSOC_SYSTEM} on ${MPSOC_TARGET})"
    "${cmd}" "${MPSOC_TARGET}" || return 1
  done
  mpsoc_log ">>> PASS: system ${system}"
}

mpsoc_ci_run() {
  local target="${1:-}"
  if [ -z "${target}" ]; then
    target=$(mpsoc_default_target)
  fi
  mpsoc_log ">>> Running host-side CI checks (target: ${target})"
  mpsoc_select_target "${target}" || return 1

  local build_cmd
  for build_cmd in build_all build_pl build_ps install_yocto build_yocto_repo \
                   config_yocto_project build_yocto_project create_bootbin \
                   deploy_buildartifacts build_yocto_env build_yocto_shell \
                   build_yocto_layers build_yocto_recipes; do
    if ! declare -F "${build_cmd}" >/dev/null 2>&1; then
      mpsoc_err "CI: missing documented build command: ${build_cmd}"
      return 1
    fi
  done

  bash -n "${DIR_YOCTO_COMMON}/setupProj.sh" \
    "${DIR_MPSOC}"/ps/common/scripts/*.sh \
    "${DIR_MPSOC}"/modules/*/scripts/*.sh \
    "${DIR_MPSOC}"/modules/*/sim/run_ghdl.sh || return 1

  python3 -m unittest discover -s "${DIR_MPSOC}/ps/python/tests" -v || return 1

  local module sys_cpp out_dir
  out_dir=$(mktemp -d) || return 1
  local cpp_includes=() cpp_libs=() inc lib module_dir
  for module in $(mpsoc_list_modules); do
    module_dir=$(mpsoc_module_dir "${module}")
    [ -d "${module_dir}/sw/cpp/include" ] && cpp_includes+=("-I${module_dir}/sw/cpp/include")
    for lib in "${module_dir}"/sw/cpp/*.cpp; do
      [ -f "${lib}" ] && cpp_libs+=("${lib}")
    done
  done
  for module in $(mpsoc_list_modules); do
    mpsoc_module_test_run "${module}" || { rm -rf "${out_dir}"; return 1; }
  done
  for sys_cpp in "${DIR_MPSOC}"/systems/*/sw/app/*.cpp; do
    [ -f "${sys_cpp}" ] || continue
    mpsoc_log ">>> Compiling system app: ${sys_cpp}"
    g++ -std=c++17 -O2 -Wall -Wextra "${cpp_includes[@]}" "${sys_cpp}" "${cpp_libs[@]}" -o "${out_dir}/$(basename "${sys_cpp}" .cpp)" || {
      rm -rf "${out_dir}"
      return 1
    }
  done
  rm -rf "${out_dir}"

  mpsoc_validate_run "${target}" || return 1
  mpsoc_log ">>> PASS: host CI checks complete"
}

# Product-level test, validation, CI, and system build commands.

mpsoc_module_test_run() {
  local module="${1:-}"
  if [ -z "${module}" ]; then
    mpsoc_err "Usage: module_test <module>"
    return 2
  fi
  local pl_dir ps_dir contract_dir
  pl_dir=$(mpsoc_pl_module_dir "${module}")
  ps_dir=$(mpsoc_ps_module_dir "${module}")
  contract_dir=$(mpsoc_contract_dir "${module}")
  if [ ! -d "${pl_dir}" ] && [ ! -d "${ps_dir}" ] && [ ! -d "${contract_dir}" ]; then
    mpsoc_err "Module '${module}' not found (${pl_dir}, ${ps_dir}, ${contract_dir})"
    return 1
  fi

  local base="${MPSOC_AXI_LITE_BASE:-0x80020000}"
  local size="${MPSOC_AXI_LITE_SIZE:-0x10000}"
  local clock="${MPSOC_PL_CLOCK_HZ:-99999000}"
  if [ -f "${contract_dir}/module.json" ]; then
    mpsoc_log ">>> Validating module metadata: ${module}"
    python3 "${DIR_MPSOC}/ps/common/scripts/module_meta.py" validate "${module}" \
      --base "${base}" --size "${size}" --clock-hz "${clock}" || return 1
  else
    mpsoc_log ">>> No contract for ${module}; checking available PS/PL sources"
  fi

  if [ -x "${pl_dir}/sim/run_ghdl.sh" ]; then
    if command -v ghdl >/dev/null 2>&1; then
      mpsoc_log ">>> Running RTL unit simulation: ${module}"
      (cd "${pl_dir}/sim" && ./run_ghdl.sh) || return 1
    else
      mpsoc_warn "ghdl not found; skipping RTL simulation for ${module}"
    fi
  fi

  local py_test
  for py_test in "${ps_dir}"/sw/tests/test_*.py; do
    [ -f "${py_test}" ] || continue
    mpsoc_log ">>> Running module SW test: ${py_test}"
    python3 "${py_test}" --simulate || return 1
  done

  local common_ps_dir cpp_includes=()
  common_ps_dir=$(mpsoc_common_ps_dir)
  local out_dir cpp_lib
  out_dir=$(mktemp -d) || return 1
  if [ -f "${contract_dir}/module.json" ]; then
    mkdir -p "${out_dir}/include"
    python3 "${DIR_MPSOC}/ps/common/scripts/module_meta.py" render-cpp "${module}" \
      --output "${out_dir}/include/${module}_contract.hpp" >/dev/null || {
      rm -rf "${out_dir}"
      return 1
    }
    cpp_includes+=("-I${out_dir}/include")
  fi
  [ -d "${ps_dir}/sw/cpp/include" ] && cpp_includes+=("-I${ps_dir}/sw/cpp/include")
  [ -d "${common_ps_dir}/cpp/include" ] && cpp_includes+=("-I${common_ps_dir}/cpp/include")
  [ -d "${common_ps_dir}/apps/include" ] && cpp_includes+=("-I${common_ps_dir}/apps/include")

  for cpp_lib in "${common_ps_dir}"/cpp/*.cpp; do
    [ -f "${cpp_lib}" ] || continue
    mpsoc_log ">>> Compiling common module library: ${cpp_lib}"
    g++ -std=c++17 -O2 -Wall -Wextra "${cpp_includes[@]}" -c "${cpp_lib}" \
      -o "${out_dir}/common_$(basename "${cpp_lib}" .cpp).o" || {
      rm -rf "${out_dir}"
      return 1
    }
  done
  for cpp_lib in "${ps_dir}"/sw/cpp/*.cpp; do
    [ -f "${cpp_lib}" ] || continue
    mpsoc_log ">>> Compiling module library: ${cpp_lib}"
    g++ -std=c++17 -O2 -Wall -Wextra "${cpp_includes[@]}" -c "${cpp_lib}" -o "${out_dir}/$(basename "${cpp_lib}" .cpp).o" || {
      rm -rf "${out_dir}"
      return 1
    }
  done
  local common_sources=() lib
  for lib in "${common_ps_dir}"/cpp/*.cpp "${common_ps_dir}"/apps/*.cpp; do
    [ -f "${lib}" ] && common_sources+=("${lib}")
  done
  local module_sources=()
  for lib in "${ps_dir}"/sw/cpp/*.cpp; do
    [ -f "${lib}" ] && module_sources+=("${lib}")
  done
  local cpp_src
  for cpp_src in "${ps_dir}"/sw/apps/*.cpp; do
    [ -f "${cpp_src}" ] || continue
    mpsoc_log ">>> Compiling module app: ${cpp_src}"
    g++ -std=c++17 -O2 -Wall -Wextra "${cpp_includes[@]}" \
      "${cpp_src}" "${module_sources[@]}" "${common_sources[@]}" \
      -o "${out_dir}/$(basename "${cpp_src}" .cpp)" || {
      rm -rf "${out_dir}"
      return 1
    }
  done
  rm -rf "${out_dir}"
  mpsoc_log ">>> PASS: module ${module}"
}

mpsoc_validate_run() {
  local target="${1:-}"
  if [ -z "${target}" ]; then
    mpsoc_err "Usage: validate <target>"
    return 2
  fi
  mpsoc_select_target "${target}" || return 1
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
    "$(mpsoc_pl_modules_dir)" "$(mpsoc_ps_modules_dir)" \
    "$(mpsoc_contracts_dir)" "${DIR_MPSOC}/systems" \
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
  if [ -z "${system}" ] || [ -z "${target}" ]; then
    mpsoc_err "Usage: system_build <system> <target>"
    return 2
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
  if [ -z "${system}" ] || [ -z "${target}" ]; then
    mpsoc_err "Usage: system_test <system> <target>"
    return 2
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
    mpsoc_err "Usage: ci <target>"
    return 2
  fi
  mpsoc_log ">>> Running host-side CI checks (target: ${target})"
  mpsoc_select_target "${target}" || return 1

  local build_cmd
  for build_cmd in build_all build_pl build_ps install_yocto build_yocto_repo \
                   config_yocto_project build_yocto_project create_bootbin \
                   deploy_buildartifacts; do
    if ! declare -F "${build_cmd}" >/dev/null 2>&1; then
      mpsoc_err "CI: missing documented build command: ${build_cmd}"
      return 1
    fi
  done

  bash -n "${DIR_YOCTO_COMMON}/setupProj.sh" \
    "${DIR_MPSOC}"/ps/common/scripts/*.sh \
    "${DIR_MPSOC}"/ps/modules/*/scripts/*.sh \
    "${DIR_MPSOC}"/pl/modules/*/sim/run_ghdl.sh || return 1

  python3 -m unittest discover -s "${DIR_MPSOC}/ps/modules/webserver/tests" -v || return 1

  local module sys_cpp out_dir common_ps_dir
  out_dir=$(mktemp -d) || return 1
  local cpp_includes=() cpp_libs=() inc lib module_dir
  common_ps_dir=$(mpsoc_common_ps_dir)
  mkdir -p "${out_dir}/include"
  for module in $(mpsoc_list_contract_modules); do
    python3 "${DIR_MPSOC}/ps/common/scripts/module_meta.py" render-cpp "${module}" \
      --output "${out_dir}/include/${module}_contract.hpp" >/dev/null || {
      rm -rf "${out_dir}"
      return 1
    }
  done
  cpp_includes+=("-I${out_dir}/include")
  [ -d "${common_ps_dir}/cpp/include" ] && cpp_includes+=("-I${common_ps_dir}/cpp/include")
  [ -d "${common_ps_dir}/apps/include" ] && cpp_includes+=("-I${common_ps_dir}/apps/include")
  for lib in "${common_ps_dir}"/cpp/*.cpp "${common_ps_dir}"/apps/*.cpp; do
    [ -f "${lib}" ] && cpp_libs+=("${lib}")
  done
  for module in $(mpsoc_list_modules); do
    module_dir=$(mpsoc_ps_module_dir "${module}")
    [ -d "${module_dir}/sw/cpp/include" ] && cpp_includes+=("-I${module_dir}/sw/cpp/include")
    for lib in "${module_dir}"/sw/cpp/*.cpp; do
      [ -f "${lib}" ] && cpp_libs+=("${lib}")
    done
  done
  for module in $(mpsoc_list_contract_modules); do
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

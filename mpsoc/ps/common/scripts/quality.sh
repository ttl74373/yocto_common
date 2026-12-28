# Product-level test, validation, CI, and image build commands.

mpsoc_module_test_run() {
  local module="${1:-}"
  if [ -z "${module}" ]; then
    mpsoc_err "Usage: module_test <module>"
    return 2
  fi
  local pl_dir ps_dir
  pl_dir=$(mpsoc_pl_module_dir "${module}")
  ps_dir=$(mpsoc_ps_module_dir "${module}")
  if [ ! -d "${pl_dir}" ] && [ ! -d "${ps_dir}" ]; then
    mpsoc_err "Module '${module}' not found at ${pl_dir} or ${ps_dir}"
    return 1
  fi

  local base="${MPSOC_AXI_LITE_BASE:-0x80020000}"
  local size="${MPSOC_AXI_LITE_SIZE:-0x10000}"
  local clock="${MPSOC_PL_CLOCK_HZ:-99999000}"
  if [ -f "${ps_dir}/module.json" ]; then
    mpsoc_log ">>> Validating module metadata: ${module}"
    python3 "${DIR_MPSOC}/ps/common/scripts/module_meta.py" validate "${module}" \
      --base "${base}" --size "${size}" --clock-hz "${clock}" || return 1
  else
    mpsoc_log ">>> Module ${module} has no register contract; skipping metadata validation"
  fi

  if [ -d "${pl_dir}" ] && [ -x "${pl_dir}/sim/run_ghdl.sh" ]; then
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

  local out_dir cpp_lib
  out_dir=$(mktemp -d) || return 1
  for cpp_lib in "${ps_dir}"/sw/cpp/*.cpp; do
    [ -f "${cpp_lib}" ] || continue
    mpsoc_log ">>> Compiling module library: ${cpp_lib}"
    g++ -std=c++17 -O2 -Wall -Wextra -I "${ps_dir}/sw/cpp/include" -c "${cpp_lib}" -o "${out_dir}/$(basename "${cpp_lib}" .cpp).o" || {
      rm -rf "${out_dir}"
      return 1
    }
  done
  local cpp_src
  for cpp_src in "${ps_dir}"/sw/apps/*.cpp; do
    [ -f "${cpp_src}" ] || continue
    mpsoc_log ">>> Compiling module app: ${cpp_src}"
    g++ -std=c++17 -O2 -Wall -Wextra -I "${ps_dir}/sw/cpp/include" \
      "${cpp_src}" "${ps_dir}"/sw/cpp/*.cpp -o "${out_dir}/$(basename "${cpp_src}" .cpp)" || {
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

  if [ -n "${MPSOC_IMAGE:-}" ]; then
    mpsoc_log ">>> Validating image composition: ${MPSOC_IMAGE}"
    mpsoc_validate_image "${MPSOC_IMAGE}" || return 1
  fi

  mpsoc_log ">>> Checking for board-specific leakage in modules..."
  local leaked
  leaked=$(grep -RInE 'kr260|k26-smk|zcu102|genesyszuev5' \
    "$(mpsoc_pl_modules_dir)" "$(mpsoc_ps_modules_dir)" "$(mpsoc_images_dir)"/*/sw \
    --include='*.vhd' --include='*.v' --include='*.cpp' --include='*.c' \
    --include='*.py' --include='*.sh' --include='*.tcl' --include='*.json' \
    --include='*.conf' --include='*.dtso' 2>/dev/null || true)
  if [ -n "${leaked}" ]; then
    printf '%s\n' "${leaked}" >&2
    mpsoc_err "Board-specific names found in module/image sources."
    return 1
  fi
  mpsoc_log ">>> PASS: validation"
}

mpsoc_image_build_run() {
  local image="${1:-}"
  local target="${2:-}"
  if [ -z "${image}" ] || [ -z "${target}" ]; then
    mpsoc_err "Usage: image_build <image> <target>"
    return 2
  fi
  MPSOC_IMAGE="${image}"
  export MPSOC_IMAGE
  unset MPSOC_MODULES
  mpsoc_load_image "${image}" || return 1
  mpsoc_validate_image "${image}" || return 1
  mpsoc_build_all_run "${target}"
}

image_test() {
  local image="${1:-}"
  local target="${2:-}"
  if [ -z "${image}" ] || [ -z "${target}" ]; then
    mpsoc_err "Usage: image_test <image> <target>"
    return 2
  fi
  MPSOC_IMAGE="${image}"
  export MPSOC_IMAGE
  unset MPSOC_MODULES
  mpsoc_select_target "${target}" || return 1
  mpsoc_validate_image "${MPSOC_IMAGE}" || return 1
  mpsoc_require_cmd ssh || return 1
  local board_addr commands=() raw_cmds cmd
  board_addr=$(mpsoc_board_addr)
  IFS=';' read -r -a raw_cmds <<< "${MPSOC_IMAGE_TEST_COMMANDS:-}"
  for cmd in "${raw_cmds[@]}"; do
    # trim surrounding whitespace
    cmd="${cmd#"${cmd%%[![:space:]]*}"}"
    cmd="${cmd%"${cmd##*[![:space:]]}"}"
    [ -n "${cmd}" ] || continue
    commands+=("${cmd}")
  done
  if [ "${#commands[@]}" -eq 0 ]; then
    mpsoc_err "Image ${image} defines no MPSOC_IMAGE_TEST_COMMANDS"
    return 1
  fi
  for cmd in "${commands[@]}"; do
    mpsoc_log ">>> Image test: ${cmd} (${MPSOC_IMAGE} on ${MPSOC_TARGET})"
    ssh "${MPSOC_BOARD_USER}@${board_addr}" "${cmd}" || return 1
  done
  mpsoc_log ">>> PASS: image ${image}"
}

ci() {
  local target="${1:-}"
  if [ -z "${target}" ]; then
    mpsoc_err "Usage: ci <target>"
    return 2
  fi
  mpsoc_log ">>> Running host-side CI checks (target: ${target})"
  mpsoc_select_target "${target}" || return 1

  local build_cmd
  for build_cmd in build_all build_pl build_ps install_host_deps sync_yocto_repo \
                   configure_yocto_build build_yocto_image build_bootbin \
                   publish_boot_artifacts; do
    if ! declare -F "${build_cmd}" >/dev/null 2>&1; then
      mpsoc_err "CI: missing documented build command: ${build_cmd}"
      return 1
    fi
  done

  bash -n "${DIR_YOCTO_COMMON}/setupProj.sh" \
    "${DIR_MPSOC}"/ps/common/scripts/*.sh \
    "${DIR_MPSOC}"/ps/modules/*/scripts/*.sh \
    "${DIR_MPSOC}"/pl/modules/*/sim/run_ghdl.sh \
    "${DIR_MPSOC}"/pl/images/*/*/scripts/*.sh || return 1

  python3 -m unittest discover -s "${DIR_MPSOC}/ps/python/tests" -v || return 1

  local module sys_cpp out_dir
  out_dir=$(mktemp -d) || return 1
  local cpp_includes=() cpp_libs=() inc lib module_dir
  for module in $(mpsoc_list_modules); do
    module_dir=$(mpsoc_ps_module_dir "${module}")
    [ -d "${module_dir}/sw/cpp/include" ] && cpp_includes+=("-I${module_dir}/sw/cpp/include")
    for lib in "${module_dir}"/sw/cpp/*.cpp; do
      [ -f "${lib}" ] && cpp_libs+=("${lib}")
    done
  done
  for module in $(mpsoc_list_modules); do
    mpsoc_module_test_run "${module}" || { rm -rf "${out_dir}"; return 1; }
  done
  for sys_cpp in "${DIR_MPSOC}"/ps/images/*/sw/app/*.cpp; do
    [ -f "${sys_cpp}" ] || continue
    mpsoc_log ">>> Compiling image app: ${sys_cpp}"
    g++ -std=c++17 -O2 -Wall -Wextra "${cpp_includes[@]}" "${sys_cpp}" "${cpp_libs[@]}" -o "${out_dir}/$(basename "${sys_cpp}" .cpp)" || {
      rm -rf "${out_dir}"
      return 1
    }
  done
  rm -rf "${out_dir}"

  mpsoc_validate_run "${target}" || return 1
  mpsoc_log ">>> PASS: host CI checks complete"
}

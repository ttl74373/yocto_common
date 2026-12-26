# Module discovery helpers for the MPSOC scripts.
#
# Modules are split across the PL and PS trees with the module name as the
# shared key:
#   mpsoc/pl/modules/<name>/README.md
#   mpsoc/pl/modules/<name>/<name>.dtso     module device-tree overlay (PL<->PS)
#   mpsoc/pl/modules/<name>/rtl/...         PL RTL
#   mpsoc/pl/modules/<name>/sim/...         GHDL testbench and runner
#   mpsoc/ps/modules/<name>/README.md
#   mpsoc/ps/modules/<name>/module.json     register/interface descriptor
#   mpsoc/ps/modules/<name>/sw/...          unit SW: app/demo, register helpers, unit tests
#   mpsoc/ps/modules/<name>/scripts/...     host helper scripts (sourced when enabled)
#
# Images compose modules via mpsoc/ps/images/<name>/image.conf; targets select
# an image with MPSOC_IMAGE. MPSOC_MODULES still explicitly enables modules.

mpsoc_pl_modules_dir() {
  printf '%s\n' "${MPSOC_PL_MODULES_DIR:-${DIR_MPSOC}/pl/modules}"
}

mpsoc_ps_modules_dir() {
  printf '%s\n' "${MPSOC_PS_MODULES_DIR:-${DIR_MPSOC}/ps/modules}"
}

# Backward-compatible alias for callers that only need the PS module root.
mpsoc_modules_dir() {
  mpsoc_ps_modules_dir
}

mpsoc_pl_module_dir() {
  local name="${1:?module name required}"
  printf '%s\n' "$(mpsoc_pl_modules_dir)/${name}"
}

mpsoc_ps_module_dir() {
  local name="${1:?module name required}"
  printf '%s\n' "$(mpsoc_ps_modules_dir)/${name}"
}

mpsoc_module_dir() {
  local name="${1:?module name required}"
  printf '%s\n' "$(mpsoc_ps_module_dir "${name}")"
}

mpsoc_module_enabled() {
  local name="${1:?module name required}"
  local module
  for module in ${MPSOC_MODULES:-}; do
    [ "${module}" = "${name}" ] && return 0
  done
  return 1
}

mpsoc_list_modules() {
  local dir dirs=() name seen=" "
  dirs+=("$(mpsoc_pl_modules_dir)")
  dirs+=("$(mpsoc_ps_modules_dir)")
  for dir in "${dirs[@]}"; do
    [ -d "${dir}" ] || continue
    for name in "${dir}"/*; do
      [ -d "${name}" ] || continue
      name=$(basename "${name}")
      case "${seen}" in
        *" ${name} "*) continue ;;
      esac
      seen="${seen}${name} "
      printf '%s\n' "${name}"
    done
  done
}

mpsoc_load_module_scripts() {
  local module script
  for module in ${MPSOC_MODULES:-}; do
    for script in "$(mpsoc_ps_module_dir "${module}")"/scripts/*.sh; do
      [ -f "${script}" ] || continue
      # shellcheck disable=SC1090
      source "${script}" || {
        mpsoc_err "Failed to load module script: ${script}"
        return 1
      }
    done
  done
}

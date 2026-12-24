# Module discovery helpers for the MPSOC scripts.
#
# Module layout convention:
#   mpsoc/modules/<name>/README.md
#   mpsoc/modules/<name>/<name>.dtso       module device-tree overlay (PL<->PS)
#   mpsoc/modules/<name>/rtl/...           PL RTL
#   mpsoc/modules/<name>/sim/...           GHDL testbench and runner
#   mpsoc/modules/<name>/sw/...            unit SW: app/demo, register helpers, unit tests
#   mpsoc/modules/<name>/scripts/...       host helper scripts (sourced when enabled)
#
# Systems compose modules via mpsoc/systems/<name>/system.conf; targets select
# a system with MPSOC_SYSTEM. MPSOC_MODULES still explicitly enables modules.

mpsoc_modules_dir() {
  printf '%s\n' "${MPSOC_MODULES_DIR:-${DIR_MPSOC}/modules}"
}

mpsoc_module_dir() {
  local name="${1:?module name required}"
  printf '%s\n' "$(mpsoc_modules_dir)/${name}"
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
  local dir name
  dir=$(mpsoc_modules_dir)
  for dir in "${dir}"/*; do
    [ -d "${dir}" ] || continue
    name=$(basename "${dir}")
    printf '%s\n' "${name}"
  done
}

mpsoc_load_module_scripts() {
  local module script
  for module in ${MPSOC_MODULES:-}; do
    for script in "$(mpsoc_module_dir "${module}")"/scripts/*.sh; do
      [ -f "${script}" ] || continue
      # shellcheck disable=SC1090
      source "${script}" || {
        mpsoc_err "Failed to load module script: ${script}"
        return 1
      }
    done
  done
}

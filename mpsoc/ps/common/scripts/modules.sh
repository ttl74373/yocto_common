# Module discovery helpers for the MPSOC scripts.
#
# Module layout convention:
#   mpsoc/modules/<name>/README.md
#   mpsoc/modules/<name>/pl/src/...        PL RTL
#   mpsoc/modules/<name>/pl/dts/...        device-tree overlays
#   mpsoc/modules/<name>/pl/sim/...        GHDL testbench and runner
#   mpsoc/modules/<name>/ps/app/...        userspace app sources
#   mpsoc/modules/<name>/ps/python/...     module Python helpers/tests
#   mpsoc/modules/<name>/ps/scripts/...    host helper scripts (sourced when enabled)
#
# Targets enable modules explicitly via MPSOC_MODULES in their profile.

mpsoc_modules_dir() {
  printf '%s\n' "${MPSOC_MODULES_DIR:-${DIR_MPSOC}/modules}"
}

mpsoc_module_dir() {
  local name="${1:?module name required}"
  printf '%s\n' "$(mpsoc_modules_dir)/${name}"
}

mpsoc_module_pl_dir() {
  local name="${1:?module name required}"
  printf '%s\n' "$(mpsoc_module_dir "${name}")/pl"
}

mpsoc_module_ps_dir() {
  local name="${1:?module name required}"
  printf '%s\n' "$(mpsoc_module_dir "${name}")/ps"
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
    for script in "$(mpsoc_module_ps_dir "${module}")"/scripts/*.sh; do
      [ -f "${script}" ] || continue
      # shellcheck disable=SC1090
      source "${script}" || {
        mpsoc_err "Failed to load module script: ${script}"
        return 1
      }
    done
  done
}

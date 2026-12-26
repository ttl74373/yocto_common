# Module discovery helpers for the MPSOC scripts.
#
# Modules are split consistently with the rest of the repo:
#   mpsoc/pl/modules/<name>/...          PL side: rtl/, sim/, constraints/
#   mpsoc/ps/modules/<name>/...          PS side: sw/, scripts/, services/drivers
#   mpsoc/contracts/<name>/module.json   shared register/interface contract
#   mpsoc/contracts/<name>/<name>.dtso   generated device-tree overlay
#
# A module name is the shared key across these directories. Only create the
# side(s) a module needs (PL-only, PS-only, or PL+PS).
#
# Systems compose modules via mpsoc/systems/<name>/system.conf; targets select
# a system with MPSOC_SYSTEM. MPSOC_MODULES still explicitly enables modules.

mpsoc_pl_modules_dir() {
  printf '%s\n' "${MPSOC_PL_MODULES_DIR:-${DIR_MPSOC}/pl/modules}"
}

mpsoc_ps_modules_dir() {
  printf '%s\n' "${MPSOC_PS_MODULES_DIR:-${DIR_MPSOC}/ps/modules}"
}

mpsoc_contracts_dir() {
  printf '%s\n' "${MPSOC_CONTRACTS_DIR:-${DIR_MPSOC}/contracts}"
}

mpsoc_common_ps_dir() {
  printf '%s\n' "$(mpsoc_ps_modules_dir)/common"
}

# Backward-compatible alias for the old single modules directory.
mpsoc_modules_dir() {
  printf '%s\n' "${MPSOC_MODULES_DIR:-$(mpsoc_ps_modules_dir)}"
}

mpsoc_pl_module_dir() {
  local name="${1:?module name required}"
  printf '%s\n' "$(mpsoc_pl_modules_dir)/${name}"
}

mpsoc_ps_module_dir() {
  local name="${1:?module name required}"
  printf '%s\n' "$(mpsoc_ps_modules_dir)/${name}"
}

mpsoc_contract_dir() {
  local name="${1:?module name required}"
  printf '%s\n' "$(mpsoc_contracts_dir)/${name}"
}

mpsoc_module_dir() {
  local name="${1:?module name required}"
  local ps_dir pl_dir
  ps_dir=$(mpsoc_ps_module_dir "${name}")
  pl_dir=$(mpsoc_pl_module_dir "${name}")
  if [ -d "${ps_dir}" ]; then
    printf '%s\n' "${ps_dir}"
  elif [ -d "${pl_dir}" ]; then
    printf '%s\n' "${pl_dir}"
  else
    printf '%s\n' "${ps_dir}"
  fi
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
  local dir name seen=" "
  local dirs=()
  dirs+=("$(mpsoc_contracts_dir)")
  dirs+=("$(mpsoc_pl_modules_dir)")
  dirs+=("$(mpsoc_ps_modules_dir)")
  for dir in "${dirs[@]}"; do
    [ -d "${dir}" ] || continue
    for name in "${dir}"/*; do
      [ -d "${name}" ] || continue
      name=$(basename "${name}")
      [ "${name}" = "common" ] && continue
      case "${seen}" in
        *" ${name} "*) continue ;;
      esac
      seen="${seen}${name} "
      printf '%s\n' "${name}"
    done
  done
}

mpsoc_list_contract_modules() {
  local dir name
  dir=$(mpsoc_contracts_dir)
  [ -d "${dir}" ] || return 0
  for name in "${dir}"/*; do
    [ -f "${name}/module.json" ] || continue
    basename "${name}"
  done
}

mpsoc_load_module_scripts() {
  local module script
  for script in "$(mpsoc_common_ps_dir)"/scripts/*.sh; do
    [ -f "${script}" ] || continue
    # shellcheck disable=SC1090
    source "${script}" || {
      mpsoc_err "Failed to load common module script: ${script}"
      return 1
    }
  done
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

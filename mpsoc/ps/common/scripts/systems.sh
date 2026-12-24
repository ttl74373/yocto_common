# System discovery helpers for the MPSOC scripts.
#
# Systems compose modules into an integration product:
#   mpsoc/systems/<name>/system.conf
#   mpsoc/systems/<name>/README.md
#   mpsoc/systems/<name>/sw/app/...        integration apps/services
#   mpsoc/systems/<name>/sw/tests/...      system tests
#   mpsoc/systems/<name>/rtl/...           optional top-level PL wiring
#   mpsoc/systems/<name>/dt/...            optional system DT composition
#   mpsoc/systems/<name>/scripts/...       optional host scripts
#
# Targets select a system via MPSOC_SYSTEM in their profile.

mpsoc_systems_dir() {
  printf '%s\n' "${MPSOC_SYSTEMS_DIR:-${DIR_MPSOC}/systems}"
}

mpsoc_system_dir() {
  local name="${1:?system name required}"
  printf '%s\n' "$(mpsoc_systems_dir)/${name}"
}

mpsoc_list_systems() {
  local dir name
  dir=$(mpsoc_systems_dir)
  for dir in "${dir}"/*; do
    [ -d "${dir}" ] || continue
    [ -f "${dir}/system.conf" ] || continue
    name=$(basename "${dir}")
    printf '%s\n' "${name}"
  done
}

mpsoc_load_system() {
  local name="${1:-${MPSOC_SYSTEM:-}}"
  if [ -z "${name}" ]; then
    return 0
  fi
  local conf
  conf="$(mpsoc_system_dir "${name}")/system.conf"
  if [ ! -f "${conf}" ]; then
    mpsoc_err "System '${name}' not found (missing ${conf})."
    return 1
  fi
  MPSOC_SYSTEM="${name}"
  # shellcheck disable=SC1090
  source "${conf}" || return 1
  : "${MPSOC_MODULES:=${MPSOC_SYSTEM_MODULES:-}}"
  export MPSOC_SYSTEM MPSOC_SYSTEMS_DIR
}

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

mpsoc_validate_system() {
  local name="${1:-${MPSOC_SYSTEM:-}}"
  if [ -z "${name}" ]; then
    mpsoc_err "No system specified (set MPSOC_SYSTEM or pass a system name)."
    return 1
  fi
  local sys_dir conf
  sys_dir=$(mpsoc_system_dir "${name}")
  conf="${sys_dir}/system.conf"
  if [ ! -f "${conf}" ]; then
    mpsoc_err "Missing system config: ${conf}"
    return 1
  fi
  if [ ! -f "${sys_dir}/README.md" ]; then
    mpsoc_err "Missing system README: ${sys_dir}/README.md"
    return 1
  fi
  if [ -z "${MPSOC_SYSTEM_OWNER:-}" ]; then
    mpsoc_err "System ${name} must define MPSOC_SYSTEM_OWNER"
    return 1
  fi
  local module overlay mod file req contract_dir
  for module in ${MPSOC_SYSTEM_MODULES:-}; do
    contract_dir=$(mpsoc_contract_dir "${module}")
    if [ ! -d "$(mpsoc_pl_module_dir "${module}")" ] && \
       [ ! -d "$(mpsoc_ps_module_dir "${module}")" ]; then
      mpsoc_err "System ${name} references module '${module}' with no pl/ or ps/ sources"
      return 1
    fi
    if [ ! -f "${contract_dir}/module.json" ]; then
      mpsoc_err "System ${name} module '${module}' is missing ${contract_dir}/module.json"
      return 1
    fi
    if [ ! -f "${contract_dir}/${module}.dtso" ]; then
      mpsoc_err "System ${name} module '${module}' is missing ${contract_dir}/${module}.dtso"
      return 1
    fi
  done
  for overlay in ${MPSOC_SYSTEM_DT_OVERLAYS:-}; do
    mod="${overlay%%/*}"
    file="${overlay#*/}"
    if [ "${mod}" = "${overlay}" ]; then
      mpsoc_err "Invalid overlay entry '${overlay}' (expected <module>/<file>.dtso)"
      return 1
    fi
    if [ ! -f "$(mpsoc_contract_dir "${mod}")/${file}" ]; then
      mpsoc_err "System ${name} overlay missing: $(mpsoc_contract_dir "${mod}")/${file}"
      return 1
    fi
  done
  for req in ${MPSOC_SYSTEM_MODULE_REQUIREMENTS:-}; do
    if ! python3 - "${req}" "${DIR_MPSOC:-${PWD}/mpsoc}" "${MPSOC_CONTRACTS_DIR:-}" <<'PY'
import json
import re
import sys
from pathlib import Path

req = sys.argv[1]
mpsoc_dir = Path(sys.argv[2])
contracts_dir = Path(sys.argv[3]) if sys.argv[3] else mpsoc_dir / "contracts"
m = re.match(r"^([A-Za-z0-9_]+)(>=|==|<=|>|<)?(.*)$", req)
if not m:
    raise SystemExit(f"invalid module requirement: {req}")
name, op, wanted = m.group(1), m.group(2), m.group(3)
meta_path = contracts_dir / name / "module.json"
if not meta_path.is_file():
    raise SystemExit(f"requirement references missing module: {name}")
version = json.loads(meta_path.read_text()).get("version", "0")
def parse(v):
    return tuple(int(x) for x in re.findall(r"\d+", v)) or (0,)
if op and parse(version)[:len(parse(wanted))] != parse(wanted) and not (
    (op == ">=" and parse(version) >= parse(wanted))
    or (op == ">" and parse(version) > parse(wanted))
    or (op == "<=" and parse(version) <= parse(wanted))
    or (op == "<" and parse(version) < parse(wanted))
    or (op == "==" and parse(version) == parse(wanted))
):
    raise SystemExit(f"{name} version {version} does not satisfy {req}")
PY
    then
      mpsoc_err "System ${name} module requirement failed: ${req}"
      return 1
    fi
  done
  return 0
}

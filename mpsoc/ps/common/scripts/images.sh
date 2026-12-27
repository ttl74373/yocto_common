# Image discovery helpers for the MPSOC scripts.
#
# Images are target-agnostic composition products with target-specific wrapper
# directories (mirroring the PL side):
#   mpsoc/ps/images/<image>/image.conf
#   mpsoc/ps/images/<image>/README.md
#   mpsoc/ps/images/<image>/sw/app/...        integration apps/services
#   mpsoc/ps/images/<image>/sw/tests/...      image tests
#   mpsoc/ps/images/<image>/<target>/profile.sh
#   mpsoc/ps/images/<image>/<target>/conf/... target Yocto fragments
#   mpsoc/ps/images/<image>/<target>/boot/... target boot scripts
#
# PL target wrappers live under:
#   mpsoc/pl/images/<image>/<target>/scripts/syn_par.tcl
#   mpsoc/pl/images/<image>/<target>/src/<image>_<target>.vhd
#
# Targets select an image via MPSOC_IMAGE in their target wrapper/profile.

mpsoc_images_dir() {
  printf '%s\n' "${MPSOC_IMAGES_DIR:-${DIR_MPSOC}/ps/images}"
}

mpsoc_pl_images_dir() {
  printf '%s\n' "${MPSOC_PL_IMAGES_DIR:-${DIR_MPSOC}/pl/images}"
}

mpsoc_image_dir() {
  local name="${1:?image name required}"
  printf '%s\n' "$(mpsoc_images_dir)/${name}"
}

mpsoc_pl_image_dir() {
  local name="${1:?image name required}"
  printf '%s\n' "$(mpsoc_pl_images_dir)/${name}"
}

mpsoc_list_images() {
  local dir name
  dir=$(mpsoc_images_dir)
  [ -d "${dir}" ] || return 0
  for name in "${dir}"/*; do
    [ -d "${name}" ] || continue
    [ -f "${name}/image.conf" ] || continue
    basename "${name}"
  done
}

mpsoc_target_profile_path() {
  local target="${1:?target name required}"
  local image="${MPSOC_IMAGE:-}"
  local matches=() profile
  if [ -n "${image}" ]; then
    local candidate
    candidate="$(mpsoc_image_dir "${image}")/${target}/profile.sh"
    [ -f "${candidate}" ] || return 1
    printf '%s\n' "${candidate}"
    return 0
  fi
  for profile in "$(mpsoc_images_dir)"/*/"${target}"/profile.sh; do
    [ -f "${profile}" ] || continue
    matches+=("${profile}")
  done
  if [ "${#matches[@]}" -eq 0 ]; then
    return 1
  fi
  if [ "${#matches[@]}" -gt 1 ]; then
    mpsoc_err "Target '${target}' matches multiple images; set MPSOC_IMAGE."
    return 2
  fi
  printf '%s\n' "${matches[0]}"
}

mpsoc_load_image() {
  local name="${1:-${MPSOC_IMAGE:-}}"
  if [ -z "${name}" ]; then
    return 0
  fi
  local conf
  conf="$(mpsoc_image_dir "${name}")/image.conf"
  if [ ! -f "${conf}" ]; then
    mpsoc_err "Image '${name}' not found (missing ${conf})."
    return 1
  fi
  MPSOC_IMAGE="${name}"
  # shellcheck disable=SC1090
  source "${conf}" || return 1
  : "${MPSOC_MODULES:=${MPSOC_IMAGE_MODULES:-}}"
  export MPSOC_IMAGE MPSOC_IMAGES_DIR MPSOC_PL_IMAGES_DIR
}

mpsoc_validate_image() {
  local name="${1:-${MPSOC_IMAGE:-}}"
  if [ -z "${name}" ]; then
    mpsoc_err "No image specified (set MPSOC_IMAGE or pass an image name)."
    return 1
  fi
  local image_dir conf pl_image_dir
  image_dir=$(mpsoc_image_dir "${name}")
  conf="${image_dir}/image.conf"
  if [ ! -f "${conf}" ]; then
    mpsoc_err "Missing image config: ${conf}"
    return 1
  fi
  if [ ! -f "${image_dir}/README.md" ]; then
    mpsoc_err "Missing image README: ${image_dir}/README.md"
    return 1
  fi
  if [ -z "${MPSOC_IMAGE_OWNER:-}" ]; then
    mpsoc_err "Image ${name} must define MPSOC_IMAGE_OWNER"
    return 1
  fi
  local image_top
  image_top="${MPSOC_IMAGE_TOP:-${name}}"
  local top_dir
  top_dir=$(mpsoc_pl_module_dir "${image_top}")
  if [ ! -f "${top_dir}/rtl/${image_top}.vhd" ]; then
    mpsoc_err "Image ${name} PL top module missing: ${top_dir}/rtl/${image_top}.vhd"
    return 1
  fi
  pl_image_dir=$(mpsoc_pl_image_dir "${name}")
  if [ ! -d "${pl_image_dir}" ]; then
    mpsoc_err "Image ${name} missing PL image directory: ${pl_image_dir}"
    return 1
  fi
  local module overlay mod file req module_pl_dir module_ps_dir
  for module in ${MPSOC_IMAGE_MODULES:-}; do
    module_pl_dir=$(mpsoc_pl_module_dir "${module}")
    module_ps_dir=$(mpsoc_ps_module_dir "${module}")
    if [ ! -d "${module_pl_dir}" ] || [ ! -d "${module_ps_dir}" ]; then
      mpsoc_err "Image ${name} references missing module '${module}' (${module_pl_dir}, ${module_ps_dir})"
      return 1
    fi
    if [ ! -f "${module_ps_dir}/module.json" ]; then
      mpsoc_err "Image ${name} module '${module}' is missing module.json in ${module_ps_dir}"
      return 1
    fi
    if [ ! -f "${module_pl_dir}/${module}.dtso" ]; then
      mpsoc_err "Image ${name} module '${module}' is missing ${module}.dtso in ${module_pl_dir}"
      return 1
    fi
  done
  for overlay in ${MPSOC_IMAGE_DT_OVERLAYS:-}; do
    mod="${overlay%%/*}"
    file="${overlay#*/}"
    if [ "${mod}" = "${overlay}" ]; then
      mpsoc_err "Invalid overlay entry '${overlay}' (expected <module>/<file>.dtso)"
      return 1
    fi
    if [ ! -f "$(mpsoc_pl_module_dir "${mod}")/${file}" ]; then
      mpsoc_err "Image ${name} overlay missing: $(mpsoc_pl_module_dir "${mod}")/${file}"
      return 1
    fi
  done
  for req in ${MPSOC_IMAGE_MODULE_REQUIREMENTS:-}; do
    if ! python3 - "${req}" "${DIR_MPSOC:-${PWD}/mpsoc}" "${MPSOC_PS_MODULES_DIR:-}" <<'PY'
import json
import re
import sys
from pathlib import Path

req = sys.argv[1]
mpsoc_dir = Path(sys.argv[2])
ps_modules_dir = Path(sys.argv[3]) if sys.argv[3] else mpsoc_dir / "ps" / "modules"
m = re.match(r"^([A-Za-z0-9_]+)(>=|==|<=|>|<)?(.*)$", req)
if not m:
    raise SystemExit(f"invalid module requirement: {req}")
name, op, wanted = m.group(1), m.group(2), m.group(3)
meta_path = ps_modules_dir / name / "module.json"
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
      mpsoc_err "Image ${name} module requirement failed: ${req}"
      return 1
    fi
  done
  return 0
}

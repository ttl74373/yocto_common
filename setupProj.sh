#!/usr/bin/env bash
# Entrypoint for the yocto_common MPSOC build scripts.
# Usage:
#   source setupProj.sh
#   build_all kr260

if [ -z "${BASH_VERSION:-}" ]; then
  echo "ERROR: source setupProj.sh from bash." >&2
  return 1 2>/dev/null || exit 1
fi

_MPSOC_SCRIPT_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
export DIR_YOCTO_COMMON="${DIR_YOCTO_COMMON:-${_MPSOC_SCRIPT_ROOT}}"
export DIR_MPSOC="${DIR_MPSOC:-${DIR_YOCTO_COMMON}/mpsoc}"
export PATH="${HOME}/.bin:${PATH}"

_MPSOC_VIVADO_SETTINGS="${MPSOC_XILINX_TOOLS_PATH:-/opt/Xilinx/Vivado/2024.2/settings64.sh}"
if [ -f "${_MPSOC_VIVADO_SETTINGS}" ]; then
  # shellcheck disable=SC1090
  source "${_MPSOC_VIVADO_SETTINGS}" || true
elif [ -d /opt/Xilinx/Vivado/2024.2/bin ]; then
  export XILINX_VIVADO="${XILINX_VIVADO:-/opt/Xilinx/Vivado/2024.2}"
  export PATH="${XILINX_VIVADO}/bin:${PATH}"
fi
unset _MPSOC_VIVADO_SETTINGS

_MPSOC_COMMON_LIB="${DIR_MPSOC}/ps/common/scripts"
for _mpsoc_lib in common.sh modules.sh images.sh quality.sh yocto.sh deploy.sh sdcard.sh qspi.sh boot.sh main.sh; do
  # shellcheck disable=SC1090
  source "${_MPSOC_COMMON_LIB}/${_mpsoc_lib}" || {
    echo "ERROR: failed to load ${_MPSOC_COMMON_LIB}/${_mpsoc_lib}" >&2
    return 1 2>/dev/null || exit 1
  }
done
unset _mpsoc_lib _MPSOC_COMMON_LIB

_MPSOC_PL_COMMON_LIB="${DIR_MPSOC}/pl/common/scripts"
# shellcheck disable=SC1090
source "${_MPSOC_PL_COMMON_LIB}/pl.sh" || {
  echo "ERROR: failed to load ${_MPSOC_PL_COMMON_LIB}/pl.sh" >&2
  return 1 2>/dev/null || exit 1
}
unset _MPSOC_PL_COMMON_LIB

# Force the next command to reload the selected target profile so fresh
# script/profile updates are not masked by stale shell state.
unset MPSOC_TARGET MPSOC_MACHINE

if [ "${BASH_SOURCE[0]}" = "$0" ]; then
  echo "This script is meant to be sourced: source setupProj.sh"
  echo "Then run: help"
  if [ "$#" -gt 0 ]; then
    help
  fi
  exit 0
fi

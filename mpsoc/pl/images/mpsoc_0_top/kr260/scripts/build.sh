#!/usr/bin/env bash
set -euo pipefail
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
export DIR_YOCTO_COMMON="${DIR_YOCTO_COMMON:-$(cd "${SCRIPT_DIR}/../../../../../.." && pwd)}"
export DIR_MPSOC="${DIR_MPSOC:-${DIR_YOCTO_COMMON}/mpsoc}"
cd "${SCRIPT_DIR}"
exec tclsh build_targets.tcl "$@"

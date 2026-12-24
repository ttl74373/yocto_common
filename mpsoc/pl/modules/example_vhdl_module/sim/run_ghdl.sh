#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
MODULE_DIR="$(cd "${SCRIPT_DIR}/.." && pwd)"
RTL="${MODULE_DIR}/src/example_vhdl_module.vhd"
TB="${SCRIPT_DIR}/tb_example_vhdl_module.vhd"
WAVE=0

if [ "${1:-}" = "--wave" ]; then
    WAVE=1
elif [ -n "${1:-}" ]; then
    echo "Usage: $0 [--wave]" >&2
    exit 2
fi

if ! command -v ghdl >/dev/null 2>&1; then
    echo "ERROR: ghdl not found in PATH; install ghdl to run the simulation." >&2
    exit 1
fi

if [ ! -f "${RTL}" ]; then
    echo "ERROR: RTL not found: ${RTL}" >&2
    exit 1
fi
if [ ! -f "${TB}" ]; then
    echo "ERROR: testbench not found: ${TB}" >&2
    exit 1
fi

WORK_DIR="$(mktemp -d)"
cleanup() {
    rm -rf "${WORK_DIR}"
}
trap cleanup EXIT

cd "${WORK_DIR}"
ghdl -a --std=08 --workdir=. "${RTL}"
ghdl -a --std=08 --workdir=. "${TB}"
ghdl -e --std=08 --workdir=. tb_example_vhdl_module

if [ "${WAVE}" = "1" ]; then
    VCD="${SCRIPT_DIR}/tb_example_vhdl_module.vcd"
    ghdl -r --std=08 --workdir=. tb_example_vhdl_module \
        --assert-level=failure --stop-time=1us --vcd="${VCD}"
    echo "Wrote waveform: ${VCD}"
else
    ghdl -r --std=08 --workdir=. tb_example_vhdl_module \
        --assert-level=failure --stop-time=1us
fi

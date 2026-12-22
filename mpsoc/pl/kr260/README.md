# KR260 PL

Vivado PL scripts for the AMD/Xilinx Kria KR260.

- Entry script: `scripts/build_targets.tcl` (run via `mpsoc_pl kr260` or
  `scripts/build.sh`).
- Design script: `scripts/syn_par.tcl`.
- Shared AXI-Lite register RTL: `../common/rtl/mpsoc_axi_regs.v`.
- XSA output: `scripts/design_1_wrapper.xsa` (also configurable via
  `MPSOC_XSA_FILE`).

The design adds an AXI-Lite register block at `0x80020000` and a simple-mode
AXI DMA with stream loopback at `0x80030000`; see
[`mpsoc/ps/kr260/README.md`](../../ps/kr260/README.md) for the full address map.

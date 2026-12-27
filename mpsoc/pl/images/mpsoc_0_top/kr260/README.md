# KR260 PL

Vivado PL scripts for the AMD/Xilinx Kria KR260.

- Entry script: `scripts/build_targets.tcl` (run via `build_pl kr260` or
  `scripts/build.sh`).
- Design script: `scripts/syn_par.tcl` (target-specific wrapper build).
- Target VHDL top: `src/mpsoc_0_top_kr260.vhd` (instantiates the block diagram
  generated from `mpsoc/pl/images/mpsoc_0_top/kr260/ip/block_diagram.tcl`;
  the block diagram instantiates the target-agnostic top module
  `mpsoc/pl/modules/mpsoc_0_top/rtl/mpsoc_0_top.vhd`).
- Block diagram Tcl: `ip/block_diagram.tcl`
- Target constraints: `src/mpsoc_0_top_kr260.xdc` (added to the Vivado
  `constrs_1` fileset by `scripts/syn_par.tcl`).
- Module AXI-Lite register RTL:
  `../../../modules/my_module/rtl/my_module.vhd` (from `kr260/`).
- XSA output: `scripts/mpsoc_0_top_kr260.xsa` (also configurable via
  `MPSOC_XSA_FILE`).

The design adds an AXI-Lite register block at `0x80020000` and a simple-mode
AXI DMA with stream loopback at `0x80030000`; see
[`mpsoc/ps/images/mpsoc_0_top/kr260/README.md`](../../../../ps/images/mpsoc_0_top/kr260/README.md) for the full address map.

## Build notes

- The design enables PS `S_AXI_HP0_FPD` (`PSU__USE__S_AXI_GP2`) with a 64-bit
  data width for the AXI DMA DDR path and maps the DMA address spaces to
  `HP0_DDR_LOW`.
- The clustered clock wizard output is 99.999 MHz (from PS `pl_clk0`). The
  shared `my_module` RTL interface attributes use `FREQ_HZ 99999000` so
  block-design validation matches that clock; update the RTL `FREQ_HZ`/clock
  domain if the PL clock changes.
- A full Vivado synthesis/implementation run takes roughly 10 minutes.

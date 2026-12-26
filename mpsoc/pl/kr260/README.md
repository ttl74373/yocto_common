# KR260 PL

Vivado PL scripts for the AMD/Xilinx Kria KR260.

- Entry script: `scripts/build_targets.tcl` (run via `build_pl kr260` or
  `scripts/build.sh`).
- Design script: `scripts/syn_par.tcl`.
- Module AXI-Lite register RTL: resolved per enabled module from
  `MPSOC_PL_MODULES_DIR` (default `mpsoc/pl/modules/<module>/rtl/<module>.vhd`).
- XSA output: `scripts/design_1_wrapper.xsa` (also configurable via
  `MPSOC_XSA_FILE`).

The design adds one AXI-Lite register block per enabled module starting at
`0x80020000` (for `my_module`) and a simple-mode AXI DMA with stream loopback at
`0x80030000`; see
[`mpsoc/ps/kr260/README.md`](../../ps/kr260/README.md) for the full address map.

## Build notes

- The design enables PS `S_AXI_HP0_FPD` (`PSU__USE__S_AXI_GP2`) with a 64-bit
  data width for the AXI DMA DDR path and maps the DMA address spaces to
  `HP0_DDR_LOW`.
- The clustered clock wizard output is 99.999 MHz (from PS `pl_clk0`). The
  shared `my_module` RTL interface attributes use `FREQ_HZ 99999000` so
  block-design validation matches that clock; update the RTL `FREQ_HZ`/clock
  domain if the PL clock changes.
- A full Vivado synthesis/implementation run takes roughly 10 minutes.

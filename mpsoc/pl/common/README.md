# Shared PL conventions

The host-side PL build launcher is `mpsoc/pl/common/scripts/pl.sh`
(`mpsoc_pl_build`); it loads the selected target profile and runs the target
wrapper's `scripts/build_targets.tcl` (which invokes `syn_par.tcl`).

Reusable modules are split with the module name as the shared key: PL artifacts
live under `mpsoc/pl/modules/<module_name>/` (`rtl/`, `sim/`, and the generated
overlay at the module root) and PS artifacts live under
`mpsoc/ps/modules/<module_name>/` (`module.json`, `sw/`, and `scripts/`).

- `mpsoc/pl/modules/my_module/rtl/my_module.vhd`: reference VHDL AXI4-Lite slave
  used by the KR260 design, AXI-Lite hello-world test, Python test, and
  webserver GUI. Offset 0 is a read-only magic register (`0x4D50534F`); offsets
  `0x04..0x1C` are writable/readback 32-bit scratch registers with byte write
  strobes; offset `0x20` is a free-running loadable counter. The array size is
  set by the `NUM_REGS` VHDL constant (`9`, so seven scratch registers plus the
  counter). The XSA-generated device tree node is compatible with
  `xlnx,my-module-1.0`.
- `mpsoc/pl/modules/my_module/my_module.dtso`: device-tree overlay that
  describes the same AXI-Lite register block under `/pl-bus` and adds
  `xlnx,num-regs = <9>` plus UIO metadata. The `meta-mpsoc` `device-tree`
  bbappend compiles it to `my_module.dtbo`, deploys it, and bundles it into the
  final board DTB. Keep `xlnx,num-regs` in sync with `NUM_REGS`; the overlay's
  `0x80020000` base matches the KR260 address map, so update/add a target
  overlay if a future board maps the block elsewhere.
- `mpsoc/pl/modules/my_module/sim/`: GHDL testbench and `run_ghdl.sh` script
  (`./run_ghdl.sh` or `./run_ghdl.sh --wave`).

Target-specific Vivado wrappers live under
`mpsoc/pl/images/<image>/<target>/` (`scripts/syn_par.tcl` plus a wrapper such
as `src/mpsoc_0_top_kr260.vhd` that instantiates the target-agnostic top module
`mpsoc/pl/modules/<image>/rtl/<image>.vhd`). The KR260 wrapper demonstrates the
pattern and resolves enabled module RTL from `DIR_MPSOC/pl/modules` /
`MPSOC_PL_MODULES_DIR`.

The RTL interface attributes declare `FREQ_HZ 99999000` to match the KR260
PL clock (`pl_clk0` nominal 100 MHz). If a target uses a different PL clock,
update those `FREQ_HZ` values (or override them in the target block design)
so Vivado block-design validation does not report a clock-frequency mismatch.

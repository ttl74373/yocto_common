# Shared PL conventions

Reusable modules live under `mpsoc/modules/<module_name>/`, with the PL and PS
parts of each module grouped in the same directory (`pl/` for RTL, device-tree
overlay, and simulation; `ps/` for apps, Python helpers, scripts, and recipes).

- `mpsoc/modules/my_module/pl/src/my_module.vhd`: reference VHDL AXI4-Lite slave
  used by the KR260 design, AXI-Lite hello-world test, Python test, and
  webserver GUI. Offset 0 is a read-only magic register (`0x4D50534F`); offsets
  `0x04..0x1C` are writable/readback 32-bit scratch registers with byte write
  strobes; offset `0x20` is a free-running loadable counter. The array size is
  set by the `NUM_REGS` VHDL constant (`9`, so seven scratch registers plus the
  counter). The XSA-generated device tree node is compatible with
  `xlnx,my-module-1.0`.
- `mpsoc/modules/my_module/pl/dts/my_module.dtso`: device-tree overlay that
  describes the same AXI-Lite register block under `/pl-bus` and adds
  `xlnx,num-regs = <9>` plus UIO metadata. The `meta-mpsoc` `device-tree`
  bbappend compiles it to `my_module.dtbo`, deploys it, and bundles it into the
  final board DTB. Keep `xlnx,num-regs` in sync with `NUM_REGS`; the overlay's
  `0x80020000` base matches the KR260 address map, so update/add a target
  overlay if a future board maps the block elsewhere.
- `mpsoc/modules/my_module/pl/sim/`: GHDL testbench and `run_ghdl.sh` script
  (`./run_ghdl.sh` or `./run_ghdl.sh --wave`).

Target-specific Vivado scripts live in `mpsoc/pl/<target>/scripts/` and must
include the enabled module RTL in their project/block design. The KR260 script
demonstrates the pattern and resolves the module directory from
`DIR_MPSOC/modules` / `MPSOC_MODULES_DIR`.

The RTL interface attributes declare `FREQ_HZ 99999000` to match the KR260
PL clock (`pl_clk0` nominal 100 MHz). If a target uses a different PL clock,
update those `FREQ_HZ` values (or override them in the target block design)
so Vivado block-design validation does not report a clock-frequency mismatch.

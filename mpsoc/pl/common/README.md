# Shared PL assets

- `rtl/example_vhdl_module.vhd`: simple VHDL AXI4-Lite slave used by all
  targets for the AXI-Lite hello-world test, Python test, and webserver GUI.
  Offset 0 is a read-only magic register (`0x4D50534F`); offsets `0x04` and up
  are writable/readback 32-bit registers with byte write strobes; offset `0x20`
  (index 8) is a free-running 32-bit counter that increments on every
  `s_axi_aclk` edge and can be loaded by writing a new value. The array size is
  set by the `NUM_REGS` VHDL constant (default `9`: magic, seven scratch
  registers, and the counter). The XSA-generated device tree node is compatible
  with `xlnx,example-vhdl-module-1.0`.
- `dts/example_vhdl_module.dtso`: device-tree overlay that describes the same
  AXI-Lite register block under `/pl-bus`, adds
  `compatible = "xlnx,example-vhdl-module-1.0", "generic-uio"` and
  `linux,uio-name = "example_vhdl_module"` so `uio_pdrv_genirq` binds the block
  as `/dev/uioN`, and adds `xlnx,num-regs = <9>` for the Python test/webserver.
  The `meta-mpsoc` `device-tree` bbappend compiles it to
  `example_vhdl_module.dtbo`, deploys it, and bundles it into the final board
  DTB (in addition to the node generated from the XSA). Keep `xlnx,num-regs` in
  sync with `NUM_REGS`; the overlay's `0x80020000` base matches the reference
  KR260 address map, so update/add a target overlay if a future board maps the
  block elsewhere.

Target-specific Vivado scripts live in `mpsoc/pl/<target>/scripts/` and must
include this RTL in their project/block design. The KR260 script demonstrates
the pattern.

The RTL interface attributes declare `FREQ_HZ 99999000` to match the KR260
PL clock (`pl_clk0` nominal 100 MHz). If a target uses a different PL clock,
update those `FREQ_HZ` values (or override them in the target block design)
so Vivado block-design validation does not report a clock-frequency mismatch.

# Shared PL assets

- `rtl/example_vhdl_module.vhd`: simple VHDL AXI4-Lite slave used by all
  targets for the AXI-Lite hello-world test, Python test, and webserver GUI.
  Offset 0 is a read-only magic register (`0x4D50534F`); offsets `0x04` and up
  are writable/readback 32-bit registers with byte write strobes. The array size
  is set by the `NUM_REGS` VHDL constant (default `8`, so seven scratch
  registers). The XSA-generated device tree node is compatible with
  `xlnx,example-vhdl-module-1.0`.

Target-specific Vivado scripts live in `mpsoc/pl/<target>/scripts/` and must
include this RTL in their project/block design. The KR260 script demonstrates
the pattern.

The RTL interface attributes declare `FREQ_HZ 99999000` to match the KR260
PL clock (`pl_clk0` nominal 100 MHz). If a target uses a different PL clock,
update those `FREQ_HZ` values (or override them in the target block design)
so Vivado block-design validation does not report a clock-frequency mismatch.

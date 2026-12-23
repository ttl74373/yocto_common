# Shared PL assets

- `rtl/mpsoc_axi_regs.v`: simple AXI4-Lite slave used by all targets for the
  AXI-Lite write/read/verify hello-world test. Offset 0 is a read-only magic
  register (`0x4D50534F`); offsets `0x04`..`0x1C` are seven 32-bit scratch
  registers with byte write strobes.

Target-specific Vivado scripts live in `mpsoc/pl/<target>/scripts/` and must
include this RTL in their project/block design. The KR260 script demonstrates
the pattern.

The RTL interface attributes declare `FREQ_HZ 99999000` to match the KR260
PL clock (`pl_clk0` nominal 100 MHz). If a target uses a different PL clock,
update those `FREQ_HZ` values (or override them in the target block design)
so Vivado block-design validation does not report a clock-frequency mismatch.

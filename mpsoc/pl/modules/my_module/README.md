# my_module — PL side

PL/RTL sources for the reference `my_module` AXI4-Lite register block.

```text
mpsoc/pl/modules/my_module/
  README.md                 this PL-side overview
  my_module.dtso            generated DT overlay (UIO binding + metadata)
  rtl/my_module.vhd         VHDL AXI4-Lite module
  sim/tb_my_module.vhd      GHDL testbench
  sim/run_ghdl.sh           simulation runner (add --wave for VCD)
  sim/README.md             simulation notes
```

The shared module metadata and PS/software side live in
[`mpsoc/ps/modules/my_module/`](../../../ps/modules/my_module/README.md).
`module.json` is the single source of truth for the register map and logical
interface; physical base address/size and clock come from the image/board
configuration.

## Register map

The AXI4-Lite block is at `0x80020000` (base in the XSA/DT) with 64 KiB
address space. All registers are 32-bit.

| Index | Offset | Access | Meaning |
| --- | --- | --- | --- |
| 0 | `0x00` | read-only | Magic ID `0x4D50534F` |
| 1..7 | `0x04`..`0x1C` | read/write | Scratch registers with byte strobes and readback |
| 8 | `0x20` | read/write | Free-running counter; write loads a new value |

Counter details from `rtl/my_module.vhd`:

- `counter` increments on every `s_axi_aclk` rising edge.
- A write to index 8 overrides the increment for that cycle and loads the
  selected bytes (full-word writes load all 32 bits).
- A read of index 8 returns the current counter value.
- Reset clears the counter to 0.
- At the KR260 ~100 MHz PL clock the 32-bit counter wraps every ~42.9 seconds.

## PL integration

`rtl/my_module.vhd` is a standard AXI4-Lite slave. The key interface signals are
the usual `s_axi_*` AXI4-Lite channels plus `s_axi_aclk`/`s_axi_aresetn`. The
Xilinx interface attributes declare `FREQ_HZ 99999000` to match the KR260
`pl_clk0` clock.

When adding a new register:

1. Add the register to
   `mpsoc/ps/modules/my_module/module.json` (`index`, `name`, `offset`,
   `access`, `kind`, `description`, and `reset` for the ID/magic register) and
   bump `interface.register_count` if needed.
2. Update `NUM_REGS` and, for special registers, add an index constant in the
   VHDL. `module_meta.py validate` checks VHDL constants and `FREQ_HZ` against
   the descriptor and board clock.
3. Add storage/behavior in the clocked `p_axi_lite` process.
4. Handle writes with byte strobes and reads in the AXI read branch.
5. Regenerate the device-tree overlay from the descriptor and board mapping:

   ```bash
   python3 mpsoc/ps/common/scripts/module_meta.py render-dt my_module \
     --base 0x80020000 --size 0x10000 \
     --output mpsoc/pl/modules/my_module/my_module.dtso
   ```

   This updates `xlnx,num-regs`, the header register map, and the node/reg
   properties. If the address changes, also update `assign_bd_address` in the
   board PL script and the profile values.
6. Extend the GHDL testbench for any new special read/write behavior.
7. Run `module_test my_module` (metadata + GHDL + SW tests + C++ compile)
   and `validate kr260` (contracts + image composition).

### Build script and overlay wiring

The KR260 target selects the `mpsoc_0_top` image in
`mpsoc/ps/images/mpsoc_0_top/kr260/profile.sh`;
`mpsoc/ps/images/mpsoc_0_top/image.conf` enables `my_module` via
`MPSOC_IMAGE_MODULES`:

- `mpsoc/pl/images/mpsoc_0_top/kr260/scripts/syn_par.tcl` resolves the PL module directory from
  `DIR_MPSOC/pl/modules` (or `MPSOC_PL_MODULES_DIR`), adds
  `<pl_modules_dir>/<module>/rtl/<module>.vhd`, and creates the block-design
  cell with `-reference my_module` as instance `my_module_0`.
- `mpsoc/ps/common/meta-mpsoc/recipes-bsp/device-tree/device-tree.bbappend`
  searches `${MPSOC_PL_MODULES_DIR}/my_module`, compiles `my_module.dtso`,
  and applies `my_module.dtbo` to the generated board DTBs.

### GHDL simulation

Run the testbench from the PL module directory:

```bash
cd mpsoc/pl/modules/my_module/sim
./run_ghdl.sh          # assertions only
./run_ghdl.sh --wave   # also write tb_my_module.vcd
```

The testbench checks the magic ID, scratch-register write/readback, byte write
strobes, read-only register 0 behavior, the counter load/increment behavior, and
the out-of-range read response (`0xDEADBEEF`).

## Device tree and UIO binding

`my_module.dtso` overlays `/pl-bus` and defines:

```dts
my_module@80020000 {
    compatible = "xlnx,my-module-1.0", "generic-uio";
    reg = <0x00 0x80020000 0x00 0x10000>;
    xlnx,num-regs = <9>;
    linux,uio-name = "my_module";
};
```

- `compatible` carries the design-specific string plus `"generic-uio"` for the
  in-tree `uio_pdrv_genirq` driver.
- `reg` supplies the AXI-Lite base and size used by UIO map 0.
- `xlnx,num-regs` tells userspace how many 32-bit registers to expose; keep it
  equal to `NUM_REGS`.
- `linux,uio-name = "my_module"` becomes `/sys/class/uio/uioN/name`, which
  userspace scans to find the right `/dev/uioN` (avoid hard-coding `/dev/uio0`).

See the PS-side README for the Linux UIO configuration, Python/C++ libraries,
CLI app, tests, webserver, and Yocto packaging.

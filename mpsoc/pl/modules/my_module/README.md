# my_module — PL side

PL/RTL sources for the reference `my_module` AXI4-Lite register block.

```text
mpsoc/pl/modules/my_module/
  README.md                 this PL-side overview
  rtl/my_module.vhd         AXI4-Lite slave with magic ID, scratch regs, counter
  sim/tb_my_module.vhd      GHDL testbench
  sim/run_ghdl.sh           simulation runner (add --wave for VCD)
  sim/README.md             simulation notes
```

The shared register/interface contract lives in
[`mpsoc/contracts/my_module/`](../../../contracts/my_module/README.md) and the
PS/software side lives in
[`mpsoc/ps/modules/my_module/`](../../../ps/modules/my_module/README.md).

Run simulation:

```bash
cd mpsoc/pl/modules/my_module/sim
./run_ghdl.sh          # assertions only
./run_ghdl.sh --wave   # also write tb_my_module.vcd
```

The RTL `FREQ_HZ` attribute, `NUM_REGS`, counter index, and magic reset value are
validated against `contracts/my_module/module.json` by
`mpsoc/ps/common/scripts/module_meta.py validate`.

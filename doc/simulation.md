# Simulation

The `my_module` RTL testbench checks the magic register, scratch-register
write/readback, byte write strobes, read-only behavior of register 0, and the
out-of-range read response (`0xDEADBEEF`).

Steps:

```bash
cd mpsoc/pl/modules/my_module/sim
./run_ghdl.sh
# optional: also write tb_my_module.vcd
./run_ghdl.sh --wave
```

What `run_ghdl.sh` runs (in a temporary GHDL work directory):

```bash
ghdl -a --std=08 --workdir="$WORK" ../rtl/my_module.vhd
ghdl -a --std=08 --workdir="$WORK" tb_my_module.vhd
ghdl -e --std=08 --workdir="$WORK" tb_my_module
ghdl -r --std=08 --workdir="$WORK" tb_my_module \
    --assert-level=failure --stop-time=1us
```

Expected result:

```text
magic register OK: 4D50534F
GHDL_SIM_PASS
```

Exit status must be `0`.

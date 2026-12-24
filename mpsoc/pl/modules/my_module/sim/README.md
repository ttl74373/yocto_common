# my_module simulation

Run the GHDL testbench for `my_module`:

```bash
./run_ghdl.sh          # run assertions
./run_ghdl.sh --wave   # also write tb_my_module.vcd
```

The testbench checks the magic register, scratch-register write/readback, byte
write strobes, read-only behavior of register 0, and the out-of-range read
response (`0xDEADBEEF`).

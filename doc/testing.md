# Testing

Tests are layered so you can check as much as possible on the host before
booting hardware:

| Layer | What it checks | Command |
| --- | --- | --- |
| RTL simulation | `my_module` VHDL behavior in GHDL | `cd mpsoc/modules/my_module/sim && ./run_ghdl.sh` |
| Module checks | metadata, GHDL, Python tests, C++ compile | `module_test my_module` |
| System/contract checks | module contracts, system composition, board leakage | `validate kr260` |
| Host CI | shell checks, Python tests, GHDL, C++ compiles, validation | `ci kr260` |
| Hardware | on-board AXI-Lite, DMA, module apps, webserver | see below |

## Host simulation

The `my_module` RTL testbench checks the magic register, scratch-register
write/readback, byte write strobes, read-only behavior of register 0, the
counter load/increment behavior, and the out-of-range read response
(`0xDEADBEEF`).

Steps:

```bash
cd mpsoc/modules/my_module/sim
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

Exit status must be `0`. See
[`mpsoc/modules/my_module/sim/README.md`](../mpsoc/modules/my_module/sim/README.md).

## Host-side checks

From the repository root:

```bash
source setupProj.sh
module_test my_module     # metadata + GHDL + module SW tests + C++ compile
validate kr260            # module contracts + system composition checks
ci kr260                  # all host-side CI checks
```

These do not need Vivado or a board.

## Hardware (Linux prompt)

SSH into the board or use the serial console:

```bash
ssh root@kr260.local
```

### System apps

- Full integration self-test (AXI-Lite `my_module` + Xilinx AXI DMA loopback):

  ```bash
  mpsoc-hello selftest --dma-dev /dev/mpsoc_dma
  ```

  Expected: `PASS: AXI-Lite write/read/verify`,
  `PASS: AXI-DMA stream loopback write/read/verify`, `RESULT: PASS`.

### Module apps

- `my_module` demo app (reads/writes the `my_module` AXI-Lite block):

  ```bash
  my_module
  # optional:
  my_module --load 0x1000 --iterations 5
  ```

  Expected: counter values printed, `RESULT: PASS`.

- Module register CLI regression test:

  ```bash
  test-my-module
  ```

  Equivalent direct Python invocation:

  ```bash
  python3 /usr/lib/mpsoc-python/test_my_module.py
  ```

  Expected: `PASS: AXI-Lite register block verified ...`, `RESULT: PASS`.

- AXI-Lite-only self-test (same `mpsoc-hello` app, module part only):

  ```bash
  mpsoc-hello --axi-only
  ```

  Expected: `PASS: AXI-Lite write/read/verify`, `RESULT: PASS`.

### Xilinx IP apps

- Xilinx AXI DMA stream loopback only (uses the `mpsoc_dma` kernel driver):

  ```bash
  mpsoc-hello --dma-only --dma-dev /dev/mpsoc_dma --size 4096
  ```

  Expected: `PASS: AXI-DMA stream loopback write/read/verify`,
  `RESULT: PASS`.

See [`mpsoc/systems/mpsoc_demo/doc/dma.md`](../mpsoc/systems/mpsoc_demo/doc/dma.md)
for the DMA test details and debugging.

## Webserver

The Yocto image starts `mpsoc-webserver.service` automatically on port 8080.
The webserver discovers the `my_module` PL registers through the device tree
and exposes them in a browser GUI and JSON API:

```text
http://kr260.local:8080/
```

![mpsoc-webserver GUI](webserver.png)

To verify the API from the host:

```bash
curl http://kr260.local:8080/api/info
```

Expected JSON includes `"magic_ok": true` and `"ok": true`.

From the host helpers:

```bash
webserver kr260 --open
webserver_test kr260
```

See [webserver.md](webserver.md) for the architecture, data flow, device-tree
access, and Yocto enablement.

# Tests

## Simulation (host, no board)

The `my_module` RTL testbench checks the magic register, scratch-register
write/readback, byte write strobes, read-only behavior of register 0, and the
out-of-range read response (`0xDEADBEEF`).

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

Exit status must be `0`.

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

- Register webserver GUI/API (`mpsoc-webserver.service`, port 8080):

  ```bash
  systemctl status mpsoc-webserver --no-pager
  curl http://127.0.0.1:8080/api/info
  ```

  Expected: service `active`, and JSON with `"ok": true`. To run it manually in
  the foreground on another port:

  ```bash
  mpsoc-webserver --host 127.0.0.1 --port 8081
  ```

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

### Xilinx apps

- Xilinx AXI DMA stream loopback only (uses the `mpsoc_dma` kernel driver):

  ```bash
  mpsoc-hello --dma-only --dma-dev /dev/mpsoc_dma --size 4096
  ```

  Expected: `PASS: AXI-DMA stream loopback write/read/verify`,
  `RESULT: PASS`.

## Webserver

The `mpsoc-webserver` service runs on port `8080` and serves the
`my_module` register GUI.

On the host, either open the URL directly or use the helper:

```bash
webserver kr260 --open
```

Or paste this URL into your browser:

```text
http://kr260.local:8080/
```

Expected page:

![mpsoc-webserver GUI](webserver.png)

To verify the API from the host:

```bash
curl http://kr260.local:8080/api/info
```

Expected JSON includes `"magic_ok": true` and `"ok": true`.

# my_module example PL/PS module

`my_module` is a complete, copyable example of adding a new PL/PS module to
this repo. It demonstrates:

- A VHDL AXI4-Lite register block with a magic ID, scratch registers, and a
  free-running loadable counter.
- A device-tree overlay that binds the block to Linux UIO (`uio_pdrv_genirq`).
- A GHDL testbench and simulation script.
- A C++ userspace app (`/usr/bin/my_module`) and `mpsoc_my_module` host command.
- Python register helpers, tests, and a webserver counter debug section.

`example_vhdl_module` remains the minimal template; `my_module` is the worked
example you can copy and modify for a new module.

## Directory structure

```text
mpsoc/pl/modules/my_module/
  src/my_module.vhd            VHDL AXI4-Lite module
  dts/my_module.dtso           device-tree overlay (UIO binding + metadata)
  sim/tb_my_module.vhd         GHDL testbench
  sim/run_ghdl.sh              simulation runner (add --wave for VCD)
  sim/README.md                simulation notes
```

Related PS-side and build files:

| Purpose | Path |
| --- | --- |
| C++ example app | `mpsoc/ps/common/apps/my_module/my_module.cpp` |
| C++ Yocto recipe | `mpsoc/ps/common/meta-mpsoc/recipes-apps/my_module/my-module_1.0.bb` |
| Host SSH helper | `mpsoc/ps/common/scripts/my_module.sh` |
| UIO modprobe config | `mpsoc/ps/common/meta-mpsoc/recipes-kernel/mpsoc-uio/` |
| Shared Python helper | `mpsoc/ps/python/example_vhdl_module.py` |
| Webserver + GUI | `mpsoc/ps/python/mpsoc_webserver.py`, `mpsoc/ps/python/static/` |
| PL build wiring | `mpsoc/pl/kr260/scripts/syn_par.tcl` |
| DT overlay wiring | `mpsoc/ps/common/meta-mpsoc/recipes-bsp/device-tree/device-tree.bbappend` |
| Image package list | `mpsoc/ps/common/conf/mpsoc-common.conf.in` |

## Register map

The AXI4-Lite block is at `0x80020000` (base in the XSA/DT) with 64 KiB
address space. All registers are 32-bit.

| Index | Offset | Access | Meaning |
| --- | --- | --- | --- |
| 0 | `0x00` | read-only | Magic ID `0x4D50534F` |
| 1..7 | `0x04`..`0x1C` | read/write | Scratch registers with byte strobes and readback |
| 8 | `0x20` | read/write | Free-running counter; write loads a new value |

Counter details from `src/my_module.vhd`:

- `counter` increments on every `s_axi_aclk` rising edge.
- A write to index 8 overrides the increment for that cycle and loads the
  selected bytes (full-word writes load all 32 bits).
- A read of index 8 returns the current counter value.
- Reset clears the counter to 0.
- At the KR260 ~100 MHz PL clock the 32-bit counter wraps every ~42.9 seconds.

## PL integration

### VHDL module

`src/my_module.vhd` is a standard AXI4-Lite slave. The key interface signals are
the usual `s_axi_*` AXI4-Lite channels plus `s_axi_aclk`/`s_axi_aresetn`. The
Xilinx interface attributes declare `FREQ_HZ 99999000` to match the KR260
`pl_clk0` clock.

When adding a new register:

1. Update `NUM_REGS` and, for special registers, add an index constant.
2. Add storage/behavior in the clocked `p_axi_lite` process.
3. Handle writes with byte strobes and reads in the AXI read branch.
4. Keep the register map in the DT overlay and software metadata in sync.

### Build script and overlay wiring

For this example the KR260 build uses `my_module` instead of the original
`example_vhdl_module`:

- `mpsoc/pl/kr260/scripts/syn_par.tcl` adds
  `$pl_modules_dir/my_module/src/my_module.vhd` and creates the block-design
  cell with `-reference my_module` (the existing cell/instance name
  `example_vhdl_module_0` is intentionally kept so its connections stay valid).
- `mpsoc/ps/common/meta-mpsoc/recipes-bsp/device-tree/device-tree.bbappend`
  searches `pl/modules/my_module/dts`, compiles `my_module.dtso`, and applies
  `my_module.dtbo` to the generated board DTBs.

### GHDL simulation

Run the testbench from the module directory:

```bash
cd mpsoc/pl/modules/my_module/sim
./run_ghdl.sh          # assertions only
./run_ghdl.sh --wave   # also write tb_my_module.vcd
```

The testbench checks the magic ID, scratch-register write/readback, byte write
strobes, read-only register 0 behavior, the counter load/increment behavior, and
the out-of-range read response (`0xDEADBEEF`). Extend `tb_my_module.vhd` when
you add new register behavior.

## Device tree and UIO binding

`dts/my_module.dtso` overlays `/pl-bus` and defines:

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

### Enabling the UIO driver

Using `uio_pdrv_genirq` requires the small `mpsoc-uio` recipe because the
driver's device-tree match table is populated from its `of_id` module parameter
at load time:

```text
mpsoc/ps/common/meta-mpsoc/recipes-kernel/mpsoc-uio/
  files/uio_pdrv_genirq.conf   -> options uio_pdrv_genirq of_id=generic-uio
  mpsoc-uio_1.0.bb             -> installs /etc/modprobe.d/uio_pdrv_genirq.conf
```

`mpsoc-common.conf.in` adds `mpsoc-uio` and `kernel-module-uio-pdrv-genirq` to
`IMAGE_INSTALL` and autoloads `uio_pdrv_genirq`. This configuration is global:
`my_module` and any future module using `compatible = ..., "generic-uio"` can
share it. Each module gets its own `/dev/uioN`, distinguished by `linux,uio-name`.

After boot, Linux exposes:

```text
/sys/class/uio/uio0/name                -> "my_module"
/sys/class/uio/uio0/maps/map0/size      -> mapped register region size
/dev/uio0                               -> mmap()-able device node
```

## PS software

### Python helpers (`mpsoc/ps/python/example_vhdl_module.py`)

The shared Python module file name stays `example_vhdl_module.py`, but it
supports `my_module`/`xlnx,my-module` discovery alongside the original names.

- Discovers the DT node by name/compatible and reads `xlnx,num-regs`.
- Scans `/sys/class/uio/uio*/name` for `my_module` and opens `/dev/uioN`.
- `UioBackend` maps UIO map 0; `DevMemBackend` is only the `--devmem` fallback.
- Labels register 8 as `COUNTER`; simulated backend models counter increment/load.
- `selftest()` tests scratch registers, loads/increments the counter, and restores
  values.

CLI test on the board:

```bash
test-example-vhdl-module
# debug fallback only if UIO is unavailable:
test-example-vhdl-module --devmem --base 0x80020000 --count 9
```

### C++ app (`my_module`)

`mpsoc/ps/common/apps/my_module/my_module.cpp` is the small standalone example
app. It:

1. Reads the DT metadata (`xlnx,num-regs`, base/node information).
2. Finds `/dev/uioN` by scanning `/sys/class/uio/uio*/name` for `my_module`.
3. `mmap()`s UIO map 0 and checks the magic ID.
4. Loads the counter with `--load`, then prints `--iterations` reads spaced by
   `--delay-ms`.

```text
my_module --load 0x1000 --iterations 5 --delay-ms 100
```

Options: `--device-tree`, `--base`, `--load`, `--iterations`, `--delay-ms`,
`--devmem` (force `/dev/mem` fallback), `--help`.

The app source is packaged as `my-module_1.0.bb` and installed as
`/usr/bin/my_module`. `mpsoc-common.conf.in` includes the `my-module` package,
and `IMAGE_INSTALL` is updated accordingly. Note the hyphen in the recipe/package
name: BitBake treats `_` as the name/version separator, so the recipe filename
must be `my-module_1.0.bb` rather than `my_module_1.0.bb`.

Run from the host over SSH:

```bash
source setupProj.sh
mpsoc_my_module kr260 --load 0x1000 --iterations 5
```

`mpsoc/ps/common/scripts/my_module.sh` defines `mpsoc_my_module_run`; it is
sourced by `setupProj.sh` and exposed through `main.sh` as `mpsoc_my_module`.

### Webserver debug section

The shared webserver adds a **Counter register** panel (in addition to the
full register table):

- `mpsoc_webserver.py`: names/kind for register 8, `counter_index` in `/api/info`,
  and counter load responses with `loaded` / `loaded_hex` (no exact readback
  match required because the counter keeps counting).
- `static/index.html`: counter panel with address, current hex/decimal value,
  load input/button, Read once, and message area.
- `static/app.js`: `updateCounter()`, `loadCounter()`, and refresh/listener wiring.
- `static/style.css`: `.counter-panel` and `.counter-load-row` styles.

Open it with `mpsoc_webserver kr260 --open` or use the JSON API:

```bash
curl http://<board-ip>:8080/api/registers
curl -X POST -H 'Content-Type: application/json' \
  -d '{"value":"0x1000"}' http://<board-ip>:8080/api/registers/8
```

### `mpsoc-hello` compatibility

`mpsoc/ps/common/apps/mpsoc-hello/mpsoc-hello.cpp` includes `my_module` /
`xlnx,my-module` discovery names, uses UIO by default (`--devmem` fallback),
skips the counter in the scratch-register pattern loop, and performs a counter
load/increment check plus the existing AXI DMA loopback test.

## Build and verify

```bash
source setupProj.sh
mpsoc_status kr260

# RTL simulation (fast check)
(cd mpsoc/pl/modules/my_module/sim && ./run_ghdl.sh)

# Rebuild PL/XSA and Yocto image/DTB/rootfs
mpsoc_pl kr260
mpsoc_configure kr260
mpsoc_yocto_build kr260
```

If `/var/lib/tftpboot` is not writable without sudo, set `MPSOC_NETBOOT_DIR` to a
writable directory served by your TFTP server (or configure sudo) and run
`mpsoc_deploy kr260`.

After booting the board with the new image/DTB/bitstream:

```bash
mpsoc_my_module kr260 --load 0x1000 --iterations 5
mpsoc_hello kr260
mpsoc_webserver_test kr260
mpsoc_webserver kr260 --open
```

Expected `my_module` output:

```text
>>> my_module
    base=0x80020000 count=9
    device tree node: /proc/device-tree/pl-bus/my_module@80020000
    backend: UIO /dev/uio0
    loaded counter with 0x00001000
    read[0] = 0x00001003 (4099)
    read[1] = 0x000a7a2f (686639)
    ...
RESULT: PASS
```

Host-side checks that do not need the board:

```bash
bash -n setupProj.sh mpsoc/ps/common/scripts/*.sh
python3 -m unittest discover -s mpsoc/ps/python/tests -v
python3 mpsoc/ps/python/test_example_vhdl_module.py --simulate
g++ -std=c++17 -O2 -Wall -Wextra mpsoc/ps/common/apps/my_module/my_module.cpp -o /tmp/my_module
g++ -std=c++17 -O2 -Wall -Wextra mpsoc/ps/common/apps/mpsoc-hello/mpsoc-hello.cpp -o /tmp/mpsoc-hello
```

## Modifying this example for a new module

1. Copy `mpsoc/pl/modules/my_module` to a new module directory and rename the
   VHDL entity/files, testbench, and DT overlay node/properties.
2. Update `syn_par.tcl` RTL path and `-reference <module>`; update the DT
   bbappend overlay directory/names.
3. Adjust `NUM_REGS`/register map in VHDL and `xlnx,num-regs` in the `.dtso`,
   plus `DEFAULT_REG_COUNT`/`kDefaultRegCount` fallbacks if the count changes.
4. Add module name/compatible to discovery lists in the Python helper, C++
   apps, and tests (keep `linux,uio-name` matching the UIO scan name).
5. If adding behavior with special read/write semantics, update Python
   `register_name`/`selftest`, C++ apps/webserver, `mpsoc-hello`, and the GHDL
   testbench.
6. Create a Yocto recipe for any new app, add it to `IMAGE_INSTALL`, and add a
   host helper/command in `scripts/` plus `setupProj.sh`/`main.sh`.
7. Verify in this order: GHDL simulation, host Python tests/C++ compile, PL
   build, Yocto build, boot, then `mpsoc_my_module`/`mpsoc_hello`/webserver on
   the board.

For the full step-by-step walkthrough that produced this module, see
`doc/tutorials/creating_pl_ps_module_app.md`.

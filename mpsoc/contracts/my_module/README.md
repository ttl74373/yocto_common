# my_module example PL/PS module

`my_module` is a complete, copyable example of adding a new PL/PS module to
this repo. It demonstrates:

- A VHDL AXI4-Lite register block with a magic ID, scratch registers, and a
  free-running loadable counter.
- A device-tree overlay that binds the block to Linux UIO (`uio_pdrv_genirq`).
- A GHDL testbench and simulation script.
- A C++ userspace app (`/usr/bin/my_module`) and `my_module` host command.
- Python register helpers, tests, and a webserver counter debug section.

`my_module` is the reference PL/PS module you can copy and modify for a new
module. Sources are split across `mpsoc/pl/modules/my_module/` (PL) and
`mpsoc/ps/modules/my_module/` (PS), with the shared contract in
`mpsoc/contracts/my_module/`. `module.json` is the single source of truth for the
module's register map, logical interface, and web UI metadata; physical base
address/clock come from the system/board configuration.

## Directory structure

```text
mpsoc/contracts/my_module/
  README.md                    this module overview
  module.json                  descriptor: register map + interface/UI metadata
  my_module.dtso               generated DT overlay (UIO binding + metadata)

mpsoc/pl/modules/my_module/
  README.md                    PL-side overview
  rtl/my_module.vhd            VHDL AXI4-Lite module
  sim/tb_my_module.vhd         GHDL testbench
  sim/run_ghdl.sh              simulation runner (add --wave for VCD)
  sim/README.md                simulation notes

mpsoc/ps/modules/my_module/
  README.md                    PS-side overview
  sw/python/my_module.py       reusable Python register/UIO library
  sw/cpp/include/my_module.hpp reusable C++ API/constants
  sw/cpp/my_module.cpp         reusable C++ DT/UIO/register library
  sw/tests/test_my_module.py   CLI register test (--simulate on host)
  sw/apps/my_module_cli.cpp    thin C++ demo app using the library
  sw/web/app.js                module-owned counter page logic
  sw/web/style.css             module-owned counter page styles
  sw/web/pages/counter.html    module-owned counter page fragment
  scripts/my_module.sh         host SSH helper and mpsoc command
```

Shared PS packaging and build wiring:

| Purpose | Path |
| --- | --- |
| C++ Yocto packaging | `mpsoc/ps/common/meta-mpsoc/recipes-apps/mpsoc-module-apps_1.0.bb` (generic module apps) |
| UIO modprobe config | `mpsoc/ps/common/meta-mpsoc/recipes-kernel/mpsoc-uio/` |
| Webserver + GUI | `mpsoc/ps/modules/webserver/` (own `README.md` + `docs/`) |
| PL build wiring | `mpsoc/pl/kr260/scripts/syn_par.tcl` |
| DT overlay wiring | `mpsoc/ps/common/meta-mpsoc/recipes-bsp/device-tree/device-tree.bbappend` |
| Image package list | `mpsoc/ps/common/conf/mpsoc-common.conf.in` |
| Module registry helpers | `mpsoc/ps/common/scripts/modules.sh` |
| System composition | `mpsoc/systems/mpsoc_demo/system.conf` |
| System registry helpers | `mpsoc/ps/common/scripts/systems.sh` |
| Metadata generator/validator | `mpsoc/ps/common/scripts/module_meta.py` |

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

### VHDL module

`rtl/my_module.vhd` is a standard AXI4-Lite slave. The key interface signals are
the usual `s_axi_*` AXI4-Lite channels plus `s_axi_aclk`/`s_axi_aresetn`. The
Xilinx interface attributes declare `FREQ_HZ 99999000` to match the KR260
`pl_clk0` clock.

When adding a new register:

1. Add the register to `module.json` (`index`, `name`, `offset`, `access`,
   `kind`, `description`, and `reset` for the ID/magic register) and bump
   `interface.register_count` if needed.
2. Update `NUM_REGS` and, for special registers, add an index constant in the
   VHDL. `module_meta.py validate` checks VHDL constants and `FREQ_HZ` against
   the descriptor and board clock.
3. Add storage/behavior in the clocked `p_axi_lite` process.
4. Handle writes with byte strobes and reads in the AXI read branch.
5. Regenerate the device-tree overlay from the descriptor and board mapping:

   ```bash
   python3 mpsoc/ps/common/scripts/module_meta.py render-dt my_module \
     --base 0x80020000 --size 0x10000 \
     --output mpsoc/contracts/my_module/my_module.dtso
   ```

   This updates `xlnx,num-regs`, the header register map, and the node/reg
   properties. The physical base/size come from the board profile
   (`MPSOC_AXI_LITE_BASE`/`MPSOC_AXI_LITE_SIZE`), not the module descriptor.
   If the address changes, also update `assign_bd_address` in the board PL
   script and the profile values.
6. The Python helper consumes `module.json` at runtime; C++ constants are
   validated against `module.json` by `module_meta.py`. Extend the GHDL
   testbench for any new special read/write behavior.
7. Run `module_test my_module` (metadata + GHDL + SW tests + C++ compile)
   and `validate kr260` (contracts + system composition).

### Build script and overlay wiring

The KR260 target selects the `mpsoc_demo` system in
`mpsoc/ps/kr260/profile.sh`; `mpsoc/systems/mpsoc_demo/system.conf` enables
`my_module` via `MPSOC_SYSTEM_MODULES`:

- `mpsoc/pl/kr260/scripts/syn_par.tcl` resolves the module directory from
  `DIR_MPSOC/pl/modules` (or `MPSOC_PL_MODULES_DIR`), adds
  `<modules_dir>/<module>/rtl/<module>.vhd`, and creates the block-design
  cell with `-reference my_module` as instance `my_module_0`.
- `mpsoc/ps/common/meta-mpsoc/recipes-bsp/device-tree/device-tree.bbappend`
  searches `${MPSOC_CONTRACTS_DIR}/my_module`, compiles `my_module.dtso`,
  and applies `my_module.dtbo` to the generated board DTBs.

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

### Python helpers (`mpsoc/ps/modules/my_module/sw/python/my_module.py`)

`my_module.py` is an optional thin adapter over the shared
`mpsoc/ps/modules/common/python/mpsoc_module.py` runtime (standard modules can
use the generic adapter built from `module.json` with no Python file) and is installed
alongside the shared webserver in `/usr/lib/mpsoc-python/`.

- Discovers the DT node by name/compatible and reads `xlnx,num-regs`.
- Scans `/sys/class/uio/uio*/name` for `my_module` and opens `/dev/uioN`.
- `UioBackend` maps UIO map 0; `DevMemBackend` is only the `--devmem` fallback.
- Labels register 8 as `COUNTER`; simulated backend models counter increment/load.
- `selftest()` tests scratch registers, loads/increments the counter, and restores
  values.

CLI test on the board:

```bash
test-my-module
# debug fallback only if UIO is unavailable:
test-my-module --devmem --base 0x80020000 --count 9
```

### C++ app (`my_module`)

`mpsoc/ps/modules/my_module/sw/cpp/` is the thin C++ adapter
(`my_module.hpp` + `my_module.cpp`) over shared
`mpsoc/ps/modules/common/cpp/mpsoc_module.cpp`; `sw/apps/my_module_cli.cpp` is
a few lines calling the shared `ps/modules/common/apps/module_cli.cpp` app. The system app `mpsoc-hello` includes `my_module.hpp` and reuses the same
library instead of duplicating register/UIO logic.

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

The app source is packaged by the convention-based `mpsoc-module-apps` recipe
(which builds every enabled module with `sw/cpp` + `sw/apps/<name>_cli.cpp`) and
installed as `/usr/bin/my_module`. `mpsoc-modules` installs the contract,
Python/test, and web assets; `mpsoc-common.conf.in` renders the system package
list into `IMAGE_INSTALL`.

Run from the host over SSH:

```bash
source setupProj.sh
my_module kr260 --load 0x1000 --iterations 5
```

`mpsoc/ps/modules/my_module/scripts/my_module.sh` defines the `my_module` host command;
`setupProj.sh` sources `modules.sh`, which loads helper scripts for the modules
enabled by `MPSOC_MODULES`. `main.sh` exposes `my_module`.

### Module-owned webserver page

The webserver's shared shell provides module navigation and the generic
register table; this module owns its extra **Counter** page under `sw/web/`:

- `module.json` `ui` metadata names the Counter page and its fragment.
- `sw/web/pages/counter.html` defines the Counter register panel.
- `sw/web/app.js` registers `init`/`onRefresh`/`onWrite` hooks via
  `window.MpsocUI` and handles counter load/read interactions.
- `sw/web/style.css` contains the counter panel styles.
- `mpsoc/ps/modules/webserver/mpsoc_webserver.py` still provides generic
  `counter_index` and counter-load responses based on the module adapter
  (`loaded` / `loaded_hex`, since the counter keeps counting).

Open it with `webserver kr260 --open` or use the JSON API:

```bash
curl http://<board-ip>:8080/api/registers
curl -X POST -H 'Content-Type: application/json' \
  -d '{"value":"0x1000"}' http://<board-ip>:8080/api/registers/8
```

### `mpsoc-hello` compatibility

`mpsoc/systems/mpsoc_demo/sw/app/mpsoc-hello.cpp` includes the `my_module` /
`xlnx,my-module` discovery names, uses UIO by default (`--devmem` fallback),
skips the counter in the scratch-register pattern loop, and performs a counter
load/increment check plus the existing AXI DMA loopback test.

## Build and verify

```bash
source setupProj.sh
status kr260

# RTL simulation (fast check)
(cd mpsoc/pl/modules/my_module/sim && ./run_ghdl.sh)

# Rebuild PL/XSA and Yocto image/DTB/rootfs
build_pl kr260
config_yocto_project kr260
build_yocto_project kr260
```

If `/var/lib/tftpboot` is not writable without sudo, set `MPSOC_NETBOOT_DIR` to a
writable directory served by your TFTP server (or configure sudo) and run
`deploy_buildartifacts kr260`.

After booting the board with the new image/DTB/bitstream:

```bash
my_module kr260 --load 0x1000 --iterations 5
hello kr260
webserver_test kr260
webserver kr260 --open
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
source setupProj.sh
module_test my_module     # metadata + GHDL + module SW tests + C++ compile
validate kr260            # module contracts + system composition checks
ci kr260                  # all host-side CI checks
```

## Modifying this example for a new module

1. Copy PL sources to `mpsoc/pl/modules/<new_module>/`, PS sources to
   `mpsoc/ps/modules/<new_module>/`, and the contract to
   `mpsoc/contracts/<new_module>/`; rename the VHDL entity/files, testbench,
   libraries, app, helper scripts, and DT overlay node/properties.
2. Add `<new_module>` to the system manifest (`MPSOC_SYSTEM_MODULES` in
   `mpsoc/systems/<system>/system.conf`), plus its version requirement,
   overlay, packages, and test commands. Module RTL and overlays are resolved
   by convention from `pl/modules/<name>/rtl/` and
   `contracts/<name>/<name>.dtso`; no per-module Tcl/bbappend edits are needed.
3. Adjust `NUM_REGS`/register map in VHDL and regenerate
   `contracts/<new_module>/<new_module>.dtso`, plus
   `DEFAULT_REG_COUNT`/`kDefaultRegCount` fallbacks if the count changes.
4. Add the module name/compatible to discovery lists in the Python helper, C++
   apps, and tests (keep `linux,uio-name` matching the UIO scan name).
5. If adding behavior with special read/write semantics, update Python
   `register_name`/`selftest`, C++ apps/webserver, `mpsoc-hello`, and the GHDL
   testbench.
6. Add the host helper under `ps/modules/<new_module>/scripts/`; it is loaded
   automatically and accessible via `module <new_module> <target>`. Add a thin
   Yocto recipe/package under `meta-mpsoc` for the new module's SW (pointing at
   `${MPSOC_PS_MODULES_DIR}/<new_module>/sw`).
7. Verify in this order: GHDL simulation, host Python tests/C++ compile, PL
   build, Yocto build, boot, then `my_module`/`hello`/webserver on
   the board.


# my_module — PS side

PS/software sources for the reference `my_module` module.

```text
mpsoc/ps/modules/my_module/
  README.md                    this PS-side overview
  module.json                  descriptor: register map + logical interface metadata
  sw/python/my_module.py       reusable Python register/UIO library
  sw/cpp/include/my_module.hpp reusable C++ API/constants
  sw/cpp/my_module.cpp         reusable C++ DT/UIO/register library
  sw/tests/test_my_module.py   CLI register test (--simulate on host)
  sw/apps/my_module_cli.cpp    thin C++ demo app using the library
  scripts/my_module.sh         host SSH helper and mpsoc command
```

The PL/RTL side, generated `my_module.dtso` overlay, and register map live in
[`mpsoc/pl/modules/my_module/`](../../../pl/modules/my_module/README.md).
`module.json` is the single source of truth for the module's register map and
logical interface; physical base address/clock come from the image/board
configuration.

Shared PS packaging and build wiring:

| Purpose | Path |
| --- | --- |
| C++ Yocto recipe | `mpsoc/ps/common/meta-mpsoc/recipes-apps/my_module/my-module_1.0.bb` |
| UIO modprobe config | `mpsoc/ps/common/meta-mpsoc/recipes-kernel/mpsoc-uio/` |
| Webserver + GUI | `mpsoc/ps/python/mpsoc_webserver.py`, `mpsoc/ps/python/static/` |
| PL build wiring | `mpsoc/pl/images/mpsoc_0_top/kr260/scripts/syn_par.tcl` |
| DT overlay wiring | `mpsoc/ps/common/meta-mpsoc/recipes-bsp/device-tree/device-tree.bbappend` |
| Image package list | `mpsoc/ps/common/conf/mpsoc-common.conf.in` |
| Module registry helpers | `mpsoc/ps/common/scripts/modules.sh` |
| Image composition | `mpsoc/ps/images/mpsoc_0_top/image.conf` |
| Image registry helpers | `mpsoc/ps/common/scripts/images.sh` |
| Metadata generator/validator | `mpsoc/ps/common/scripts/module_meta.py` |

## Device tree and UIO binding

`mpsoc/pl/modules/my_module/my_module.dtso` is generated from `module.json` plus
the board base/size profile (`MPSOC_AXI_LITE_BASE`/`MPSOC_AXI_LITE_SIZE`) and
attaches the register block to Linux UIO (`uio_pdrv_genirq`).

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

`my_module.py` lives in the module PS tree and is installed alongside the
shared webserver in `/usr/lib/mpsoc-python/`.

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

`mpsoc/ps/modules/my_module/sw/cpp/` is the reusable C++ library
(`my_module.hpp` + `my_module.cpp`); `sw/apps/my_module_cli.cpp` is the thin demo
app. The image app `mpsoc-hello` includes `my_module.hpp` and reuses the same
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

The app source is packaged as `my-module_1.0.bb` and installed as
`/usr/bin/my_module`. `mpsoc-common.conf.in` includes the `my-module` package,
and `IMAGE_INSTALL` is updated accordingly. Note the hyphen in the recipe/package
name: BitBake treats `_` as the name/version separator, so the recipe filename
must be `my-module_1.0.bb` rather than `my_module_1.0.bb`.

Run from the host over SSH:

```bash
source setupProj.sh
my_module kr260 --load 0x1000 --iterations 5
```

`mpsoc/ps/modules/my_module/scripts/my_module.sh` defines the `my_module` host
command; `setupProj.sh` sources `modules.sh`, which loads helper scripts for the
modules enabled by `MPSOC_MODULES`. `main.sh` exposes `my_module`.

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

Open it with `webserver kr260 --open` or use the JSON API:

```bash
curl http://<board-ip>:8080/api/registers
curl -X POST -H 'Content-Type: application/json' \
  -d '{"value":"0x1000"}' http://<board-ip>:8080/api/registers/8
```

### `mpsoc-hello` compatibility

`mpsoc/ps/images/mpsoc_0_top/sw/app/mpsoc-hello.cpp` includes the `my_module` /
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
validate kr260            # module contracts + image composition checks
ci kr260                  # all host-side CI checks
```

## Modifying this example for a new module

1. Copy the split module tree to a new name:
   `mpsoc/pl/modules/my_module/` -> `mpsoc/pl/modules/<new_module>/` and
   `mpsoc/ps/modules/my_module/` -> `mpsoc/ps/modules/<new_module>/`; rename the
   VHDL entity/files, testbench, app, helper scripts, metadata, and DT overlay
   node/properties.
2. Add the module to the image manifest (`MPSOC_IMAGE_MODULES` in
   `mpsoc/ps/images/<image>/image.conf`), update `syn_par.tcl` module
   reference, and update the DT bbappend overlay directory/names.
3. Adjust `NUM_REGS`/register map in VHDL and `xlnx,num-regs` in the `.dtso`,
   plus `DEFAULT_REG_COUNT`/`kDefaultRegCount` fallbacks if the count changes.
4. Add the module name/compatible to discovery lists in the Python helper, C++
   apps, and tests (keep `linux,uio-name` matching the UIO scan name).
5. If adding behavior with special read/write semantics, update Python
   `register_name`/`selftest`, C++ apps/webserver, `mpsoc-hello`, and the GHDL
   testbench.
6. Create a thin Yocto recipe in `meta-mpsoc` that points at the module's
   `sw/` sources, add it to `IMAGE_INSTALL`, and add the host helper under
   `ps/modules/<name>/scripts/` plus a `main.sh` wrapper.
7. Verify in this order: GHDL simulation, host Python tests/C++ compile, PL
   build, Yocto build, boot, then `my_module`/`hello`/webserver on
   the board.

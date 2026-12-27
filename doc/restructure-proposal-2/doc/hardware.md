# Hardware tests and applications

On-board tests and the application guides. Combines `hwtest.md`, `apps.md`, `apps_dma.md`, and `apps_webserver.md`.

## Hardware tests

### Hardware (Linux prompt)

SSH into the board or use the serial console:

```bash
ssh root@kr260.local
```

#### Image apps

- Full integration self-test (AXI-Lite `my_module` + Xilinx AXI DMA loopback):

  ```bash
  mpsoc-hello selftest --dma-dev /dev/mpsoc_dma
  ```

  Expected: `PASS: AXI-Lite write/read/verify`,
  `PASS: AXI-DMA stream loopback write/read/verify`, `RESULT: PASS`.

#### Module apps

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

#### Xilinx IP apps

- Xilinx AXI DMA stream loopback only (uses the `mpsoc_dma` kernel driver):

  ```bash
  mpsoc-hello --dma-only --dma-dev /dev/mpsoc_dma --size 4096
  ```

  Expected: `PASS: AXI-DMA stream loopback write/read/verify`,
  `RESULT: PASS`.

### Webserver
* The Yocto build features a webserver service
* The webserver accesses pl registers via the devicetree
* The web page allows interaction with registers in the pl
```text
http://kr260.local:8080/
```

![mpsoc-webserver GUI](webserver.png)

To verify the API from the host:

```bash
curl http://kr260.local:8080/api/info
```

Expected JSON includes `"magic_ok": true` and `"ok": true`.

## Applications

This repo treats PS software and PL RTL as one product. Modules are split
across `mpsoc/pl/modules/<module>/` (RTL, simulation, DT overlay) and
`mpsoc/ps/modules/<module>/` (metadata, reusable `sw/python`/`sw/cpp` libraries,
tests, scripts); images under `mpsoc/ps/images/<image>/` compose those modules
and own integration apps/services used to prove Linux <-> PL connectivity.

- [DMA tests](apps_dma.md) — `mpsoc-hello` AXI-Lite/DMA self-test and the
  `mpsoc-dma` kernel module used for the DMA stream loopback.
- [Webserver](apps_webserver.md) — `mpsoc-webserver` browser GUI and Python
  register helpers for the `my_module` AXI-Lite registers.

Both are packaged by the common `meta-mpsoc` Yocto layer and installed into the
image built by `build_yocto_project <target>`. Integration app sources live under
`mpsoc/ps/images/<image>/sw/app/` (for example `mpsoc-hello` uses the module C++
library from `ps/modules/my_module/sw/cpp`); reusable module SW lives under
`mpsoc/ps/modules/<module>/sw/`. The shared webserver loads the module descriptor
(`module.json`) and adapter dynamically via `module_registry.py`.

## DMA tests (`mpsoc-hello` / `mpsoc-dma`)

The DMA test proves that the PS can move data through the PL AXI DMA in simple
mode using a stream loopback:

```text
DDR -> AXI DMA MM2S -> AXI-Stream loopback -> AXI DMA S2MM -> DDR
```

### Components

| Component | Location | Installed as |
| --- | --- | --- |
| Userspace self-test (C++) | `mpsoc/ps/images/mpsoc_0_top/sw/app/mpsoc-hello.cpp` | `/usr/bin/mpsoc-hello` |
| Module C++ library | `mpsoc/ps/modules/my_module/sw/cpp/` (`my_module.hpp` + `my_module.cpp`) | reused by `mpsoc-hello` for AXI-Lite discovery/UIO/register selftest |
| DMA helper kernel module | `mpsoc/ps/common/apps/mpsoc-dma/mpsoc_dma.c` | `/dev/mpsoc_dma`, autoloaded as `mpsoc_dma` |
| Yocto recipes | `mpsoc/ps/common/meta-mpsoc/recipes-apps/mpsoc-hello/` and `recipes-kernel/mpsoc-dma/` | included via `IMAGE_INSTALL` |

### Hardware requirements

The running device tree must contain the PL nodes from the same XSA as the
bitstream:

- AXI-Lite register block node (`my_module@...`, compatible
  `xlnx,my-module*`); `mpsoc-hello` uses the `my_module` C++ library to read its
  `reg` property and optional `xlnx,num-regs` from `/proc/device-tree` and map
  it through UIO (with `/dev/mem` fallback).
- AXI DMA node (`dma@...`, compatible `xlnx,axi-dma-7.1` or
  `xlnx,axi-dma-1.00.a`); the `mpsoc_dma` module reads its `reg` property from
  the device tree to find the DMA base address.

For debugging or old DTBs, overrides still work:

- `mpsoc-hello --reg-base <addr> --reg-count <n>` (AXI-Lite override)
- `mpsoc_dma` module parameter `dma_base=0x...` (DMA override)
- `mpsoc-hello --dma-dev <path>` (default `/dev/mpsoc_dma`)

The target profile's `MPSOC_AXI_LITE_BASE`/`MPSOC_DMA_BASE` values are no longer
passed by the normal host helper; they remain fallback/debug defaults.

The KR260 PL design puts the AXI DMA in simple mode with 64-bit MM/stream
widths, loops `M_AXIS_MM2S` directly into `S_AXIS_S2MM`, and maps the DMA DDR
master path through PS `S_AXI_HP0_FPD`.

### Run from the host

```bash
source setupProj.sh
hello kr260
## if the board uses a different/DHCP address:
MPSOC_BOARD_IP=192.168.1.170 hello kr260
```

This SSHes to the board and runs the installed self-test; AXI-Lite and DMA
addresses are discovered from the device tree.

### Run on the board

```bash
mpsoc-hello selftest --dma-dev /dev/mpsoc_dma
```

Useful options:

```text
mpsoc-hello --help
mpsoc-hello --device-tree /proc/device-tree
mpsoc-hello --axi-only --reg-base 0x80020000 --reg-count 8   # fallback override
mpsoc-hello --dma-only --dma-dev /dev/mpsoc_dma --size 4096
```

Expected successful output ends with:

```text
PASS: AXI-Lite write/read/verify
PASS: AXI-DMA stream loopback write/read/verify
RESULT: PASS
```

### What the DMA test does

- Allocates a userspace buffer of `--size` bytes (default 4096, must be greater
  than zero and at most 1 MiB).
- Fills it with a deterministic byte pattern.
- Calls the `MPSOC_DMA_IOC_LOOPBACK` ioctl on `/dev/mpsoc_dma`.
- The kernel module:
  - Validates the request size (must be an 8-byte multiple, 1 byte..1 MiB).
  - Allocates coherent DMA source/destination buffers with
    `dma_alloc_coherent`.
  - Copies the userspace input into the source buffer.
  - Resets and starts S2MM then MM2S channels.
  - Splits transfers into chunks up to 16376 bytes (`(1 << 14) - 8`) and polls
    both channel status registers with a 2-second timeout per chunk.
  - Copies the received destination buffer back to userspace and returns a
    status code (`0` OK, `1` timeout, `2` hardware error, `3` bad state).
- Userspace verifies every byte of the returned buffer matches the pattern.

### Debugging

Check the module and device:

```bash
ssh root@<board-ip> "ls -l /dev/mpsoc_dma; dmesg | grep mpsoc_dma"
```

If the module did not autoload:

```bash
ssh root@<board-ip> "modprobe mpsoc_dma"
## fallback override if the device tree lacks the DMA node:
ssh root@<board-ip> "modprobe mpsoc_dma dma_base=0x80030000"
```

Common failures:

- **`/dev/mpsoc_dma` missing**: the module failed to load or the image is old
  (rebuild/flash the image). Check `dmesg`.
- **AXI-Lite node not found**: the DTB is missing the `my_module`
  node (or the overlay was not bundled). Rebuild the DTB/bitstream from the
  same XSA, or fall back with `mpsoc-hello --axi-only --reg-base 0x80020000
  --reg-count 8`.
- **AXI-Lite magic check fails**: wrong/stale PL bitstream or DTB; rebuild the
  XSA, PL bitstream, boot firmware, and device tree from the same build.
- **DMA node not found or DMA timeout**: verify the DT has the AXI DMA node,
  the PL has the DMA at the configured base, `S_AXI_HP0_FPD` is connected, and
  the bitstream matches the device tree. Check `dmesg` for the DT node/base
  printed by `mpsoc_dma` and its `MM2S_DMASR`/`S2MM_DMASR` dump.
- **Size errors**: use a size that is a multiple of 8 bytes and no larger than
  1 MiB; the default 4096 bytes is safe.

## Webserver (`mpsoc-webserver`)

The shared webserver provides a browser GUI and JSON API to read and write
module registers from Linux. It is generic: `module_registry.py` discovers the
installed module descriptor (`module.json`) and loads the matching module
Python adapter/library, rather than hardcoding module metadata in the server.

### Components

| Component | Location | Installed as |
| --- | --- | --- |
| Module descriptor | `mpsoc/ps/modules/my_module/module.json` | `/usr/share/mpsoc/modules/my_module/` |
| Register library | `mpsoc/ps/modules/my_module/sw/python/my_module.py` | `/usr/lib/mpsoc-python/` |
| Shared module registry | `mpsoc/ps/python/module_registry.py` | `/usr/lib/mpsoc-python/` |
| Webserver + API | `mpsoc/ps/python/webserver.py` | `/usr/bin/mpsoc-webserver` |
| Browser GUI | `mpsoc/ps/python/static/` | `/usr/lib/mpsoc-python/static/` |
| CLI register test | `mpsoc/ps/modules/my_module/sw/tests/test_my_module.py` | `/usr/bin/test-my-module` |
| DT overlay | `mpsoc/pl/modules/my_module/my_module.dtso` | built to `my_module.dtbo`; bundled into `system.dtb` |
| Yocto recipe | `mpsoc/ps/common/meta-mpsoc/recipes-apps/mpsoc-webserver/` | `mpsoc-webserver` package + systemd unit |

The image enables and starts `mpsoc-webserver.service` automatically on TCP
port 8080. It runs as root because it needs `/dev/mem` access to the PL
registers.

### Register discovery

The module Python library (`mpsoc/ps/modules/my_module/sw/python/my_module.py`)
reads `module.json` for its register map/interface and discovers the block by
scanning `/proc/device-tree` for:

- Node name prefix `my_module` or legacy `mpsoc_axi_regs`, or
- Compatible strings `xlnx,my-module*` or `xlnx,mpsoc-axi-regs*`.

The XSA device-tree generator creates the node; the module overlay
`mpsoc/pl/modules/my_module/my_module.dtso` is generated from `module.json` plus
the board profile base/size (`MPSOC_AXI_LITE_BASE`/`SIZE`) and bundled into the
final board DTB by the `meta-mpsoc` `device-tree` bbappend. The base address and
size come from the node's `reg` property. Register count defaults to 9 from
`module.json` (the VHDL `NUM_REGS` constant, validated by `module_meta.py`);
override it with `--count` or the optional `xlnx,num-regs` device-tree property.

Register map:

| Index | Offset | Access | Meaning |
| --- | --- | --- | --- |
| 0 | `0x00` | read-only | Block magic `0x4D50534F` |
| 1..7 | `0x04`..`0x1C` | read/write | 32-bit scratch registers with internal readback |
| 8 | `0x20` | read/write | Free-running loadable 32-bit counter |

### Open the GUI

Service status and URL:

```bash
ssh root@<board-ip> "systemctl status mpsoc-webserver --no-pager"
```

Then browse to:

```text
http://<board-ip>:8080/
```

Use `http://`, not `https://`. From the host:

```bash
source setupProj.sh
MPSOC_BOARD_IP=192.168.1.170 webserver kr260 --open
```

The GUI shows the base address, register count, magic value, and a table of all
registers with current values, hex/decimal input boxes, and write buttons.

### Host helpers

```bash
webserver kr260                  # print the URL
webserver kr260 --open           # open with xdg-open
webserver_restart kr260          # restart the service over SSH
webserver_test kr260             # run test-my-module over SSH
```

### Command-line test

On the board:

```bash
test-my-module
## optional fallback if the DTB lacks the node:
test-my-module --base 0x80020000 --count 9
```

This reads the device tree (or uses `--base` fallback), checks the magic
register, writes several patterns to each writable register, verifies readback,
restores the original values, and prints `RESULT: PASS` or `RESULT: FAIL`.
`webserver_test <target>` runs `test-my-module` on the board
without overriding the device-tree base/count.

### HTTP API

| Method | Path | Description |
| --- | --- | --- |
| `GET` | `/` | Browser GUI |
| `GET` | `/static/...` | GUI static assets |
| `GET` | `/api/info` | Base address, node path, count, magic status |
| `GET` | `/api/registers` | Info plus current value of every register |
| `POST` | `/api/registers/<index>` | Write a register; body `{"value": "0x12345678"}` or `{"value": 42}` |

Example:

```bash
curl http://192.168.1.170:8080/api/info
curl -X POST -H 'Content-Type: application/json' \
  -d '{"value":"0x12345678"}' \
  http://192.168.1.170:8080/api/registers/1
```

Register 0 is read-only and writes to it return HTTP 400. Writes read the
register back and report a mismatch as an error.

### Local GUI testing without hardware

The server supports an in-memory simulated register block:

```bash
PYTHONPATH=mpsoc/ps/modules/my_module/sw/python python3 mpsoc/ps/python/mpsoc_webserver.py --simulate --host 127.0.0.1 --port 8080
python3 mpsoc/ps/modules/my_module/sw/tests/test_my_module.py --simulate
```

### Debugging

Check the listener and logs:

```bash
ssh root@<board-ip> "journalctl -u mpsoc-webserver -n 50 --no-pager"
curl -v http://<board-ip>:8080/api/info
```

Common failures:

- **Browser cannot connect, but `curl` works**: use `http://` explicitly and
  include `:8080`; Firefox may try HTTPS. Confirm the board's current IP
  (`getent hosts k26-smk-kr` can return multiple/stale addresses).
- **`mpsoc-webserver` not found or service missing**: the board is still running
  an older root filesystem. Reflash the `.wic` with `sd <target>` or
  install the new `mpsoc-webserver` package.
- **Device tree node not found**: the running DTB is old or the overlay was not
  bundled; rebuild the XSA, DTB, and bitstream from the same design, or run
  with `--base 0x80020000 --count 9` as a fallback.
- **Magic mismatch**: the PL is not programmed with the matching bitstream.
- **No permission/`/dev/mem` error**: the service should run as root; verify
  the systemd unit and that `/dev/mem` exists.

The webserver has no authentication and can write PL registers; only expose it
on a trusted development network.

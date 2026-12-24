# Webserver (`mpsoc-webserver`)

The webserver provides a browser GUI and JSON API to read and write the
`example_vhdl_module` AXI4-Lite registers from Linux.

## Components

| Component | Location | Installed as |
| --- | --- | --- |
| Shared register library | `mpsoc/ps/python/example_vhdl_module.py` | `/usr/lib/mpsoc-python/` |
| Webserver + API | `mpsoc/ps/python/mpsoc_webserver.py` | `/usr/bin/mpsoc-webserver` |
| Browser GUI | `mpsoc/ps/python/static/` | `/usr/lib/mpsoc-python/static/` |
| CLI register test | `mpsoc/ps/python/test_example_vhdl_module.py` | `/usr/bin/test-example-vhdl-module` |
| DT overlay | `mpsoc/pl/common/dts/example_vhdl_module.dtso` | built to `example_vhdl_module.dtbo`; bundled into `system.dtb` + `/boot/devicetree/` |
| UIO modprobe config | `mpsoc/ps/common/meta-mpsoc/recipes-kernel/mpsoc-uio/` | `/etc/modprobe.d/uio_pdrv_genirq.conf` |
| Yocto recipe | `mpsoc/ps/common/meta-mpsoc/recipes-apps/mpsoc-webserver/` | `mpsoc-webserver` package + systemd unit |

The image enables and starts `mpsoc-webserver.service` automatically on TCP
port 8080. It accesses PL registers through the UIO device node (`/dev/uioN`,
bound by `uio_pdrv_genirq` from the device tree); `/dev/mem` remains available
only as the `--devmem` debug fallback. The service runs as root because
`/dev/uioN` is root-owned unless a udev rule grants access.

## Register discovery

The Python helpers locate the block using two pieces:

- The UIO device node: scans `/sys/class/uio/uio*/name` for the
  `linux,uio-name = "example_vhdl_module"` property (set by the shared
  overlay), then maps `/dev/uioN`. This is the default path; there is no
  arbitrary physical-memory mapping.
- Device-tree metadata under `/proc/device-tree` for the register count
  (`xlnx,num-regs`) and display/base information, matching node name
  `example_vhdl_module` or legacy `mpsoc_axi_regs` or compatible
  `xlnx,example-vhdl-module*` / `xlnx,mpsoc-axi-regs*`.

The XSA device-tree generator creates the node; the shared overlay
`mpsoc/pl/common/dts/example_vhdl_module.dtso` adds `compatible = ..., "generic-uio"`,
`linux,uio-name = "example_vhdl_module"`, and the register metadata
(`xlnx,num-regs = <9>`), and is bundled into the final board DTB by the
`meta-mpsoc` `device-tree` bbappend. `uio_pdrv_genirq` is configured with
`of_id=generic-uio` by the `mpsoc-uio` recipe. Register count defaults to 9
(the VHDL `NUM_REGS` constant); override it with `--count` or the optional
`xlnx,num-regs` device-tree property. Pass `--devmem` to force the old
`/dev/mem` path for debugging on an image without UIO configured.

Register map:

| Index | Offset | Access | Meaning |
| --- | --- | --- | --- |
| 0 | `0x00` | read-only | Block magic `0x4D50534F` |
| 1..7 | `0x04`..`0x1C` | read/write | 32-bit scratch registers with internal readback |
| 8 | `0x20` | read/write | Free-running 32-bit counter; write loads a new value |

## Open the GUI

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
MPSOC_BOARD_IP=192.168.1.170 mpsoc_webserver kr260 --open
```

The GUI shows the base address, register count, magic value, a table of all
registers with current values, hex/decimal input boxes, and write buttons, plus
a dedicated **Counter register** section that displays the live counter value,
lets you load a new value, and has Read once / Auto refresh controls.

## Host helpers

```bash
mpsoc_webserver kr260                  # print the URL
mpsoc_webserver kr260 --open           # open with xdg-open
mpsoc_webserver_restart kr260          # restart the service over SSH
mpsoc_webserver_test kr260             # run test-example-vhdl-module over SSH
```

## Command-line test

On the board:

```bash
test-example-vhdl-module
# optional debug fallback if UIO is unavailable or the DTB lacks the node:
test-example-vhdl-module --devmem --base 0x80020000 --count 9
```

This locates the UIO device via `/sys/class/uio` and the metadata from the
device tree (or uses the `--devmem --base` fallback), checks the magic register,
writes several patterns to each scratch register, verifies readback, loads the
counter and checks that it increments, restores the original values, and prints
`RESULT: PASS` or `RESULT: FAIL`.
`mpsoc_webserver_test <target>` runs `test-example-vhdl-module` on the board
without overriding the device-tree base/count.

## HTTP API

| Method | Path | Description |
| --- | --- | --- |
| `GET` | `/` | Browser GUI |
| `GET` | `/static/...` | GUI static assets |
| `GET` | `/api/info` | Base address, node path, count, magic status, backend source (e.g. `uio:/dev/uio0`) |
| `GET` | `/api/registers` | Info plus current value of every register |
| `POST` | `/api/registers/<index>` | Write a register; body `{"value": "0x12345678"}` or `{"value": 42}` |

Example:

```bash
curl http://192.168.1.170:8080/api/info
curl -X POST -H 'Content-Type: application/json' \
  -d '{"value":"0x12345678"}' \
  http://192.168.1.170:8080/api/registers/1
```

Register 0 is read-only and writes to it return HTTP 400. Writes to scratch
registers read the value back and report a mismatch as an error. Writes to the
counter register (index 8) load the counter; the response includes `loaded` /
`loaded_hex` and the first readback value (which may already have incremented).

## Local GUI testing without hardware

The server supports an in-memory simulated register block:

```bash
python3 mpsoc/ps/python/mpsoc_webserver.py --simulate --host 127.0.0.1 --port 8080
python3 mpsoc/ps/python/test_example_vhdl_module.py --simulate
```

## Debugging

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
  an older root filesystem. Reflash the `.wic` with `mpsoc_sd <target>` or
  install the new `mpsoc-webserver` package.
- **Device tree node not found**: the running DTB is old or the overlay was not
  bundled; rebuild the XSA, DTB, and bitstream from the same design, or run
  with `--base 0x80020000 --count 9` as a `/dev/mem` fallback.
- **Magic mismatch**: the PL is not programmed with the matching bitstream.
- **UIO device not found / `source` says `devmem`**: the image lacks the
  `mpsoc-uio` modprobe config or `uio_pdrv_genirq`, or the DTB lacks
  `generic-uio`. Re-run `mpsoc_configure kr260` and `mpsoc_yocto_build kr260`,
  power-cycle, and check `ls /sys/class/uio` and `cat /sys/class/uio/uio*/name`.
  For an immediate debug workaround use `mpsoc-webserver --devmem`.
- **No permission/UIO or `/dev/mem` error**: the service should run as root or
  `/dev/uioN` needs a udev rule; verify the systemd unit and device nodes.

The webserver has no authentication and can write PL registers; only expose it
on a trusted development network.

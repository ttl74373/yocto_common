# Webserver (`mpsoc-webserver`)

The shared webserver provides a browser GUI and JSON API to read and write
module registers from Linux. It is generic: `module_registry.py` discovers the
installed module descriptor (`module.json`) and loads the matching module
Python adapter/library, rather than hardcoding module metadata in the server.

## Components

| Component | Location | Installed as |
| --- | --- | --- |
| Module descriptor | `mpsoc/modules/my_module/module.json` | `/usr/share/mpsoc/modules/my_module/` |
| Register library | `mpsoc/modules/my_module/sw/python/my_module.py` | `/usr/lib/mpsoc-python/` |
| Shared module registry | `mpsoc/ps/python/module_registry.py` | `/usr/lib/mpsoc-python/` |
| Webserver + API | `mpsoc/ps/python/mpsoc_webserver.py` | `/usr/bin/mpsoc-webserver` |
| Browser GUI | `mpsoc/ps/python/static/` | `/usr/lib/mpsoc-python/static/` |
| CLI register test | `mpsoc/modules/my_module/sw/tests/test_my_module.py` | `/usr/bin/test-my-module` |
| DT overlay | `mpsoc/modules/my_module/my_module.dtso` | built to `my_module.dtbo`; bundled into `system.dtb` |
| Yocto recipe | `mpsoc/ps/common/meta-mpsoc/recipes-apps/mpsoc-webserver/` | `mpsoc-webserver` package + systemd unit |

The image enables and starts `mpsoc-webserver.service` automatically on TCP
port 8080. It runs as root because it needs `/dev/mem` access to the PL
registers.

## Register discovery

The module Python library (`mpsoc/modules/my_module/sw/python/my_module.py`)
reads `module.json` for its register map/interface and discovers the block by
scanning `/proc/device-tree` for:

- Node name prefix `my_module` or legacy `mpsoc_axi_regs`, or
- Compatible strings `xlnx,my-module*` or `xlnx,mpsoc-axi-regs*`.

The XSA device-tree generator creates the node; the module overlay
`mpsoc/modules/my_module/my_module.dtso` is generated from `module.json` plus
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

The GUI shows the base address, register count, magic value, and a table of all
registers with current values, hex/decimal input boxes, and write buttons.

## Host helpers

```bash
mpsoc_webserver kr260                  # print the URL
mpsoc_webserver kr260 --open           # open with xdg-open
mpsoc_webserver_restart kr260          # restart the service over SSH
mpsoc_webserver_test kr260             # run test-my-module over SSH
```

## Command-line test

On the board:

```bash
test-my-module
# optional fallback if the DTB lacks the node:
test-my-module --base 0x80020000 --count 9
```

This reads the device tree (or uses `--base` fallback), checks the magic
register, writes several patterns to each writable register, verifies readback,
restores the original values, and prints `RESULT: PASS` or `RESULT: FAIL`.
`mpsoc_webserver_test <target>` runs `test-my-module` on the board
without overriding the device-tree base/count.

## HTTP API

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

## Local GUI testing without hardware

The server supports an in-memory simulated register block:

```bash
PYTHONPATH=mpsoc/modules/my_module/sw/python python3 mpsoc/ps/python/mpsoc_webserver.py --simulate --host 127.0.0.1 --port 8080
python3 mpsoc/modules/my_module/sw/tests/test_my_module.py --simulate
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
  with `--base 0x80020000 --count 9` as a fallback.
- **Magic mismatch**: the PL is not programmed with the matching bitstream.
- **No permission/`/dev/mem` error**: the service should run as root; verify
  the systemd unit and that `/dev/mem` exists.

The webserver has no authentication and can write PL registers; only expose it
on a trusted development network.

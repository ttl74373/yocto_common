# Webserver (`mpsoc-webserver`)

The webserver provides a browser GUI and JSON API to read and write PL module
registers from Linux. It is generic: `module_registry.py` discovers the
installed module descriptor (`module.json`) and loads the matching module
Python adapter/library, rather than hardcoding module metadata in the server.
It is useful because it (1) creates a simple GUI for PL/SW applications and
(2) works on any platform, including a simulated host backend with no board.

The webserver source is maintained as a self-contained software module under
`mpsoc/ps/modules/webserver/`; see
[mpsoc/ps/modules/webserver/README.md](../mpsoc/ps/modules/webserver/README.md)
and its [architecture docs](../mpsoc/ps/modules/webserver/docs/architecture.md)
for detailed component diagrams.

## Major subcomponents

| Component | Location | Installed as |
| --- | --- | --- |
| Shared browser shell | `mpsoc/ps/modules/webserver/static/index.html`, `app.js`, `style.css` | `/usr/lib/mpsoc-python/static/` |
| Module index GUI | `mpsoc/ps/modules/webserver/static/modules.html`, `modules.js` | `/usr/lib/mpsoc-python/static/` |
| Module-owned UI | `mpsoc/ps/modules/my_module/sw/web/` (`app.js`, `style.css`, `pages/counter.html`) | `/usr/share/mpsoc/modules/my_module/web/` |
| Webserver + HTTP/JSON API | `mpsoc/ps/modules/webserver/mpsoc_webserver.py` | `/usr/lib/mpsoc-python/mpsoc_webserver.py`; launcher `/usr/bin/mpsoc-webserver` |
| Shared module registry | `mpsoc/ps/modules/webserver/module_registry.py` | `/usr/lib/mpsoc-python/` |
| Host tests | `mpsoc/ps/modules/webserver/tests/test_webserver.py` | host only |
| Module descriptor | `mpsoc/contracts/my_module/module.json` | `/usr/share/mpsoc/modules/my_module/` |
| Register library/adapter | `mpsoc/ps/modules/my_module/sw/python/my_module.py` | `/usr/lib/mpsoc-python/` |
| CLI register test | `mpsoc/ps/modules/my_module/sw/tests/test_my_module.py` | `/usr/bin/test-my-module` |
| DT overlay | `mpsoc/contracts/my_module/my_module.dtso` | built to `my_module.dtbo`; bundled into `system.dtb` |
| Yocto recipe | `mpsoc/ps/common/meta-mpsoc/recipes-apps/mpsoc-webserver/` | `mpsoc-webserver` package + systemd unit |
| Host helpers | `mpsoc/ps/common/scripts/webserver.sh` | host only |

The image enables and starts `mpsoc-webserver.service` automatically on TCP
port 8080. It runs as root because it needs UIO or `/dev/mem` access to the PL
registers.

## Architecture at a glance

```mermaid
flowchart LR
    B["Browser\nindex.html + app.js + style.css"] -->|"HTTP :8080\n/api/info\n/api/registers\nPOST /api/registers/N"| H["mpsoc_webserver.py\nRegisterRequestHandler"]
    H --> S["WebServerState\nlock + register JSON"]
    S --> K["RegisterBank"]
    K --> BE["UioBackend / DevMemBackend /\nSimulatedBackend"]
    BE -->|"/dev/uioN or /dev/mem"| PL["PL AXI4-Lite register block"]
    R["module_registry.py"] -->|"select module.json"| H
    D["/proc/device-tree\nnode + reg + xlnx,num-regs"] --> A["module adapter\nmy_module.py"]
    SY["/sys/class/uio/uioN/name"] --> A
    A --> K
```

## How it talks to the device tree

```mermaid
sequenceDiagram
    participant W as mpsoc_webserver.py
    participant R as module_registry.py
    participant A as my_module.py
    participant DT as /proc/device-tree
    participant U as /sys/class/uio + /dev/uioN
    participant PL as PL registers

    W->>R: select_module_descriptor()
    R-->>W: module.json (name, compatible, uio_name, registers)
    W->>A: import adapter by module name
    W->>A: make_register_bank()
    A->>DT: find node by name prefix / compatible
    A->>DT: read reg cells + xlnx,num-regs
    A->>U: find uioN whose name matches module
    A->>U: mmap /dev/uioN map 0
    W->>A: read/write register index
    A->>PL: 32-bit MMIO access
```

The XSA device-tree generator creates the PL node; the module overlay
`mpsoc/contracts/my_module/my_module.dtso` is generated from `module.json` plus
the board profile base/size (`MPSOC_AXI_LITE_BASE`/`SIZE`) and bundled into the
final board DTB by the `meta-mpsoc` `device-tree` bbappend. The base address and
size come from the node's `reg` property. Register count defaults to 9 from
`module.json` (the VHDL `NUM_REGS` constant, validated by `module_meta.py`);
override it with `--count` or the optional `xlnx,num-regs` device-tree property.

The adapter discovers the block by scanning `/proc/device-tree` for:

- Node name prefix `my_module` or legacy `mpsoc_axi_regs`, or
- Compatible strings `xlnx,my-module*` or `xlnx,mpsoc-axi-regs*`.

It then prefers UIO (`/sys/class/uio/uio*/name` match, `mmap` on `/dev/uioN`)
and falls back to `/dev/mem` only when UIO is unavailable or `--devmem` is
passed. See
[mpsoc/ps/modules/webserver/docs/device-tree.md](../mpsoc/ps/modules/webserver/docs/device-tree.md)
for the full flow.

## How it is added with Yocto

```mermaid
flowchart LR
    SRC["ps/modules/webserver/\nserver + registry + static"] --> REC["meta-mpsoc\nmpsoc-webserver_1.0.bb"]
    MOD["contracts/my_module/\nmodule.json\nps/modules/my_module/sw/python"] --> REC
    SVC["mpsoc-webserver.service"] --> REC
    SYS["systems/mpsoc_demo/system.conf\nMPSOC_SYSTEM_PACKAGES"] --> CONF["mpsoc-common.conf.in\nIMAGE_INSTALL"]
    REC --> PKG["mpsoc-webserver package"]
    PKG --> ROOTFS["rootfs:\n/usr/lib/mpsoc-python\n/usr/bin/mpsoc-webserver\n/usr/share/mpsoc/modules\nsystemd unit"]
    CONF --> ROOTFS
```

The recipe installs the server, registry, static assets, module adapter, and
CLI wrapper, and enables `mpsoc-webserver.service`. Details are in
[mpsoc/ps/modules/webserver/docs/yocto.md](../mpsoc/ps/modules/webserver/docs/yocto.md).

## Register map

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
MPSOC_BOARD_IP=192.168.1.170 webserver kr260 --open
```

The GUI shows a module index at `/modules/`, then per-module pages with the base
address, register count, magic value, generic register table, and any
module-owned pages/sections. Modules declare their UI in `module.json` (`ui`
metadata) and keep fragments/assets in `sw/web/`; `my_module` owns the Counter
page there.

## Host helpers

```bash
webserver kr260                  # print the URL
webserver kr260 --open           # open with xdg-open
webserver_restart kr260          # restart the service over SSH
webserver_test kr260             # run test-my-module over SSH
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
`webserver_test <target>` runs `test-my-module` on the board
without overriding the device-tree base/count.

## HTTP API

| Method | Path | Description |
| --- | --- | --- |
| `GET` | `/` | Default module's browser GUI |
| `GET` | `/modules/` | Module index page |
| `GET` | `/modules/<name>/` | Module-specific page with module pages/sections |
| `GET` | `/modules/<name>/ui/<path>` | Module-owned UI assets/fragments |
| `GET` | `/static/...` | Shared GUI static assets |
| `GET` | `/api/modules` | Module list + UI metadata |
| `GET` | `/api/modules/<name>/info` | Base address, node path, count, magic status |
| `GET` | `/api/modules/<name>/registers` | Info plus current value of every register |
| `POST` | `/api/modules/<name>/registers/<index>` | Write a module register |
| `GET` | `/api/info`, `/api/registers` | Legacy default-module aliases |
| `POST` | `/api/registers/<index>` | Legacy default-module write |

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
PYTHONPATH=mpsoc/ps/modules/my_module/sw/python \
  python3 mpsoc/ps/modules/webserver/mpsoc_webserver.py \
  --simulate --host 127.0.0.1 --port 8080
python3 mpsoc/ps/modules/my_module/sw/tests/test_my_module.py --simulate
python3 -m unittest discover -s mpsoc/ps/modules/webserver/tests -v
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

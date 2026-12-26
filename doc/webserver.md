# Webserver (`mpsoc-webserver`)

The shared webserver provides a browser GUI and JSON API to read and write
module registers from Linux. It is generic: `module_registry.py` discovers the
installed module descriptor (`module.json`) and loads the matching module
Python adapter/library, rather than hardcoding module metadata in the server.

The current example exposes the `my_module` AXI4-Lite register block in the PL:
a read-only magic register, seven scratch registers, and a free-running loadable
counter.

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
port 8080. It runs as root because it needs UIO or `/dev/mem` access to the PL
registers.

## Block diagram

```mermaid
flowchart LR
    subgraph Browser["Browser (host or board)"]
        GUI["index.html + app.js + style.css"]
    end

    subgraph Server["mpsoc-webserver process (board Linux)"]
        HTTP["mpsoc_webserver.py<br/>ThreadingHTTPServer<br/>RegisterRequestHandler"]
        STATE["WebServerState<br/>RegisterBank + lock"]
        REG["module_registry.py<br/>select_module_descriptor()"]
        ADAPTER["my_module.py adapter<br/>RegisterBank / make_register_bank()"]
        UIO["UioBackend<br/>/dev/uioN map0 mmap"]
        DEVMEM["DevMemBackend<br/>/dev/mem mmap (fallback)"]
        SIM["SimulatedBackend<br/>in-memory (--simulate)"]
    end

    subgraph Kernel["Linux kernel"]
        DT["/proc/device-tree<br/>my_module@80020000"]
        UIO_DRV["uio_pdrv_genirq<br/>of_id=generic-uio"]
        SYSFS["/sys/class/uio/uioN/name"]
    end

    subgraph PL["FPGA fabric (PL)"]
        RTL["my_module.vhd<br/>AXI4-Lite slave registers"]
    end

    GUI -->|"HTTP GET/POST + JSON"| HTTP
    HTTP --> STATE
    STATE --> ADAPTER
    HTTP --> REG
    REG -->|"module.json"| ADAPTER
    ADAPTER --> UIO
    ADAPTER --> DEVMEM
    ADAPTER --> SIM
    ADAPTER -->|"scan node + reg + xlnx,num-regs"| DT
    ADAPTER -->|"scan name"| SYSFS
    UIO_DRV --> SYSFS
    DT --> UIO_DRV
    UIO -->|"AXI4-Lite read/write"| RTL
    DEVMEM -->|"AXI4-Lite read/write"| RTL
```

## Data flow: webpage to PL register

```mermaid
sequenceDiagram
    participant User
    participant Browser as Browser GUI (index.html / app.js)
    participant Server as mpsoc_webserver.py
    participant Bank as RegisterBank (my_module.py)
    participant Backend as UioBackend / DevMemBackend
    participant PL as my_module RTL (AXI4-Lite registers)

    User->>Browser: Click Refresh / Write / Load counter
    Browser->>Server: GET /api/registers<br/>or POST /api/registers/:index {"value": ...}
    Server->>Server: Parse path/body, validate index and 32-bit value
    Server->>Bank: read_all() or write(index, value)
    Bank->>Backend: read(index) / write(index, value)
    Backend->>PL: mmap'd 32-bit load/store at base + index*4
    PL-->>Backend: Register value (or write accepted)
    Backend-->>Bank: 32-bit value
    Bank-->>Server: Register value(s)
    Server->>Server: Build JSON (address, name, kind, value_hex, magic_ok)
    Server-->>Browser: HTTP 200 JSON response
    Browser->>Browser: Update table, counter panel, status/message
```

Notes:

- `GET /api/registers` reads every register and returns block info plus the
  register list.
- `POST /api/registers/<index>` writes one register, reads it back, and returns
  the readback value. Register 0 is read-only and returns HTTP 400.
- The counter register (index 8) keeps counting, so a write returns the loaded
  value and the readback may already be higher; the API reports both `loaded`
  and the current register value.
- A `threading.Lock` in `WebServerState` serializes register access across
  request threads.

## Front-end

The browser GUI is static HTML/CSS/JS served from `mpsoc/ps/python/static/`:

- `index.html` — page layout: connection status, block info cards (base,
  register count, ID/magic, source), counter debug panel, and register table.
- `app.js` — calls `/api/registers` on load and refresh, renders/updates table
  rows, posts writes to `/api/registers/<index>`, handles the counter panel
  (`Read once`, `Load counter`), optional 1-second auto-refresh, and displays
  status/errors. Values accept decimal or `0x...` hex.
- `style.css` — layout and status/message styling.

The GUI shows the base address, register count, magic value, and a table of all
registers with current values, hex/decimal input boxes, and write buttons.
Register 0 is shown read-only; a magic mismatch is highlighted and reported.

## Back-end

`mpsoc/ps/python/mpsoc_webserver.py` is a small `ThreadingHTTPServer`:

- On startup it calls `module_registry.select_module_descriptor()` to find the
  installed `module.json` (from `MPSOC_MODULE_DESCRIPTOR_DIRS`,
  `/usr/share/mpsoc/modules`, or the repo `mpsoc/modules`), then imports the
  module adapter named by the descriptor (`my_module`).
- It builds a `RegisterBank` through the adapter's `make_register_bank()` and
  stores it in `WebServerState` with the resolved base address, source, and DT
  node path.
- `RegisterRequestHandler` serves static files and the JSON API:

| Method | Path | Description |
| --- | --- | --- |
| `GET` | `/` | Browser GUI (`index.html`) |
| `GET` | `/static/...` | GUI static assets |
| `GET` | `/api/info` | Base address, node path, count, magic status, source |
| `GET` | `/api/registers` | Info plus current value of every register |
| `POST` | `/api/registers/<index>` | Write a register; body `{"value": "0x12345678"}` or `{"value": 42}` |

- Writes validate the JSON body, reject register 0, verify the readback matches
  the requested value (except the free-running counter), and return structured
  JSON errors on failure.
- `module.json` supplies the register names, offsets, access, kinds, ID/reset
  value, compatible string, UIO name, and register count. The adapter reads the
  descriptor at runtime; the server does not hardcode module metadata.

## Device tree and PL register access

The webserver does not hardcode the PL base address. It discovers the block
through the Linux device tree and maps it through UIO (with a `/dev/mem`
fallback):

1. **Overlay generation.** `module.json` plus the board profile's
   `MPSOC_AXI_LITE_BASE`/`MPSOC_AXI_LITE_SIZE` generate
   `mpsoc/modules/my_module/my_module.dtso` via
   `mpsoc/ps/common/scripts/module_meta.py render-dt`. The `meta-mpsoc`
   `device-tree.bbappend` compiles it to `my_module.dtbo` and applies it to the
   board DTB, producing a node like:

   ```dts
   my_module@80020000 {
       compatible = "xlnx,my-module-1.0", "generic-uio";
       reg = <0x00 0x80020000 0x00 0x10000>;
       xlnx,num-regs = <9>;
       linux,uio-name = "my_module";
   };
   ```

2. **Node discovery.** `my_module.py` scans `/proc/device-tree` for a node whose
   name starts with `my_module` (or legacy `mpsoc_axi_regs`) or whose
   `compatible` matches `xlnx,my-module*` (or `xlnx,mpsoc-axi-regs*`). It reads
   `reg` (using the parent `#address-cells`/`#size-cells`) for base and size,
   and optional `xlnx,num-regs` for the register count (default from
   `module.json`).

3. **UIO binding.** The node includes `"generic-uio"`. The `mpsoc-uio` recipe
   installs `/etc/modprobe.d/uio_pdrv_genirq.conf` with
   `options uio_pdrv_genirq of_id=generic-uio`, and the image autoloads
   `uio_pdrv_genirq`. Linux binds the node to UIO and exposes:

   ```text
   /sys/class/uio/uioN/name          -> "my_module"
   /sys/class/uio/uioN/maps/map0/size -> mapped register region size
   /dev/uioN                         -> mmap()-able device node
   ```

4. **Mapping.** `my_module.py` scans `/sys/class/uio/uio*/name` for
   `my_module`, opens `/dev/uioN`, and `mmap()`s map 0. Register `index` is at
   byte offset `index * 4`. If no UIO device is found, it falls back to mapping
   `/dev/mem` at the DT base address (`DevMemBackend`); `--devmem` forces that
   fallback.

5. **PL access.** Each 32-bit read/write becomes an AXI4-Lite transaction to the
   `my_module` register block in the PL. The magic register at offset 0
   (`0x4D50534F`) confirms the matching bitstream is programmed.

## Yocto enablement

The webserver is enabled in the image through the common `meta-mpsoc` layer:

- **Recipe:** `mpsoc/ps/common/meta-mpsoc/recipes-apps/mpsoc-webserver/mpsoc-webserver_1.0.bb`
  installs:
  - `mpsoc_webserver.py` and `module_registry.py` into `/usr/lib/mpsoc-python/`
  - the module adapter `my_module.py` and CLI test `test_my_module.py` into
    `/usr/lib/mpsoc-python/`
  - `module.json` into `/usr/share/mpsoc/modules/my_module/`
  - static GUI assets into `/usr/lib/mpsoc-python/static/`
  - wrapper scripts `/usr/bin/mpsoc-webserver` and `/usr/bin/test-my-module`
  - `mpsoc-webserver.service` into the systemd unit directory
- **Systemd unit:** `mpsoc-webserver.service` runs
  `/usr/bin/mpsoc-webserver --host 0.0.0.0 --port 8080` after
  `network-online.target`, restarts on failure, and is enabled by the recipe
  (`SYSTEMD_AUTO_ENABLE`).
- **Image package list:** `mpsoc/systems/mpsoc_demo/system.conf` lists
  `mpsoc-webserver` in `MPSOC_SYSTEM_PACKAGES`; `mpsoc-common.conf.in` renders
  that into `IMAGE_INSTALL` (along with Python 3 and runtime modules).
- **Device tree overlay:** `meta-mpsoc/recipes-bsp/device-tree/device-tree.bbappend`
  compiles the enabled module `.dtso` files and applies them to the board DTB,
  adding the `my_module` node with `xlnx,num-regs` and UIO metadata.
- **UIO driver config:** `meta-mpsoc/recipes-kernel/mpsoc-uio/mpsoc-uio_1.0.bb`
  installs the `uio_pdrv_genirq` modprobe option; `mpsoc-common.conf.in` adds
  `mpsoc-uio` and `kernel-module-uio-pdrv-genirq` to `IMAGE_INSTALL` and
  autoloads `uio_pdrv_genirq`.

## Running, testing, and debugging

Open the GUI:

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

Host helpers:

```bash
webserver kr260                  # print the URL
webserver kr260 --open           # open with xdg-open
webserver_restart kr260          # restart the service over SSH
webserver_test kr260             # run test-my-module over SSH
```

Command-line test on the board:

```bash
test-my-module
# optional fallback if the DTB lacks the node:
test-my-module --base 0x80020000 --count 9
```

This reads the device tree (or uses `--base` fallback), checks the magic
register, writes several patterns to each writable register, verifies readback,
restores the original values, and prints `RESULT: PASS` or `RESULT: FAIL`.

API examples:

```bash
curl http://192.168.1.170:8080/api/info
curl http://192.168.1.170:8080/api/registers
curl -X POST -H 'Content-Type: application/json' \
  -d '{"value":"0x12345678"}' \
  http://192.168.1.170:8080/api/registers/1
```

Local GUI testing without hardware:

```bash
PYTHONPATH=mpsoc/modules/my_module/sw/python \
  python3 mpsoc/ps/python/mpsoc_webserver.py --simulate --host 127.0.0.1 --port 8080
python3 mpsoc/modules/my_module/sw/tests/test_my_module.py --simulate
```

Debugging:

```bash
ssh root@<board-ip> "journalctl -u mpsoc-webserver -n 50 --no-pager"
curl -v http://<board-ip>:8080/api/info
```

Common failures:

- **Browser cannot connect, but `curl` works**: use `http://` explicitly and
  include `:8080`; Firefox may try HTTPS. Confirm the board's current IP
  (`getent hosts k26-smk-kr` can return multiple/stale addresses).
- **`mpsoc-webserver` not found or service missing**: the board is still running
  an older root filesystem. Reflash the `.wic` with `sd <target>` or install the
  new `mpsoc-webserver` package.
- **Device tree node not found**: the running DTB is old or the overlay was not
  bundled; rebuild the XSA, DTB, and bitstream from the same design, or run
  with `--base 0x80020000 --count 9` as a fallback.
- **Magic mismatch**: the PL is not programmed with the matching bitstream.
- **No permission/`/dev/mem` error**: the service should run as root; verify
  the systemd unit and that `/dev/mem` exists.

The webserver has no authentication and can write PL registers; only expose it
on a trusted development network.

See also: [getting started](getting_started.md),
[testing](testing.md), [architecture](architecture.md), and
[`mpsoc/modules/my_module/README.md`](../mpsoc/modules/my_module/README.md).

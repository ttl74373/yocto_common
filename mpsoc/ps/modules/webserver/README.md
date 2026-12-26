# MPSOC Webserver Module

`mpsoc-webserver` is the browser GUI and JSON API for reading and writing
AXI4-Lite registers exposed by MPSOC PL modules. It is intentionally generic:
it discovers an installed module descriptor (`module.json`), loads that
module's Python register adapter, discovers the matching Linux device-tree node,
and maps the register block through UIO (with `/dev/mem` and simulation
fallbacks).

The webserver is maintained as a self-contained software module so its source,
browser assets, host tests, documentation, Yocto packaging notes, and module
proposal live together:

```text
mpsoc/ps/modules/webserver/
  README.md                  this overview
  docs/
    architecture.md          component and internal interconnect diagrams
    device-tree.md           device-tree discovery, UIO and /dev/mem flow
    yocto.md                 Yocto recipe, systemd service and runtime layout
    module-mentality.md      keeping the webserver as a self-contained module
  mpsoc_webserver.py         HTTP server, JSON API, register state and CLI
  module_registry.py         module.json descriptor discovery
  static/
    index.html               browser GUI markup
    app.js                   browser API client and render logic
    style.css                browser GUI styling
  tests/
    test_webserver.py        host unit/integration tests (simulated hardware)
```

Shared packaging stays in the Yocto layer as thin wrappers:

| Purpose | Path |
| --- | --- |
| Yocto recipe | `mpsoc/ps/common/meta-mpsoc/recipes-apps/mpsoc-webserver/mpsoc-webserver_1.0.bb` |
| systemd unit | `mpsoc/ps/common/meta-mpsoc/recipes-apps/mpsoc-webserver/files/mpsoc-webserver.service` |
| Host helpers | `mpsoc/ps/common/scripts/webserver.sh` |
| Module descriptor registry | `mpsoc/ps/modules/webserver/module_registry.py` |
| Register adapter example | `mpsoc/ps/modules/my_module/sw/python/my_module.py` |
| Device-tree overlay example | `mpsoc/contracts/my_module/my_module.dtso` |

## Major subcomponents

1. **Browser frontend** (`static/index.html`, `app.js`, `style.css`)
   - Presents module information, a counter debug panel, and the register table.
   - Reads `/api/info` and `/api/registers`; posts writes to
     `/api/registers/<index>`.
   - Has no hardware knowledge; it renders whatever the backend reports.
2. **HTTP API** (`mpsoc_webserver.py`)
   - Serves the static GUI and JSON endpoints.
   - Validates request bodies, rejects writes to read-only registers and
     out-of-range indices, serializes register access with a lock, and verifies
     readback after writes.
3. **Register state and backends** (`WebServerState` + module adapter)
   - `WebServerState` maps logical register indices to addresses and names.
   - The selected module adapter supplies `RegisterBank` and backends:
     `UioBackend` (preferred), `DevMemBackend` (debug fallback), and
     `SimulatedBackend` (host tests and GUI demos).
4. **Module discovery** (`module_registry.py`)
   - Finds `module.json` descriptors in installed and source module roots.
   - Selects a descriptor via `MPSOC_MODULE_NAME` or the first available module.
   - The webserver imports the matching Python adapter by module name, so it
     never hard-codes one module's register map.
5. **Device-tree contract** (`<module>.dtso`)
   - Supplies base address, size, compatible string, register count, and
     UIO name to Linux and userspace.
6. **Yocto packaging** (`meta-mpsoc` recipe + systemd unit)
   - Installs the Python server, descriptor registry, static assets, CLI
     wrappers, and auto-started service.

## High-level interconnect

```mermaid
flowchart LR
    subgraph Host["Host / Browser"]
        UI["index.html + app.js + style.css"]
    end

    subgraph Target["Linux target"]
        subgraph WS["mpsoc-webserver module"]
            HTTP["RegisterRequestHandler\nHTTP + static serving"]
            STATE["WebServerState\nregister metadata + lock"]
            REG["module_registry.py\nselect module.json"]
            ADAPTER["module Python adapter\n(my_module.py)"]
            BANK["RegisterBank"]
            BACKEND["UioBackend / DevMemBackend /\nSimulatedBackend"]
        end
        DT["/proc/device-tree\nnode compatible + reg + xlnx,num-regs"]
        SYSFS["/sys/class/uio/uioN/name"]
        DEV["/dev/uioN or /dev/mem"]
        SVC["systemd:\nmpsoc-webserver.service"]
    end

    subgraph HW["PL / PS hardware"]
        AXI["AXI4-Lite register block\n(PL)"]
    end

    UI -->|"HTTP GET /api/info\nGET /api/registers\nPOST /api/registers/N"| HTTP
    HTTP --> STATE
    STATE --> BANK
    BANK --> BACKEND
    BACKEND --> DEV
    DEV --> AXI
    DT --> ADAPTER
    SYSFS --> ADAPTER
    REG --> HTTP
    ADAPTER --> STATE
    SVC --> HTTP
    ADAPTER -. "reads" .-> DT
    ADAPTER -. "scans" .-> SYSFS
```

## Per-module pages and sections

Each module can own its UI under `sw/web/` and declare it in `module.json`:

```json
"ui": {
  "title": "my_module Registers",
  "styles": ["style.css"],
  "scripts": ["app.js"],
  "pages": [
    {"id": "counter", "title": "Counter", "fragment": "pages/counter.html"}
  ]
}
```

The webserver:

- serves `/modules/` as a module index and `/modules/<name>/` as a
  module-specific page;
- injects module pages/fragments into the shared page shell and serves module
  assets from `/modules/<name>/ui/<path>` (path traversal is rejected);
- loads module `scripts` after the shared `app.js`; scripts register hooks via
  `window.MpsocUI.register({init, onRefresh, onWrite})`;
- exposes module-scoped JSON at `/api/modules/<name>/...` while keeping legacy
  `/api/info` and `/api/registers` routes for the default module.

The shared UI owns the module list, register table, navigation, and generic
errors. Modules control their own page titles, fragments, styles, and scripts.
`my_module` uses this to own the Counter page previously hardcoded in the shared
frontend.

## Register access sequence

```mermaid
sequenceDiagram
    participant B as Browser
    participant H as RegisterRequestHandler
    participant S as WebServerState
    participant K as RegisterBank
    participant D as Backend (UIO/devmem/sim)

    B->>H: GET /api/registers
    H->>S: registers_json() under lock
    S->>K: read_all()
    K->>D: read(index) for each register
    D-->>K: 32-bit values
    K-->>S: values + writability
    S-->>H: info + register array
    H-->>B: JSON {ok, module, base, registers, ...}

    B->>H: POST /api/registers/3 {"value":"0x1234abcd"}
    H->>H: validate JSON + parse value
    H->>S: write under lock
    S->>K: write(3, value)
    K->>D: write(index, value)
    K->>D: read(index) readback
    D-->>K: readback value
    K-->>S: readback
    S-->>H: register JSON
    H-->>B: JSON {ok, register} or readback mismatch error
```

## Device-tree interaction summary

The webserver does not parse the device tree itself; it delegates that to the
selected module adapter. In the `my_module` example, the adapter:

1. Scans `/proc/device-tree` for a node whose name starts with the module/UIO
   name (`my_module` or legacy `mpsoc_axi_regs`) or whose `compatible` matches
   the module descriptor prefix (`xlnx,my-module`).
2. Reads `reg` using the parent's `#address-cells` / `#size-cells` to obtain
   base and size.
3. Reads optional `xlnx,num-regs` and falls back to `interface.register_count`
   from `module.json`.
4. Finds `/sys/class/uio/uioN/name == my_module`, maps `/dev/uioN` map 0, and
   falls back to `/dev/mem` (or simulation on the host) when needed.

See [docs/device-tree.md](docs/device-tree.md) for the full discovery and UIO
binding sequence.

## Yocto and runtime layout

The `mpsoc-webserver` recipe installs:

- `/usr/lib/mpsoc-python/mpsoc_webserver.py`
- `/usr/lib/mpsoc-python/module_registry.py`
- `/usr/lib/mpsoc-python/static/{index.html,app.js,style.css}`
- `/usr/lib/mpsoc-python/my_module.py` and `test_my_module.py`
- `/usr/share/mpsoc/contracts/my_module/module.json`
- `/usr/bin/mpsoc-webserver` and `/usr/bin/test-my-module` wrappers
- `/lib/systemd/system/mpsoc-webserver.service` (enabled, port 8080)

See [docs/yocto.md](docs/yocto.md) for the packaging diagram.

## Usage

On the board the service starts automatically:

```bash
ssh root@<board-ip> "systemctl status mpsoc-webserver --no-pager"
```

Open `http://<board-ip>:8080/` (use `http://`, not `https://`). From the host:

```bash
source setupProj.sh
MPSOC_BOARD_IP=192.168.1.170 webserver kr260 --open
```

Run locally without hardware:

```bash
PYTHONPATH=mpsoc/ps/modules/my_module/sw/python \
  python3 mpsoc/ps/modules/webserver/mpsoc_webserver.py \
  --simulate --host 127.0.0.1 --port 8080
python3 mpsoc/ps/modules/my_module/sw/tests/test_my_module.py --simulate
```

Host tests:

```bash
python3 -m unittest discover -s mpsoc/ps/modules/webserver/tests -v
```

## Documentation

- [Architecture and internal interconnect](docs/architecture.md)
- [Device-tree discovery and UIO binding](docs/device-tree.md)
- [Yocto packaging and systemd service](docs/yocto.md)
- [Maintaining the webserver as a module](docs/module-mentality.md)
- [User and API guide](../../../doc/apps_webserver.md)

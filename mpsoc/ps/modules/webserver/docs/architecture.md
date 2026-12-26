# Webserver architecture

The webserver is split into a browser frontend, a small HTTP backend, a
module-adapter boundary, and Linux hardware access. The backend is generic over
modules; the adapter owns the device-tree and register semantics for one
module.

## Component view

```mermaid
flowchart TB
    subgraph Browser["Browser frontend (static/)"]
        HTML["index.html\npage structure"]
        JS["app.js\nfetch + render + input parsing"]
        CSS["style.css\nlayout and status styles"]
        HTML --> JS
        CSS --> HTML
    end

    subgraph Backend["HTTP backend (mpsoc_webserver.py)"]
        SRV["ThreadingHTTPServer"]
        HANDLER["RegisterRequestHandler\ndo_GET / do_POST / static files"]
        STATE["WebServerState\nbank, base, source, dt_node, lock"]
        MAKE["make_server()\nselect backend + bind handler"]
        CLI["main()\nargparse + signal handlers"]
        SRV --> HANDLER
        HANDLER --> STATE
        MAKE --> STATE
        CLI --> MAKE
    end

    subgraph Adapter["Module adapter layer"]
        REGISTRY["module_registry.py\ndescriptor discovery"]
        MODJSON["module.json\nregister map + compatible + uio name"]
        ADAPTER["<module> Python adapter\nmy_module.py\nRegisterBank + backends"]
        REGISTRY --> MODJSON
        ADAPTER --> MODJSON
    end

    subgraph Linux["Linux kernel interfaces"]
        DT["/proc/device-tree"]
        UIO["/sys/class/uio/uioN\n/dev/uioN"]
        MEM["/dev/mem"]
    end

    subgraph PL["PL hardware"]
        AXIL["AXI4-Lite register block"]
    end

    JS -->|"JSON over HTTP :8080"| SRV
    CLI -. "imports adapter by module name" .-> REGISTRY
    MAKE --> ADAPTER
    ADAPTER --> DT
    ADAPTER --> UIO
    ADAPTER --> MEM
    UIO --> AXIL
    MEM --> AXIL
```

## Per-module UI routing

```mermaid
flowchart LR
    IDX["/modules/"] --> API["GET /api/modules"]
    IDX --> CARDS["module cards"]
    CARDS --> PAGE["/modules/&lt;name&gt;/"]
    PAGE --> SHELL["shared index.html rendered with
module pages/fragments"]
    PAGE --> ASSETS["/modules/&lt;name&gt;/ui/&lt;path&gt;"]
    SHELL --> JS["shared app.js
+ module scripts/styles"]
    JS --> API2["/api/modules/&lt;name&gt;/info
/api/modules/&lt;name&gt;/registers"]
```

Module UI files are installed under the module's descriptor directory and are
resolved from `module.json` `ui` metadata. The server injects only files inside
that module's web root; fragments are rendered into the page shell and module
scripts register hooks through the shared `window.MpsocUI` context.

## Request handling and locking

`RegisterRequestHandler` serves:

- `/` and `/index.html` -> `static/index.html`
- `/static/<asset>` -> normalized file from the static directory
- `/modules/` -> module index page
- `/modules/<name>/` -> module-specific page composed from module UI metadata
- `/modules/<name>/ui/<path>` -> module-owned static assets/fragments
- `/api/modules` -> module summaries + UI metadata
- `/api/modules/<name>/info` -> module/base/count/magic/source/device-tree node
- `/api/modules/<name>/registers` -> info plus every register's value/metadata
- `POST /api/modules/<name>/registers/<index>` -> validated write with readback
- legacy `/api/info`, `/api/registers`, `POST /api/registers/<index>` -> default module

All register reads and writes take `WebServerState.lock` because
`ThreadingHTTPServer` serves requests concurrently and hardware register access
must be serialized. Register 0 is the read-only magic identifier; writes to it
return HTTP 400. A normal register write reads the register back and returns an
error if readback does not match. Counter writes are treated as a load operation
and return both the loaded value and the subsequent readback.

```mermaid
stateDiagram-v2
    [*] --> AcceptRequest
    AcceptRequest --> Static: "/" or "/static/*"
    AcceptRequest --> Info: "GET /api/info"
    AcceptRequest --> Registers: "GET /api/registers"
    AcceptRequest --> Write: "POST /api/registers/<index>"
    Static --> Respond
    Info --> ReadBank: lock
    Registers --> ReadBank: lock
    ReadBank --> Respond
    Write --> Validate
    Validate --> Error: bad JSON/value/index/read-only
    Validate --> WriteBank: lock
    WriteBank --> ReadBack
    ReadBack --> Mismatch: value != readback
    ReadBack --> Respond
    Mismatch --> Respond
    Error --> Respond
    Respond --> [*]
```

## Device access backend selection

The module adapter's `make_register_bank()` chooses the lowest-risk available
path:

```mermaid
flowchart TD
    START["make_register_bank()"] --> SIM{"--simulate?"}
    SIM -->|yes| SIMB["SimulatedBackend\nin-memory registers"]
    SIM -->|no| DT["Discover module node in\n/proc/device-tree\n(base, size, count)"]
    DT --> UIOQ{"use UIO?"}
    UIOQ -->|yes| FINDUIO["Scan /sys/class/uio/uio*/name\nfor module UIO name"]
    FINDUIO --> FOUND{"UIO device + /dev/uioN\nfound?"}
    FOUND -->|yes| UIOB["UioBackend\nmmap /dev/uioN map 0"]
    FOUND -->|no| DEVMEM["DevMemBackend\nmmap /dev/mem at base"]
    UIOQ -->|no (--devmem)| DEVMEM
    SIMB --> BANK["RegisterBank\nbase, count, read/write"]
    UIOB --> BANK
    DEVMEM --> BANK
```

## Source-to-runtime mapping

| Source | Board install | Role |
| --- | --- | --- |
| `mpsoc_webserver.py` | `/usr/lib/mpsoc-python/mpsoc_webserver.py` | HTTP server, API, state, CLI |
| `module_registry.py` | `/usr/lib/mpsoc-python/module_registry.py` | Find/select module descriptors |
| `static/index.html` | `/usr/lib/mpsoc-python/static/index.html` | Shared module page template |
| `static/app.js` | `/usr/lib/mpsoc-python/static/app.js` | Shared API client + `MpsocUI` plugin hooks |
| `static/style.css` | `/usr/lib/mpsoc-python/static/style.css` | Shared styles |
| `static/modules.html`, `modules.js` | `/usr/lib/mpsoc-python/static/` | Module index page |
| `ps/modules/<name>/sw/web/` | `/usr/share/mpsoc/modules/<name>/web/` | Module-owned pages, fragments, scripts, styles |
| Yocto recipe | `mpsoc-webserver` package | Files + systemd service |
| `webserver.sh` | host only | URL/open/restart/test helpers |

# Yocto packaging and systemd service

The webserver is packaged by the shared `meta-mpsoc` layer. The recipe is a
thin wrapper that gathers sources from this webserver module and from the
selected module's `sw/` tree, then installs everything into the root filesystem.

## Packaging flow

```mermaid
flowchart LR
    subgraph Sources["Source tree"]
        WEB["mpsoc/ps/modules/webserver/\nmpsoc_webserver.py\nmodule_registry.py\nstatic/*\n"]
        MOD["mpsoc/contracts/my_module/module.json\nmpsoc/ps/modules/my_module/sw/\npython/my_module.py, tests, web/,\nscripts/my_module.sh"]
        REC["meta-mpsoc/recipes-apps/\nmpsoc-webserver/mpsoc-webserver_1.0.bb"]
        SVC["files/mpsoc-webserver.service"]
    end

    subgraph Build["BitBake recipe tasks"]
        SRCURI["SRC_URI + FILESEXTRAPATHS\ncollect sources"]
        INSTALL["do_install()\ninstall Python, static, JSON\ncreate CLI wrappers"]
        PKG["package mpsoc-webserver\nRDEPENDS python3-*"]
    end

    subgraph Rootfs["Target root filesystem"]
        PYLIB["/usr/lib/mpsoc-python/\nmpsoc_webserver.py, module_registry.py,\nmy_module.py, test_my_module.py, static/"]
        DESC["/usr/share/mpsoc/modules/my_module/\nmodule.json + web/ (UI pages/scripts/styles)"]
        BIN["/usr/bin/mpsoc-webserver\n/usr/bin/test-my-module"]
        UNIT["/lib/systemd/system/\nmpsoc-webserver.service"]
    end

    WEB --> SRCURI
    MOD --> SRCURI
    REC --> SRCURI
    SVC --> SRCURI
    SRCURI --> INSTALL --> PKG
    PKG --> PYLIB
    PKG --> DESC
    PKG --> BIN
    PKG --> UNIT
```

## System composition and boot

`mpsoc/systems/mpsoc_demo/system.conf` lists `mpsoc-webserver` in
`MPSOC_SYSTEM_PACKAGES`. The common Yocto config template renders those package
names into `IMAGE_INSTALL`. At boot, systemd starts the service:

```mermaid
sequenceDiagram
    participant U as systemd
    participant B as mpsoc-webserver binary
    participant P as mpsoc_webserver.py
    participant A as Module adapter
    participant D as /proc/device-tree
    participant H as /dev/uioN

    U->>B: start mpsoc-webserver.service
    B->>P: exec python3 mpsoc_webserver.py\n--host 0.0.0.0 --port 8080
    P->>A: select module + make_register_bank()
    A->>D: discover node, base, size, count
    A->>H: map UIO map 0 (or /dev/mem fallback)
    P-->>U: listening on :8080
```

The recipe autoloads/installs runtime dependencies:

- `python3-core`, `python3-json`, `python3-mmap`, `python3-netclient`,
  `python3-netserver`, `python3-threading`
- `mpsoc-uio` (from the common image config) provides
  `uio_pdrv_genirq` with `of_id=generic-uio`
- The systemd unit is enabled by `SYSTEMD_AUTO_ENABLE:${PN} ?= "enable"`

## Service behavior

The unit runs as root because `/dev/mem` and UIO access are privileged:

```ini
[Service]
Type=simple
ExecStart=/usr/bin/mpsoc-webserver --host 0.0.0.0 --port 8080
Restart=on-failure
RestartSec=2
```

The server has no authentication and can write PL registers; expose it only on
a trusted development network. Environment overrides:

- `MPSOC_WEBSERVER_PORT` (host helper URL / default port)
- `MPSOC_DT_ROOT` (device-tree root)
- `MPSOC_MODULE_NAME` (descriptor/adapter selector)
- `MPSOC_MODULE_DESCRIPTOR_DIRS` (extra descriptor search roots)

# Maintaining the webserver as a module

## Why move it into its own directory?

The webserver has several independent parts that change together:

- HTTP/JSON backend and register state (`mpsoc_webserver.py`)
- Browser frontend (`static/`)
- Generic module-descriptor discovery (`module_registry.py`)
- Host tests (`tests/`)
- Its Yocto/systemd packaging notes and architecture documentation
- Host convenience commands (`webserver.sh`)

Keeping those together makes the webserver copyable, testable, and reviewable
as one product instead of being mixed into shared Python/build folders.

## Why is webserver under `ps/modules/webserver/`?

The repository's `mpsoc/ps/modules/<name>/` contract is a reusable **HW + unit-SW
product**: every directory there is validated by `module_meta.py` and
`systems.sh` as having `module.json`, `<name>.dtso`, `rtl/<name>.vhd`,
`sw/python/<name>.py`, and C++ library/app files. The webserver:

- has no RTL and no device-tree overlay of its own;
- is generic over hardware modules and loads their contracts/adapters;
- is packaged as a shared system service rather than a hardware module app.

Keeping it under `ps/modules/webserver/` gives it a normal PS module home
without inventing a fake PL or contract side.

## Current decision

Maintain the webserver as a **software module** in its own directory:

```text
mpsoc/ps/modules/webserver/
  README.md
  docs/
  mpsoc_webserver.py
  module_registry.py
  static/
  tests/
```

Shared packaging remains thin in
`mpsoc/ps/common/meta-mpsoc/recipes-apps/mpsoc-webserver/`, and host commands
remain in `mpsoc/ps/common/scripts/webserver.sh`.

```mermaid
flowchart TB
    subgraph SharedPS["mpsoc/ps"]
        WS["modules/webserver/\nsource + static + tests + docs"]
        DMA["modules/mpsoc-dma/"]
        HOST["common/scripts/webserver.sh\nhost URL/open/restart/test"]
        YOCTO["common/meta-mpsoc/recipes-apps/\nmpsoc-webserver/ (thin recipe)"]
    end
    subgraph PL["mpsoc/pl/modules"]
        MY["my_module/\nrtl + sim"]
    end
    subgraph Contracts["mpsoc/contracts"]
        C["my_module/\nmodule.json + dtso"]
    end
    subgraph Systems["mpsoc/systems"]
        SYS["mpsoc_demo/\nsystem.conf package list"]
    end

    HOST --> WS
    YOCTO --> WS
    YOCTO --> MY
    YOCTO --> C
    SYS --> YOCTO
    WS -->|"discovers contract\n+ imports adapter"| C
    C --> MY
```

## Future option: formal contract for PS-only services

PS-only modules already live under `mpsoc/ps/modules/<name>/` without a fake PL
or DT side. If PS-only services later need a manifest for packaging/tooling, add
an optional `kind` field (for example `"service"` or `"kernel-module"`) to a
shared `contracts/<name>/module.json` and have `module_meta.py`, `modules.sh`,
and `quality.sh` apply hardware-only checks only to PL/contract modules. Keep
installed paths (`/usr/lib/mpsoc-python`, `/usr/bin/mpsoc-webserver`) stable so
the systemd unit and device-tree contract do not change.

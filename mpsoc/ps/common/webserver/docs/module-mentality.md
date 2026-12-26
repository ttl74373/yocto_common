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

## Why not `mpsoc/modules/webserver/`?

The repository's `mpsoc/modules/<name>/` contract is a reusable **HW + unit-SW
product**: every directory there is validated by `module_meta.py` and
`systems.sh` as having `module.json`, `<name>.dtso`, `rtl/<name>.vhd`,
`sw/python/<name>.py`, and C++ library/app files. The webserver:

- has no RTL and no device-tree overlay of its own;
- is generic over hardware modules and loads their descriptors/adapters;
- is packaged as a shared system service rather than a module app.

Putting it in `mpsoc/modules/` today would falsely enter it into module
validation, GHDL, C++ compile, and system model requirements.

## Current decision

Maintain the webserver as a **software module** in its own directory:

```text
mpsoc/ps/common/webserver/
  README.md
  docs/
  mpsoc_webserver.py
  module_registry.py
  static/
  tests/
```

This gives it module-like ownership and documentation while keeping the
hardware-module contract meaningful. Shared packaging remains thin in
`mpsoc/ps/common/meta-mpsoc/recipes-apps/mpsoc-webserver/`, and host commands
remain in `mpsoc/ps/common/scripts/webserver.sh`.

```mermaid
flowchart TB
    subgraph SharedPS["mpsoc/ps/common"]
        WS["webserver/ (software module)\nsource + static + tests + docs"]
        HOST["scripts/webserver.sh\nhost URL/open/restart/test"]
        YOCTO["meta-mpsoc/recipes-apps/\nmpsoc-webserver/ (thin recipe)"]
    end
    subgraph HardwareModules["mpsoc/modules"]
        MY["my_module/\nmodule.json + dtso + rtl + sw"]
    end
    subgraph Systems["mpsoc/systems"]
        SYS["mpsoc_demo/\nsystem.conf package list"]
    end

    HOST --> WS
    YOCTO --> WS
    YOCTO --> MY
    SYS --> YOCTO
    WS -->|"discovers descriptor\n+ imports adapter"| MY
```

## Future option: formal software-module support

If the module system later supports non-HW modules (for example a `kind` field
in `module.json` or a separate `mpsoc/services/` registry), the webserver can
be promoted to that location with minimal change:

1. Add a manifest describing it as a service/software module with no RTL/DT
   overlay.
2. Teach `module_meta.py`, `modules.sh`, and `quality.sh` to skip hardware-only
   checks for software modules.
3. Move the recipe source path from `ps/common/webserver/` to the new module
   path and update `FILESEXTRAPATHS`.
4. Keep the installed paths (`/usr/lib/mpsoc-python`, `/usr/bin/mpsoc-webserver`)
   stable so the systemd unit and device-tree contract do not change.

Until then, this directory is the single source of truth for webserver source,
tests, and documentation.

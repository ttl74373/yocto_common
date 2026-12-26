# Device-tree discovery and UIO binding

The webserver does not hard-code a register base address. Each module adapter
converts the module descriptor plus the Linux device tree into a
`DeviceTreeRegisterBlock`:

- `base` and `size`: read from the node's `reg` property using the parent's
  `#address-cells` and `#size-cells`.
- `count`: from `xlnx,num-regs` if present and valid, otherwise
  `interface.register_count` in `module.json`.
- `node_path`: the matching `/proc/device-tree/...` directory.
- `compatible`: strings from the node's `compatible` property.

## Device-tree source and overlay

```mermaid
flowchart LR
    MODJSON["module.json\nname, compatible, uio_name,\nregister_count, registers"]
    BOARD["Board profile\nMPSOC_AXI_LITE_BASE / SIZE"]
    TCL["PL build (Vivado/XSA)\ncreates AXI4-Lite node"]
    GEN["module_meta.py render-dt\nmerges descriptor + board base/size"]
    DTSO["<module>.dtso\ncompatible, reg,\nxlnx,num-regs, linux,uio-name"]
    BBAPP["device-tree.bbappend\ncompiles .dtso -> .dtbo\nfdtoverlay into board DTB"]
    DTB["system.dtb / board DTB"]
    LINUX["Linux device tree\n/proc/device-tree/pl-bus/<module>@"]

    MODJSON --> GEN
    BOARD --> GEN
    TCL --> DTB
    GEN --> DTSO
    DTSO --> BBAPP
    BBAPP --> DTB
    DTB --> LINUX
```

Example generated node for `my_module`:

```dts
my_module@80020000 {
    compatible = "xlnx,my-module-1.0", "generic-uio";
    reg = <0x00 0x80020000 0x00 0x10000>;
    xlnx,num-regs = <9>;
    linux,uio-name = "my_module";
};
```

## Userspace discovery sequence

```mermaid
sequenceDiagram
    participant W as mpsoc_webserver.py
    participant R as module_registry.py
    participant A as my_module.py adapter
    participant DT as /proc/device-tree
    participant U as /sys/class/uio + /dev/uioN
    participant P as PL AXI4-Lite block

    W->>R: select_module_descriptor()
    R->>R: scan MPSOC_MODULE_DESCRIPTOR_DIRS,\n/usr/share/mpsoc/modules, repo contracts/
    R-->>W: module.json descriptor
    W->>A: importlib.import_module(module name)
    W->>A: make_register_bank()
    A->>DT: find node by name prefix or compatible
    DT-->>A: node directory
    A->>DT: read reg, #address-cells, #size-cells, xlnx,num-regs
    DT-->>A: base, size, count
    A->>U: scan uio*/name for module UIO name
    U-->>A: /dev/uioN + map0 size
    A->>U: mmap /dev/uioN map 0
    U-->>A: memory-mapped register window
    W->>A: RegisterBank.read/write(indices)
    A->>P: 32-bit MMIO access through UIO
    P-->>A: register data
```

## Matching rules

For the reference `my_module` adapter:

- Node name prefix matches `interface.uio_name` (`my_module`) or the legacy
  name `mpsoc_axi_regs`.
- Compatible strings match the descriptor prefix (`xlnx,my-module`) or legacy
  `xlnx,mpsoc-axi-regs`.
- `/sys/class/uio/uioN/name` matches the same UIO names, avoiding a hard-coded
  `/dev/uio0`.
- `uio_pdrv_genirq` is loaded with `of_id=generic-uio`, so the
  `generic-uio` compatible in `<module>.dtso` binds the node to UIO.

## Fallbacks and overrides

| Condition | Behavior |
| --- | --- |
| `--simulate` | In-memory `SimulatedBackend`; no DT or hardware access |
| UIO device found | `UioBackend` mmap of `/dev/uioN` map 0 |
| UIO unavailable or `--devmem` | `DevMemBackend` mmap of `/dev/mem` at `base` |
| `--base` / `--count` | Override discovered values for debugging |
| `--device-tree` | Alternate DT root (default `/proc/device-tree`) |
| `--uio-dev` | Explicit UIO device node |

If no node is found and no `--base` override is supplied, discovery raises a
`RegisterError`, which the server reports at startup or as an HTTP 500 error.


### Question
* are there any recommendations to make this process as simple as possible for someone
adding a new module, using my_module as an example?
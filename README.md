# yocto_common

A starting point for Yocto-based SoC FPGA designs, with working targets you can
build, boot, and test quickly. It is also a learning repo for PS+PL systems:
each module keeps its RTL, simulation, device-tree metadata, and software
together so you can follow one feature from hardware registers to Linux
userspace.

The current reference target is the AMD/Xilinx Kria KR260, combining a Vivado PL
build (AXI-Lite register block + AXI DMA loopback), a Xilinx `rel-v2024.2`
Yocto Linux image, and a C++/Python/webserver software stack that talks to the
PL through the device tree.

## Targets

| Target | Status | Instructions |
| --- | --- | --- |
| KR260 | Implemented | [PS target README](mpsoc/ps/kr260/README.md), [PL README](mpsoc/pl/kr260/README.md) |
| Genesys ZU-5EV | Planned | [PS target README](mpsoc/ps/genesyszuev5/README.md), [PL README](mpsoc/pl/genesyszuev5/README.md) |

See [`doc/targets.md`](doc/targets.md) for the target summary and
[`doc/architecture.md`](doc/architecture.md) for how to add a board.

## Quick start

```bash
source setupProj.sh
help
build_all kr260
sd kr260
kr260_provision kr260    # one-time first bring-up on old/locked QSPI
hello kr260
```

`build_all` builds the PL/XSA, the Yocto image, and the QSPI `boot.bin`, and
publishes network-boot artifacts. It does not flash the SD card or touch the
board; those remain explicit commands. See
[`doc/getting_started.md`](doc/getting_started.md) for the full walkthrough.

## Documentation map

### Get started

- [Getting started](doc/getting_started.md) — ELI5 build, boot, and hello-world
  walkthrough.
- [Prerequisites](doc/prerequisites.md) — host, Vivado/Vitis, license, board,
  and sudo requirements.
- [Targets](doc/targets.md) — implemented/planned targets and board quick
  reference.

### Build and boot

- [Build](doc/build.md) — `build_all` command hierarchy and descriptions.
- [Boot options](doc/boot.md) — QSPI, SD card, and TFTP/NFS network boot.
- [Useful overrides](doc/useful_overrides.md) — environment variable reference.
- [PXE/network boot design](doc/design/pxeboot.md) — network-boot rationale and
  status.

### Architecture and modules

- [Architecture](doc/architecture.md) — modules vs systems vs targets, PL/PS
  contract, adding a board.
- [Repository layout](doc/repository_layout.md) — annotated directory tree.
- [Modules](doc/modules.md) — module/system philosophy, `module.json`, reusable
  libraries, test layers, adding a module/system.

### Testing and apps

- [Testing](doc/testing.md) — host simulation/checks and on-board tests.
- [Webserver](doc/webserver.md) — `mpsoc-webserver` architecture, data flow,
  device-tree/UIO register access, Yocto enablement, and debugging.
- [DMA tests](mpsoc/systems/mpsoc_demo/doc/dma.md) — `mpsoc-hello` AXI-Lite and
  AXI-DMA loopback self-test and the `mpsoc-dma` kernel module.

### Examples

- [Examples index](doc/examples/README.md) — how-to walkthroughs.
- [Change and test `my_module` C++ software](doc/examples/change_my_module_sw.md).

### Scoped documentation

- [`mpsoc/README.md`](mpsoc/README.md) — map of modules, systems, PL, and PS.
- [`mpsoc/pl/README.md`](mpsoc/pl/README.md) — shared PL conventions.
- [`mpsoc/ps/README.md`](mpsoc/ps/README.md) — PS overview.
- [`mpsoc/ps/common/README.md`](mpsoc/ps/common/README.md) — shared PS scripts,
  config, and apps.
- [`mpsoc/ps/common/meta-mpsoc/README.md`](mpsoc/ps/common/meta-mpsoc/README.md)
  — Yocto layer details.
- [`mpsoc/ps/python/README.md`](mpsoc/ps/python/README.md) — webserver source
  notes.
- [`mpsoc/modules/README.md`](mpsoc/modules/README.md) — module contract.
- [`mpsoc/modules/my_module/README.md`](mpsoc/modules/my_module/README.md) —
  reference module.
- [`mpsoc/systems/README.md`](mpsoc/systems/README.md) — system contract.
- [`mpsoc/systems/mpsoc_demo/README.md`](mpsoc/systems/mpsoc_demo/README.md) —
  demo system composition.

Full doc index: [`doc/README.md`](doc/README.md). Historical issue specs live
under [`doc/specs/`](doc/specs/).

# Documentation index

Start with the top-level [`README.md`](../README.md) for the repo overview and
quick start. This page lists every user-facing doc.

## Get started

- [Getting started](getting_started.md) — ELI5 end-to-end walkthrough:
  prerequisites, build, boot, and hello-world test.
- [Prerequisites](prerequisites.md) — host OS, Vivado/Vitis, license, board,
  and sudo requirements.
- [Targets](targets.md) — implemented/planned targets and per-board quick
  reference.

## Build and boot

- [Build](build.md) — `build_all` command hierarchy and command descriptions.
- [Boot options](boot.md) — QSPI, SD card, and TFTP/NFS network boot methods
  and how to switch between them.
- [Useful overrides](useful_overrides.md) — environment variable reference.
- [PXE/network boot design](design/pxeboot.md) — design rationale and
  implementation status for the network-boot flow.

## Architecture and modules

- [Architecture](architecture.md) — modules vs systems vs targets, PL/PS
  contract, and how to add a board.
- [Repository layout](repository_layout.md) — annotated directory tree.
- [Modules](modules.md) — module/system philosophy, `module.json` metadata,
  reusable libraries, test layers, and how to add a module/system.

## Testing and apps

- [Testing](testing.md) — host simulation/checks and on-board tests.
- [Webserver](webserver.md) — `mpsoc-webserver` architecture, data flow,
  device-tree/UIO register access, Yocto enablement, and debugging.
- [DMA tests](../mpsoc/systems/mpsoc_demo/doc/dma.md) — `mpsoc-hello` AXI-Lite
  and AXI-DMA loopback self-test and the `mpsoc-dma` kernel module.

## Examples

- [Examples index](examples/README.md) — how-to walkthroughs.
- [Change and test `my_module` C++ software](examples/change_my_module_sw.md).

## Scoped documentation

- [`mpsoc/README.md`](../mpsoc/README.md) — map of modules, systems, PL, and PS.
- [`mpsoc/pl/README.md`](../mpsoc/pl/README.md) — shared PL conventions.
- [`mpsoc/ps/README.md`](../mpsoc/ps/README.md) — PS overview.
- [`mpsoc/ps/common/README.md`](../mpsoc/ps/common/README.md) — shared PS
  scripts, config, and apps.
- [`mpsoc/ps/common/meta-mpsoc/README.md`](../mpsoc/ps/common/meta-mpsoc/README.md)
  — Yocto layer details.
- [`mpsoc/ps/python/README.md`](../mpsoc/ps/python/README.md) — webserver source
  notes.
- [`mpsoc/modules/README.md`](../mpsoc/modules/README.md) — module contract.
- [`mpsoc/modules/my_module/README.md`](../mpsoc/modules/my_module/README.md) —
  reference module.
- [`mpsoc/systems/README.md`](../mpsoc/systems/README.md) — system contract.
- [`mpsoc/systems/mpsoc_demo/README.md`](../mpsoc/systems/mpsoc_demo/README.md)
  — demo system composition.
- Board READMEs: [`mpsoc/ps/kr260/README.md`](../mpsoc/ps/kr260/README.md),
  [`mpsoc/pl/kr260/README.md`](../mpsoc/pl/kr260/README.md),
  [`mpsoc/ps/genesyszuev5/README.md`](../mpsoc/ps/genesyszuev5/README.md),
  [`mpsoc/pl/genesyszuev5/README.md`](../mpsoc/pl/genesyszuev5/README.md).

## Historical specs

Design notes and issue specs are kept under [`specs/`](specs/).

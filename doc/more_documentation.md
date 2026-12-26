# More documentation

- [doc/setup.md](setup.md) — ELI5 walkthrough, including the current KR260
  example and troubleshooting.
- [doc/boot.md](boot.md) — QSPI/SD/network boot options, switching methods,
  and the `boot` / `boot_status` commands.
- [doc/architecture.md](architecture.md) — common vs target layout, PL<->PS
  contract, and how to add a board.
- [doc/targets.md](targets.md) — target quick reference and board checklist.
- [doc/apps.md](apps.md) — index of the example applications and tests.
- [doc/modules.md](modules.md) — modules + systems philosophy, `module.json`
  metadata, reusable C++/Python libraries, test layers/CI commands, and how to
  add a module/system based on `mpsoc/contracts/my_module/`,
  `mpsoc/pl/modules/my_module/`, `mpsoc/ps/modules/my_module/`, and
  `mpsoc/systems/mpsoc_demo/`.
- [mpsoc/ps/kr260/README.md](../mpsoc/ps/kr260/README.md) — KR260-specific setup.
- [doc/pxeboot_plan.md](pxeboot_plan.md) — plan and tradeoffs for issue #7
  (PXE/network boot and NFS root development flow).
- [mpsoc/ps/modules/webserver/README.md](../mpsoc/ps/modules/webserver/README.md) —
  webserver module overview, architecture/device-tree/Yocto Mermaid diagrams,
  and the proposal for maintaining it as a self-contained module.

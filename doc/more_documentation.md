# More documentation

- [doc/setup.md](setup.md) — ELI5 walkthrough, including the current KR260
  example and troubleshooting.
- [doc/boot.md](boot.md) — QSPI/SD/network boot options, switching methods,
  and the `boot` / `boot_status` commands.
- [doc/architecture.md](architecture.md) — common vs target layout, PL<->PS
  contract, and how to add a board.
- [doc/targets.md](targets.md) — target quick reference and board checklist.
- [doc/apps.md](apps.md) — index of the example applications and tests.
- [doc/modules.md](modules.md) — modules + images philosophy, `module.json`
  metadata, reusable C++/Python libraries, test layers/CI commands, and how to
  add a module/image based on `mpsoc/pl/modules/my_module/` + `mpsoc/ps/modules/my_module/` and
  `mpsoc/ps/images/mpsoc_0_top/`.
- [doc/scripts.md](scripts.md) — script hierarchy, command dispatch, and PL/module/image hooks.
- [mpsoc/ps/images/mpsoc_0_top/kr260/README.md](../mpsoc/ps/images/mpsoc_0_top/kr260/README.md) — KR260-specific setup.
- [doc/pxeboot_plan.md](pxeboot_plan.md) — plan and tradeoffs for issue #7
  (PXE/network boot and NFS root development flow).

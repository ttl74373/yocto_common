# Build

Build everything end to end (PL -> host tools -> Yocto image/DT/bitstream ->
BOOT.bin -> publish all artifacts to the TFTP/netboot dir):

```bash
source setupProj.sh
build_all kr260
```

`build_all [target]` runs every step automatically and finishes by
publishing the bootable artifacts to `MPSOC_NETBOOT_DIR` (the TFTP dir,
`/var/lib/tftpboot/Kria_KR260_yocto` by default): kernel, DTB, bitstream,
boot scripts, rootfs archive, `boot.bin`, and `qspi_update.bin`.

Products in this repo are split into reusable **modules**
(`mpsoc/modules/<module>/`) and composed **systems** (`mpsoc/systems/<system>/`).
Each target selects a system in its profile (KR260 selects `mpsoc_demo`).
Module/system contracts, metadata, overlays, packages, and tests are described
in `doc/modules.md` and `mpsoc/systems/mpsoc_demo/system.conf`. To build
explicitly through a named system, use `system_build mpsoc_demo kr260`.

Host-side checks (optional, before a long build):

```bash
source setupProj.sh
module_test my_module
validate kr260
ci kr260
```

Run `help` to see the available commands. `build_all` is composed of
`build_pl` and `build_ps`; either can be run standalone if you want to inspect
or rerun just one half of the flow.

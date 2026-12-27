### Overview
* Split and move mpsoc/modules back into respective modules dirs in pl and ps dirs

* would it be sensible to move mpsoc_demo in systems, to modules, and treat is as a ps module
like any other?

### Assessment: move `mpsoc_demo` from `systems/` to `ps/modules/`?

Not as-is. `mpsoc_demo` is an integration/composition product (`system.conf`,
`sw/app/mpsoc-hello.cpp`, cross-module test commands), while a module is a
reusable unit. Moving it under `ps/modules` would make a module depend on
`my_module` and blur the system/module boundary and validation semantics.

Recommended instead:

* Keep `mpsoc_demo` in `mpsoc/systems/` as the composition layer.
* If `mpsoc-hello` is reusable, extract it into its own PS-only module (and
  allow PS-only modules in `modules.sh` / `module_meta.py`) rather than moving
  the whole system into a module.
* Only collapse systems into modules if the repo is certain it will never need
  multiple systems or boards.

### Overview
* ~/projects/axcelis uses an images/module concept
  * modules can reuse one another
  * the "top level" of a fpga build is described by an image, which is target-board specific,
  that instantiates a target-agnostic top-level by the same name in the modules dir
  * using this approach, any image can be setup for any target, and all functional
  units are designed as modules
* by analogy, is there a practical way to make the example project in
~/projects/yocto_common?  append answer to /home/randy/projects/yocto_common/doc/spec_24.md

### Assessment: applying the `images/` + `modules/` pattern to yocto_common

Yes, with a small conceptual shift. The existing layers already map closely:

| axcelis concept | yocto_common equivalent |
| --- | --- |
| `modules/<name>/` reusable unit | split `mpsoc/pl/modules/<name>/` + `mpsoc/ps/modules/<name>/` |
| target-agnostic top level in `modules/<name>/src/<name>.vhd` | currently missing; PL wiring lives in the board Vivado script |
| `images/<name>/` image/application composition | `mpsoc/systems/<name>/` (`system.conf`, integration SW) |
| `images/<name>/<target>/` board-specific top/constraints | `mpsoc/pl/<target>/` + `mpsoc/ps/<target>/` profiles/scripts |

So `mpsoc/systems/<name>/` is already the equivalent of an axcelis image
composition (it is board-agnostic and selects modules, overlays, packages, and
tests), and `mpsoc/pl/<target>` / `mpsoc/ps/<target>` are the board-specific
bindings. The main missing piece is an explicit target-agnostic PL top level
that the board script instantiates by name.

Practical incremental path:

1. **Keep `mpsoc_demo` as the image/system.** Do not move it into
   `ps/modules`; optionally rename `systems/` to `images/` later if the axcelis
   terminology is preferred, but that is cosmetic.
2. **Extract a target-agnostic PL top level** from
   `mpsoc/pl/kr260/scripts/syn_par.tcl` into a module/unit such as
   `mpsoc/pl/modules/mpsoc_demo/` (a VHDL wrapper or reusable block-design Tcl
   that instantiates `my_module`, shared clock/reset, AXI interconnect, and DMA
   using interface parameters). Keep board part, pins/XDC, PS configuration,
   clocking primitives, and XSA output in `mpsoc/pl/kr260/`.
3. **Make the board script a thin image wrapper** that reads the selected
   image/system name (`MPSOC_SYSTEM` or `MPSOC_TOP`) and instantiates
   `pl/modules/<top>` while supplying board-specific details. Adding a new
   board then means adding a `pl/<board>` wrapper that instantiates the same
   target-agnostic top; adding a new image means adding a system manifest and
   optional PS app while reusing modules.
4. **Declare composition/dependencies explicitly.** For modules to reuse one
   another, let `module.json` (or a system/connector manifest) declare required
   modules/features, and have the top level or PL generator resolve them. A
   registry plus per-module `rtl/`, `sw/`, and metadata is enough for the
   current scale; no full IP packager is needed.
5. **Keep PS composition in the system/image.** Yocto rootfs packages, DT
   overlays, boot commands, and integration tests belong in
   `systems/<name>/system.conf` (with board differences in `ps/<target>`),
   analogous to how the axcelis image owns the board top while modules own
   functional behavior.

Limits/caveats:

* Current `module_meta.py` assumes every module is a register block with
  `module.json`, DT overlay, RTL, and SW. To treat top levels or PS-only
  services as modules, add a module `kind` (or keep top levels/systems as the
  image layer) before enforcing that contract.
* "Any image on any target" requires the board wrapper to own all
  board-specific mapping (part, clocks, pins, AXI addresses, PS init). In this
  repo, base addresses currently live in target profiles, so overlays/top
  wiring must be regenerated or parameterized per target; it is practical
  within a compatible SoC family, not automatically portable across arbitrary
  FPGAs/boards.
* Keep the existing board-leakage validation: modules must stay board-agnostic
  and board names/addresses stay in `pl/<target>` and `ps/<target>` profiles.

Minimal first step for this example: extract the reusable PL design from
`syn_par.tcl` into a target-agnostic `mpsoc_demo` top module, leave `kr260` as
the board-specific wrapper, and keep `mpsoc/systems/mpsoc_demo/system.conf`
as the image composition manifest. That demonstrates the axcelis pattern
without destabilizing the working KR260 flow.

### Feedback
1. sounds good.  let's change system to image now.
2. sounds good, let's call it mpsoc_0_top instead of mpsoc_demo
3. follow pattern of ~/projects/axcelis where 
  images has multiple target-specific wrapper dirs, 
   each has its own syn_par.tcl, and top level vhdl wrapper, e.g.  mpsoc_0_top_kr260.vhd
4. ps will have same images/modules approach as pl

### Implementation status

* Renamed systems to images and moved composition to
  `mpsoc/ps/images/mpsoc_0_top/` (`image.conf`, `README.md`,
  `sw/app/mpsoc-hello.cpp`), with target-specific PS wrappers under
  `mpsoc/ps/images/mpsoc_0_top/{kr260,zcu102,genesyszuev5}/`
  (`profile.sh`, `conf/`, `boot/`, `README.md`).
* Renamed `systems.sh` to `images.sh`, `system.conf` to `image.conf`,
  `system_build`/`system_test` to `image_build`/`image_test`, and
  `MPSOC_SYSTEM*` variables to `MPSOC_IMAGE*`. Updated Yocto layer/recipes,
  metadata validation, quality/CI checks, profiles, and documentation.
* Added target-agnostic PL top module
  `mpsoc/pl/modules/mpsoc_0_top/rtl/mpsoc_0_top.vhd` and KR260 target wrapper
  `mpsoc/pl/images/mpsoc_0_top/kr260/src/mpsoc_0_top_kr260.vhd`.
* Moved KR260 PL build scripts to
  `mpsoc/pl/images/mpsoc_0_top/kr260/scripts/` (`syn_par.tcl`,
  `build_targets.tcl`, `build.sh`) and updated `syn_par.tcl` to resolve the
  image/top module, compile the module top + target wrapper, set top to
  `mpsoc_0_top_kr260`, and export `mpsoc_0_top_kr260.xsa`.
* Added placeholder PL/PS target wrapper directories for `zcu102` and
  `genesyszuev5` under the image.

Verified with `validate kr260`, `module_test mpsoc_0_top`,
`module_test my_module`, `ci kr260`, Tcl syntax validation, and GHDL analysis
of the top module and KR260 wrapper — all pass.

### Feedback
* we would like to add block_diagram.tcl to ps/images/mpsoc_0_top/kr260/ip
* want the block diagram TCL to be instantiated in vhdl top level vhd (mpsoc_0_top_kr260.vhd in this case)
* want to add mpsoc_0_top_kr260.xdc to 
/home/randy/projects/yocto_common/mpsoc/pl/images/mpsoc_0_top/kr260/src

### Feedback
* move
/home/randy/projects/yocto_common/mpsoc/ps/images/mpsoc_0_top/kr260/ip
to
/home/randy/projects/yocto_common/mpsoc/pl/images/mpsoc_0_top/kr260


### Question
* how is
/home/randy/projects/yocto_common/mpsoc/ps/common/apps/mpsoc-dma
different than
/home/randy/projects/yocto_common/mpsoc/ps/modules/my_module
and should it be moved into modules?
* what differentiates modules, apps, and images in ps?

### Verification on KR260

* Fixed `mpsoc/ps/common/scripts/yocto.sh` target config template path from
  `ps/${MPSOC_TARGET}/conf/mpsoc-target.conf.in` to
  `ps/images/${MPSOC_IMAGE}/${MPSOC_TARGET}/conf/mpsoc-target.conf.in`.
* `build_all kr260` passed end-to-end (Vivado PL build, Yocto build,
  `create_bootbin`, artifact publish). Because `/var/lib/tftpboot` and the NFS
  root refresh require sudo (not available non-interactively), verification ran
  with `MPSOC_TFTP_DIR=/home/randy/kr260_tftp_verify`,
  `MPSOC_NETBOOT_DIR=/home/randy/kr260_tftp_verify`, and
  `MPSOC_NFS_AUTO_REFRESH=0`.
* Verified expected products: `mpsoc_0_top_kr260.xsa`,
  `system.bit`, `system.dtb`, `Image`, `boot.bin`, boot scripts,
  `rootfs.tar.gz`, `qspi_update.bin`, and `.wic`/`.wic.xz`; the extracted XSA
  bitstream hash matches deployed `system.bit`.
* Host checks passed: `module_test mpsoc_0_top`, `module_test my_module`
  (GHDL `GHDL_SIM_PASS`, Python SW test, C++ compile), `validate kr260`, and
  `ci kr260` (14 tests).
* Hardware checks passed on KR260 after loading the newly built `system.bit`
  via Linux FPGA manager: `image_test mpsoc_0_top kr260` (`hello` and
  `my_module`), `webserver_test kr260`, individual `mpsoc-hello --axi-only`,
  `mpsoc-hello --dma-only`, `test-my-module`, and webserver API/GUI checks.
  Note: the standard TFTP/NFS deployment was not overwritten because of the
  sudo/password limitation, and the board remained on its existing rootfs/DTB.


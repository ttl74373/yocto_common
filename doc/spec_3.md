spec_3.md
### Overview
* make plan for 
https://github.com/ttl74373/yocto_common/issues/3
and append to
/home/randy/projects/yocto_common/doc/spec_3.md

---

## Implementation Plan for Issue #3 ("opencode yocto standup")

### 0. Goals and acceptance criteria
- One documented, single-command flow stands up Linux on a KR260 from a clean checkout:
  PL build -> Yocto build -> SD card image (and optional TFTP/NFS boot) -> boot -> hello-world test.
- The hello-world C++ app runs on Linux and proves PS<->PL connectivity:
  - AXI-Lite write/read/verify test against a PL register block.
  - AXI-MM DMA stream loopback write/read/verify test.
- Repo layout is `mpsoc/{pl,ps}/common` + `mpsoc/{pl,ps}/<target>` so
  `zcu102`, `genesyszuev5`, etc. can be added beside `kr260` later.
- Non-Linux users can follow ELI5 docs and are prompted for required hardware steps
  (SD card device, board serial/network settings, Xilinx tools, etc.).
- KR260 is the first working target; all infra is target-parameterized rather than KR260-specific.

### 1. Baseline the current failure and preserve working knowledge
- Reproduce the current Yocto failure from a clean host/checkout and capture the exact
  `bitbake` error(s), host distro/version, Vivado version, and repo tool version.
- Record current working pieces from `setupProj.sh`, `scripts/local.conf`,
  `scripts/create_sdcard.sh`, `uboot/cmd.scr`, and the KR260 Vivado scripts before moving them.
- Inventory known defects/gaps in the existing tree:
  - `setupProj.sh.orig` merge-conflict leftovers; `setupProj.sh` hardcodes `/home/randy`,
    `kria-kr260` (while `local.conf` uses `k26-smk-kr`), `kria-kr260`/SD script uses
    `k26-smk-kr`, and `DIR_KR260_YOCTO` vs `DIR_YOCTO_COMMON` conventions differ.
  - `build_all` builds Vivado/XSA before checking tools, then Yocto assumes the XSA already exists.
  - `configure_build` mutates `conf/local.conf` through `grep` instead of installing a
    target configuration fragment; `setupsdk` env sourcing and `cd` restoration need review.
  - `scripts/local.conf` is hardcoded to Randy's XSA path, has `IMAGE_INSTALL:append +=`
    syntax to clean up, and mixes image features.
  - `create_sdcard.sh` hardcodes `/dev/sdc` and machine/image names and has no confirmation
    or removable-device detection.
  - `uboot/cmd.scr` is a plain script while deployment expects a compiled `boot.scr`;
    TFTP paths are absolute host paths, and NFS setup is manual in `doc/setup.md`.
  - No PL AXI-DMA/stream-loopback IP exists yet (current design only has GPIO + INTC),
    and there is no hello-world app or Yocto recipe/layer.

### 2. Reorganize the repository around `mpsoc`
Target layout:
```
mpsoc/
  pl/
    common/                 # shared Vivado/TCL helpers, XSA export conventions, build wrapper
    kr260/                  # kr260 board files, design scripts, XSA output
      scripts/
      design -> generates build artifacts (gitignored or clearly ignored)
    zcu102/                 # placeholder for later
    genesyszuev5/           # placeholder for later
  ps/
    common/                 # shared Yocto setup/build/deploy/SD/NFS/SSH scripts, common app recipe
    kr260/                  # kr260 machine/local.conf fragments, DT/user DTS, board profile
    zcu102/                 # placeholder for later
    genesyszuev5/           # placeholder for later
```
- Move `Kria_KR260_boardaware3/scripts/*` under `mpsoc/pl/kr260/scripts/`.
- Move Yocto helpers/config templates under `mpsoc/ps/common/` and `mpsoc/ps/kr260/`.
- Move `uboot/cmd.scr` (and future boot scripts) into the target PS/board directory and
  generate `boot.scr` via `mkimage` as part of the build/deploy step.
- Put the standard hello-world source + Yocto recipe under `mpsoc/ps/common/` with a
  target-specific hardware map/config under `mpsoc/ps/<target>/` (or PL target metadata).
- Keep a thin root `setupProj.sh` (sourced entrypoint) that discovers the repo root,
  loads common functions, and exposes stable commands; retain/alias current command
  names where practical (`create_sd_card`/`create_sdcard`, etc.).
- Add a target profile mechanism: one file per target defining
  `MACHINE`, manifest branch, XSA path, deploy paths, SD image name, U-Boot/DT names,
  serial/network defaults, and hello-world PL address map. No target names hardcoded in
  common logic.
- Remove/archive `setupProj.sh.orig` and any generated files; add `.gitignore` for
  Vivado build dirs, XSA (if generated), Yocto work dirs, and `boot.scr`.

### 3. Shared infrastructure (scripts and configuration)
- Refactor `setupProj.sh` into sourceable libs under `mpsoc/ps/common/scripts/`:
  - environment/setup (`DIR_YOCTO_COMMON`, `DIR_MPSOC`, per-target profile, `repo` PATH,
    Xilinx tools detection, host-dependency checks with clear prompts).
  - target selection (`mpsoc_target <kr260>`) and validation of required tools/files.
  - PL build wrapper (validate Vivado env, build target TCL, verify XSA exists).
  - Yocto step functions (install deps, repo init/sync, configure, bitbake, deploy).
  - boot media functions (SD flash, TFTP, NFS, serial/SSH helpers).
  - top-level commands: e.g. `mpsoc_build_all <target>`, `mpsoc_pl <target>`,
    `mpsoc_yocto <target>`, `mpsoc_sd <target>`, `mpsoc_help`; preserve documented
    one-word commands where sensible.
- Make every step idempotent, fail-fast, and quote paths; return non-zero on error;
  avoid hardcoded `/home/randy` and avoid leaking `cd` side effects.
- Configuration management:
  - Replace in-place `conf/local.conf` appending with fragment/template files in
    `mpsoc/ps/<target>/conf/` and `mpsoc/ps/common/conf/` copied/linked into the Yocto
    build's `conf/`, with `${XSA_PATH}` expanded per target; keep `scripts/local.conf`
    as a documented template or remove duplication.
  - Standardize machine name (`k26-smk-kr` vs `kria-kr260`) against the Xilinx manifest
    and use one source of truth in the target profile.
  - Clean up image feature/install syntax (`IMAGE_INSTALL:append = " ..."`,
    `EXTRA_IMAGE_FEATURES` vs `IMAGE_FEATURES`) and decide required runtime packages
    (SSH, python3, devmem2, NFS, app).
- Deploy/boot:
  - Generate `boot.scr` from target U-Boot script with `mkimage`; name kernel/DTB
    consistently; use configurable TFTP/NFS dirs (not absolute host paths).
  - Automate NFS export setup as an optional, prompted step (install/restart service,
    unpack rootfs, write `/etc/exports`) with clear safety checks.
  - Keep SD-boot as the simplest default path for non-Linux users; NFS/TFTP optional
    for development.

### 4. KR260 PL design update for the required demo
- Extend the current Vivado block design (`mpsoc/pl/kr260/scripts/syn_par.tcl`):
  - Keep/label an AXI-Lite slave register block (e.g. AXI GPIO or custom register IP)
    at a fixed address for write/read/verify.
  - Add AXI DMA (MM2S + S2MM) connected to PS HP/HPC port and an AXI-Stream loopback
    (AXI-Stream Data FIFO or equivalent) so MM2S traffic returns to S2MM.
  - Confirm clock/reset, interrupt hookup, address map, and DMA buffer alignment/coherency
    requirements; document register addresses and DMA channel mapping in target metadata.
  - Export XSA to the path expected by the Yocto target profile; validate XSA generation
    and required Vivado/Vitis versions/licensing.
- Update PL scripts to take target/profile inputs via env vars and fail clearly when
  `DIR_YOCTO_COMMON`/Vivado/XSA inputs are missing; avoid hardcoded `/home/randy` paths.

### 5. Fix and stabilize the KR260 Yocto build
- Starting from the baseline failure, fix build/config errors until `bitbake` completes:
  - Correct target profile (`MACHINE`) and required Xilinx layer/manifests for `rel-v2024.2`.
  - Ensure Xilinx/Vitis tools are sourced for meta-xilinx-tools XSA extraction (FSBL/PMU),
    with a preflight check and actionable error message.
  - Ensure `local.conf`/`bblayers.conf` are generated consistently from templates and
    placed in the actual BitBake `build/conf` directory; source env so `bitbake` runs with
    absolute paths and without relying on a prior shell session.
  - Add device-tree/user-DTS hooks if needed for PL IP (AXI-Lite + DMA) and boot args.
  - Resolve host-distro/package prerequisites and any known pseudo/tar or
    `linux-libc-headers` cleanall workaround in a documented, scripted way.
- Add a `core-image-minimal` plus app/SSH/network-capable image recipe named consistently
  per target; verify output files and deploy path logic against the target profile.
- Keep `build/` outside the repo (or clearly ignored) per existing convention.

### 6. Standard hello-world app for all targets
- Create a C++ app (e.g. `mpsoc-hello`) under `mpsoc/ps/common/` with a target hardware
  descriptor/config loaded from a profile or device tree:
  - Selftest command runs AXI-Lite write/read/verify on a known register address with
    clear PASS/FAIL output and error diagnostics.
  - DMA test allocates a buffer, performs MM2S/S2MM loopback, verifies data pattern and
    reports PASS/FAIL; handle cache/coherency and error/timeout paths.
  - Device selection/init abstraction so future targets (zcu102, genesyszuev5) can
    supply different addresses/drivers without changing the app.
- Add a Yocto recipe/layer (or bbappend) to package and install the app into the image;
  add to `IMAGE_INSTALL` in the target profile. Ensure `g++`/toolchain availability in
  the image or cross-compile via Yocto as appropriate.
- Provide a script/serial/SSH helper to run the app on-target and capture PASS/FAIL output.
- Document how future targets reuse the app and what target-specific files are required.

### 7. User prompting and hardware setup flow
- Add interactive/prompting helpers (with `--yes`/non-interactive modes for automation):
  - Confirm host prerequisites and Xilinx tool paths.
  - Prompt for target selection and whether to reuse an existing XSA/Yocto build.
  - SD-card flow: list removable block devices, require explicit device confirmation,
    unmount, write `.wic`, sync, then prompt to insert card into the board.
  - Board setup: serial port detection (`minicom` instructions), Ethernet IP setup
    (including noting the KR260 port that worked), boot-mode/SD insertion, power cycle.
  - Optional SSH/NFS setup checks and instructions.
- Keep prompts and messages ELI5-friendly with safe defaults and no destructive action
  without confirmation.

### 8. Documentation (ELI5)
- Add/refresh docs:
  - Root `README.md`: what the repo does, prerequisites, quick-start single command for
    KR260, expected result, and where outputs live.
  - `doc/setup.md`: rewrite in ELI5 style covering host prerequisites, Vivado/Yocto
    setup, build, SD flash, boot, serial, network/ping, SSH, NFS, and hello-world test.
  - `doc/architecture.md` (or section in setup): explain `mpsoc/{pl,ps}/common` vs
    target dirs, what is shared, how to add a board, and where the hello-world app lives.
  - Per-target quick reference (`mpsoc/ps/kr260/README.md` and `doc/targets.md`) with
    machine names, addresses, image names, and known board quirks.
  - Troubleshooting section for common failures (Vivado license/paths, XSA missing,
    Yocto fetch/build errors, SD device naming, serial/network connectivity).
- Update existing comments in scripts to match the new structure and command names.

### 9. Multi-target extensibility
- Add stub/placeholder target profiles and directories for `zcu102` and
  `genesyszuev5` with documented required fields, without implementing their builds yet.
- Verify common scripts contain no KR260-only paths, machine names, or device names
  (grep-based check in review/CI where practical).
- Provide a documented checklist for adding a new target: PL scripts/XSA, PS machine
  profile/DT, boot artifacts, SD image naming, hello-world address/driver map.

### 10. Validation and testing
- Static checks: `bash -n` and `shellcheck` (if available) on shell scripts; TCL sanity
  checks; `git grep` for hardcoded user paths/target names outside target dirs.
- Build validation:
  - PL: run Vivado build for KR260, confirm XSA produced and includes AXI-Lite + DMA.
  - Yocto: clean build from repo init/sync through deploy; confirm image/DTB/boot.scr.
  - App: cross-build recipe, confirm installed in image.
- Hardware validation on KR260:
  - Flash SD, boot with serial, verify login/network/SSH.
  - Run hello-world: AXI-Lite write/read/verify PASS; DMA stream loopback PASS.
  - Optional TFTP/NFS boot path tested and documented.
- Regression check: run documented single-command flow from a fresh shell/checkout and
  confirm it matches the ELI5 docs.

### 11. Suggested implementation order / milestones
1. **M1 – Baseline + reorg skeleton**: capture failure, create `mpsoc/` layout, move
   existing KR260 PL/PS/board assets, remove conflict leftovers, add target profile
   skeleton and root entrypoint.
2. **M2 – KR260 Yocto build works**: fix config/machine/XSA/env issues; achieve a
   successful `core-image-minimal` build via scripted flow.
3. **M3 – Boot flow works**: fix SD script, boot.scr/U-Boot, serial/network/SSH docs and
   helpers; boot the built image on KR260.
4. **M4 – PL demo + hello-world**: add AXI-DMA loopback and app recipe; validate
   AXI-Lite and DMA tests on hardware.
5. **M5 – ELI5 docs + prompts + extensibility**: finish documentation, interactive
   prompts, optional NFS, and target-extension stubs/checklist for zcu102/genesyszuev5.
6. **M6 – Final clean-room verification**: run end-to-end from clean checkout and record
   results/known limitations.

### Open questions to confirm during implementation
- Exact Xilinx Yocto manifest/machine naming for KR260 in `rel-v2024.2` and whether
  `k26-smk-kr` or `kria-kr260` is the supported machine in the chosen flow.
- Whether the standard hello-world should use a custom kernel driver/UIO vs `/dev/mem`
  + existing DMA driver; choose based on what the Xilinx Yocto image ships and what is
  simplest for non-Linux users.
- Whether KR260 default boot should be SD (`wic`) only or also automated TFTP/NFS from
  the start; plan assumes SD first, optional NFS/TFTP.
- Which hello-world target addresses/DMA channels the final PL design should expose,
  and how the app discovers them (profile file vs device tree).
- Host distribution support matrix (Ubuntu version) and minimum disk/RAM requirements.

### Add step by step instructions to
* /home/randy/projects/yocto_common/README.md
to setup environment, build, load, and test on the target board
* these should be general (non-specific to any given hw target) and have links to specifc READMEs in each
respective dir, for any specific instructions for each target, e.g. kr260


### Update 12/22/2027 14:59
* follow
## One-shot build
in
/home/randy/projects/yocto_common/README.md
* do target kr260
* fix any issues encountered along the way and update all docs
so that process is repeatable


* refactor
https://github.com/ttl74373/yocto_common/blob/main/README.md
into a list of links for each section
* move each section into its own .md file in root doc dir
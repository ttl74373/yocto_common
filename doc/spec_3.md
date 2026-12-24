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


### Update 12/23/2026 15:14
* flashed sd card and installed in kr260
* connected serial
sudo minicom -D /dev/ttyUSB3
* see this on powerup
Xilinx Zynq MP First Stage Boot Loader 
Release 2022.1   Jun  3 2022  -  09:06:13
MultiBootOffset: 0x40
Reset Mode      :       System Reset
Platform: Silicon (4.0), Running on A53-0 (64-bit) Processor, Device Name: XCZUUNKNEG
QSPI 32 bit Boot Mode 
FlashID=0x20 0xBB 0x20
Pr�NOTICE:  BL31: v2.6(release):145c616
NOTICE:  BL31: Built : 09:08:18, Jun  3 2022


U-Boot 2022.01-g14ce5558-dirty (Jun 03 2022 - 03:10:32 -0600), Build: jenkins-BUILDS-2022.1-som_qspi_gen2

CPU:   ZynqMP
Silicon: v3
Detected name: zynqmp-smk-k26-xcl2g-rev1-sck-kr-g-rev1
Model: ZynqMP SMK-K26 Rev1/B/A
Board: Xilinx ZynqMP
DRAM:  4 GiB
PMUFW:  v1.1
Xilinx I2C FRU format at nvmem0:
 Manufacturer Name: XILINX
 Product Name: SMK-K26-XCL2G
 Serial No: XFL1DSY2VAKT
 Part Number: 5057-04
 File ID: 0x0
 Revision Number: 1
Xilinx I2C FRU format at nvmem1:
 Manufacturer Name: XILINX
 Product Name: SCK-KR-G
 Serial No: XFL1MNF1JN2A
 Part Number: 5100-01
 File ID: 0x0
 Revision Number: 1
EL Level:       EL2
Chip ID:        xck26
NAND:  0 MiB
MMC:   
Loading Environment from nowhere... OK
In:    serial
Out:   serial
Err:   serial
Bootmode: QSPI_MODE
Reset reason:   SOFT 
Net:   
ZYNQ GEM: ff0b0000, mdio bus ff0c0000, phyaddr 4, interface sgmii
eth0: ethernet@ff0b0000
ZYNQ GEM: ff0c0000, mdio bus ff0c0000, phyaddr 8, interface rgmii-id
, eth1: ethernet@ff0c0000
starting USB...
Bus usb@fe200000: Register 2000440 NbrPorts 2
Starting the controller
USB XHCI 1.00
Bus usb@fe300000: Register 2000440 NbrPorts 2
Starting the controller
USB XHCI 1.00
scanning bus usb@fe200000 for devices... 5 USB Device(s) found
scanning bus usb@fe300000 for devices... 4 USB Device(s) found
       scanning usb for storage devices... 1 Storage Device(s) found
Hit any key to stop autoboot:  0 
model=SMK-K26-XCL2G

Device 0: Vendor: Generic  Rev: 1.98 Prod: Ultra HS-COMBO
            Type: Removable Hard Disk
            Capacity: 15193.5 MB = 14.8 GB (31116288 x 512)
... is now current device
Scanning usb 0:1...
Found U-Boot script /boot.scr
4786 bytes read in 2 ms (2.3 MiB/s)
## Executing script at 20000000
Trying to load boot images from usb0
Checking for /image.ub
Checking for /Image
Loading Image at 0x00200000
25020928 bytes read in 1671 ms (14.3 MiB/s)
Checking for /system.dtb
Loading system.dtb at 0x00100000
48476 bytes read in 4 ms (11.6 MiB/s)
Checking for /devicetree/openamp.dtbo
Checking for /-k26-smk-kr.cpio.gz.u-boot
Checking for /rootfs.cpio.gz.u-boot
## Flattened Device Tree blob at 00100000
   Booting using the fdt blob at 0x100000
ERROR: reserving fdt memory region failed (addr=7ff00000 size=100000 flags=4)
   Loading Device Tree to 000000000fff1000, end 000000000ffffd5b ... OK

Starting kernel ...

[    0.000000] Booting Linux on physical CPU 0x0000000000 [0x410fd034]
[    0.000000] Linux version 6.6.40-xilinx-g40722e4eca89 (oe-user@oe-host) (aarch64-xilinx-linux-gcc (GC4
[    0.000000] KASLR disabled due to lack of seed
[    0.000000] Machine model: ZynqMP KR260 revB
[    0.000000] earlycon: cdns0 at MMIO 0x00000000ff010000 (options '115200n8')
[    0.000000] printk: bootconsole [cdns0] enabled
[    0.000000] efi: UEFI not found.
[    0.000000] OF: reserved mem: 0x000000007ff00000..0x000000007fffffff (1024 KiB) nomap non-reusable pm0
[    0.000000] Zone ranges:
[    0.000000]   DMA32    [mem 0x0000000000000000-0x00000000ffffffff]
[    0.000000]   Normal   [mem 0x0000000100000000-0x000000087fffffff]
[    0.000000] Movable zone start for each node
[    0.000000] Early memory node ranges
[    0.000000]   node   0: [mem 0x0000000000000000-0x000000007fefffff]
[    0.000000]   node   0: [mem 0x0000000800000000-0x000000087fffffff]
[    0.000000] Initmem setup node 0 [mem 0x0000000000000000-0x000000087fffffff]
[    0.000000] On node 0, zone Normal: 256 pages in unavailable ranges
[    0.000000] cma: Reserved 900 MiB at 0x0000000047a00000 on node -1
[    0.000000] psci: probing for conduit method from DT.
[    0.000000] psci: PSCIv1.1 detected in firmware.
[    0.000000] psci: Using standard PSCI v0.2 function IDs
[    0.000000] psci: MIGRATE_INFO_TYPE not supported.
[    0.000000] psci: SMC Calling Convention v1.2
[    0.000000] percpu: Embedded 19 pages/cpu s37864 r8192 d31768 u77824
[    0.000000] Detected VIPT I-cache on CPU0
[    0.000000] CPU features: detected: ARM erratum 845719
[    0.000000] alternatives: applying boot alternatives
[    0.000000] Kernel command line: earlycon console=ttyPS1,115200 xilinx_tsn_ep.st_pcp=4 init_fatal_sh=t
[    0.000000] Unknown kernel command line parameters "init_fatal_sh=1", will be passed to user space.
[    0.000000] Dentry cache hash table entries: 524288 (order: 10, 4194304 bytes, linear)
[    0.000000] Inode-cache hash table entries: 262144 (order: 9, 2097152 bytes, linear)
[    0.000000] Built 1 zonelists, mobility grouping on.  Total pages: 1031940
[    0.000000] mem auto-init: stack:all(zero), heap alloc:off, heap free:off
[    0.000000] software IO TLB: area num 4.
[    0.000000] software IO TLB: mapped [mem 0x0000000043a00000-0x0000000047a00000] (64MB)
[    0.000000] Memory: 3099912K/4193280K available (15680K kernel code, 1074K rwdata, 4580K rodata, 2944)
[    0.000000] SLUB: HWalign=64, Order=0-3, MinObjects=0, CPUs=4, Nodes=1
[    0.000000] rcu: Hierarchical RCU implementation.
[    0.000000] rcu:     RCU event tracing is enabled.
[    0.000000] rcu:     RCU restricting CPUs from NR_CPUS=16 to nr_cpu_ids=4.
[    0.000000] rcu: RCU calculated value of scheduler-enlistment delay is 25 jiffies.
[    0.000000] rcu: Adjusting geometry for rcu_fanout_leaf=16, nr_cpu_ids=4
[    0.000000] NR_IRQS: 64, nr_irqs: 64, preallocated irqs: 0
[    0.000000] GIC: Adjusting CPU interface base to 0x00000000f902f000
[    0.000000] Root IRQ handler: gic_handle_irq
[    0.000000] GIC: Using split EOI/Deactivate mode
[    0.000000] rcu: srcu_init: Setting srcu_struct sizes based on contention.
[    0.000000] arch_timer: cp15 timer(s) running at 99.99MHz (phys).
[    0.000000] clocksource: arch_sys_counter: mask: 0x1ffffffffffffff max_cycles: 0x171015c90f, max_idles
[    0.000000] sched_clock: 57 bits at 100MHz, resolution 10ns, wraps every 4398046511101ns
[    0.008275] Console: colour dummy device 80x25
[    0.012482] Calibrating delay loop (skipped), value calculated using timer frequency.. 199.99 BogoMIP)
[    0.022839] pid_max: default: 32768 minimum: 301
[    0.027520] Mount-cache hash table entries: 8192 (order: 4, 65536 bytes, linear)
[    0.034785] Mountpoint-cache hash table entries: 8192 (order: 4, 65536 bytes, linear)
[    0.043877] rcu: Hierarchical SRCU implementation.
[    0.047323] rcu:     Max phase no-delay instances is 1000.
[    0.052827] EFI services will not be available.
[    0.057181] smp: Bringing up secondary CPUs ...
[    0.187564] Detected VIPT I-cache on CPU1
[    0.187622] CPU1: Booted secondary processor 0x0000000001 [0x410fd034]
[    0.473901] Detected VIPT I-cache on CPU2
[    0.473943] CPU2: Booted secondary processor 0x0000000002 [0x410fd034]
[    0.763503] Detected VIPT I-cache on CPU3
[    0.763543] CPU3: Booted secondary processor 0x0000000003 [0x410fd034]
[    0.763587] smp: Brought up 1 node, 4 CPUs
[    0.793448] SMP: Total of 4 processors activated.
[    0.798120] CPU features: detected: 32-bit EL0 Support
[    0.803224] CPU features: detected: CRC32 instructions
[    0.808378] CPU: All CPU(s) started at EL2
[    0.812394] alternatives: applying system-wide alternatives
[    0.819558] devtmpfs: initialized
[    0.827076] clocksource: jiffies: mask: 0xffffffff max_cycles: 0xffffffff, max_idle_ns: 7645041785100s
[    0.831173] futex hash table entries: 1024 (order: 4, 65536 bytes, linear)
[    0.856149] pinctrl core: initialized pinctrl subsystem
[    0.856586] DMI not present or invalid.
[    0.859958] NET: Registered PF_NETLINK/PF_ROUTE protocol family
[    0.866110] DMA: preallocated 512 KiB GFP_KERNEL pool for atomic allocations
[    0.872566] DMA: preallocated 512 KiB GFP_KERNEL|GFP_DMA32 pool for atomic allocations
[    0.880336] audit: initializing netlink subsys (disabled)
[    0.885773] audit: type=2000 audit(0.828:1): state=initialized audit_enabled=0 res=1
[    0.886179] hw-breakpoint: found 6 breakpoint and 4 watchpoint registers.
[    0.900290] ASID allocator initialised with 65536 entries
[    0.905617] Serial: AMBA PL011 UART driver
[    0.921428] Modules: 26528 pages in range for non-PLT usage
[    0.921437] Modules: 518048 pages in range for PLT usage
[    0.921993] HugeTLB: registered 1.00 GiB page size, pre-allocated 0 pages
[    0.933395] HugeTLB: 0 KiB vmemmap can be freed for a 1.00 GiB page
[    0.939619] HugeTLB: registered 32.0 MiB page size, pre-allocated 0 pages
[    0.946364] HugeTLB: 0 KiB vmemmap can be freed for a 32.0 MiB page
[    0.952593] HugeTLB: registered 2.00 MiB page size, pre-allocated 0 pages
[    0.959339] HugeTLB: 0 KiB vmemmap can be freed for a 2.00 MiB page
[    0.965569] HugeTLB: registered 64.0 KiB page size, pre-allocated 0 pages
[    0.972314] HugeTLB: 0 KiB vmemmap can be freed for a 64.0 KiB page
[    1.046603] raid6: neonx8   gen()  2517 MB/s
[    1.114659] raid6: neonx4   gen()  2461 MB/s
[    1.182719] raid6: neonx2   gen()  2356 MB/s
[    1.250773] raid6: neonx1   gen()  2017 MB/s
[    1.318836] raid6: int64x8  gen()  1572 MB/s
[    1.386892] raid6: int64x4  gen()  1742 MB/s
[    1.454945] raid6: int64x2  gen()  1554 MB/s
[    1.523008] raid6: int64x1  gen()  1145 MB/s
[    1.523047] raid6: using algorithm neonx8 gen() 2517 MB/s
[    1.595048] raid6: .... xor() 1835 MB/s, rmw enabled
[    1.595092] raid6: using neon recovery algorithm
### Tasks
* describe next steps to get boot to work correctly

                                                                                                                                                                                                          # XSA/PL is already built, so skip mpsoc_pl and repo sync                                              mpsoc_configure kr260                                                                                  mpsoc_yocto_build kr260   # incremental BitBake reuse                                                  mpsoc_bootbin kr260       # rebuild boot.bin from the new XSA 
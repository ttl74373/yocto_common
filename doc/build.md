# Build
* `setupProj.sh` sets up the environment for the current shell
* `build_all` builds the mpsoc for the specified target
```bash
source setupProj.sh
build_all kr260
```

## Build command hierarchy

```text
build_all <target>
├── build_pl <target>            # run Vivado tclsh build_targets.tcl -> XSA
└── build_ps <target>
    ├── install_yocto            # apt-get missing host packages; ensure repo tool
    ├── build_yocto_repo         # repo init + repo sync into MPSOC_YOCTO_DIR
    ├── config_yocto_project     # source setupsdk; render local.conf fragments; add meta-mpsoc layer
    ├── build_yocto_project      # source setupsdk; bitbake IMAGE; publish TFTP + refresh NFS root
    ├── create_bootbin           # source setupsdk; bitbake xilinx-bootbin -> BOOT.bin
    └── deploy_buildartifacts    # render boot.scr/boot-sd.scr; publish TFTP artifacts
```

### What each build command does under the hood

- `build_pl` — sources Vivado settings and runs `tclsh build_targets.tcl` in
  `mpsoc/pl/<target>/scripts/`, producing the XSA configured by `MPSOC_XSA_FILE`.
- `install_yocto` — checks/installs Ubuntu packages needed by Vivado/Yocto and
  downloads the Google `repo` tool if needed.
- `build_yocto_repo` — runs `repo init -u <manifest> -b <branch>` (first time)
  and `repo sync` in `MPSOC_YOCTO_DIR` (for example `~/kr260_yocto`).
- `config_yocto_project` — sources `${MPSOC_YOCTO_DIR}/setupsdk`, renders
  `mpsoc-common.conf.in` + `mpsoc-target.conf.in` into
  `build/conf/mpsoc-local.conf`, adds the managed include to
  `build/conf/local.conf`, and runs `bitbake-layers add-layer .../meta-mpsoc`
  when needed.
- `build_yocto_project` — requires a configured tree (`config_yocto_project`),
  sources `setupsdk`, runs `bitbake ${MPSOC_IMAGE_NAME}` (the image recipe,
  recipes/layers, kernel, U-Boot, device tree, bitstream and apps), then
  publishes TFTP artifacts and refreshes the NFS root.
- `create_bootbin` — sources `setupsdk` and runs `bitbake xilinx-bootbin` to
  assemble FSBL + PMUFW + bitstream + ATF + U-Boot into `boot.bin`.
- `deploy_buildartifacts` — no compile: renders `boot.scr`/`boot-sd.scr`, copies
  `Image`, `system.dtb`, `system.bit`, rootfs and boot firmware to the TFTP
  directory, and refreshes the NFS export (skipped when invoked from
  `build_ps` after the image publish).
- `build_ps` — runs `install_yocto` → `build_yocto_repo` →
  `config_yocto_project` → `build_yocto_project` → `create_bootbin` →
  `deploy_buildartifacts`.
- `build_all` — runs `build_pl` then the full `build_ps` flow.

### Inspecting the Yocto build

Use these helpers to see what the wrappers do without leaving the environment:

```bash
build_yocto_env kr260                 # show paths, setupsdk, image, meta-mpsoc
build_yocto_layers kr260              # bitbake-layers show-layers
build_yocto_recipes kr260 'my-module' # bitbake-layers show-recipes <pattern>
build_yocto_shell kr260               # interactive shell with setupsdk sourced
build_yocto_shell kr260 bitbake-layers show-layers
```

Manual equivalent inside `~/.kr260_yocto` (or `MPSOC_YOCTO_DIR`):

```bash
cd ~/kr260_yocto
source setupsdk
bitbake-layers show-layers
bitbake-layers show-recipes 'my-module'
bitbake core-image-minimal
bitbake xilinx-bootbin
```

The layers include upstream Poky/Xilinx layers plus
`mpsoc/ps/common/meta-mpsoc`, which provides the `my-module`,
`mpsoc-hello`, `mpsoc-webserver`, `mpsoc-dma`, and device-tree/bitstream/U-Boot
append recipes.

## Example - change/build/test software
* Add the following to `my_module_cli.cpp`
```c
for (int k=0;k<10;k++) {
  std::cout << "    Hello world!\n";
}
```
* Build and reboot the target
```bash
setupProj_yocto_common
build_yocto_project kr260
ssh root@kr260.local reboot
```
* ssh into target and run my_module
```bash
ssh root@kr260.local
my_module
```
* Verify expected result
```
    backend: UIO /dev/uio4
    Hello world!
    Hello world!
    Hello world!
    Hello world!
    Hello world!
    Hello world!
    Hello world!
    Hello world!
    Hello world!
    Hello world!
```

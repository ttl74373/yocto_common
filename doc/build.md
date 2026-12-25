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

- `build_pl`
  - Sources Xilinx/Vivado settings (`MPSOC_XILINX_TOOLS_PATH`).
  - Runs `tclsh build_targets.tcl` in `mpsoc/pl/<target>/scripts/`.
  - Runs Vivado synthesis + implementation and exports the XSA to `MPSOC_XSA_FILE`.
- `install_yocto`
  - Checks Ubuntu host packages needed by Vivado/Yocto.
  - Installs any missing packages with `apt-get`.
  - Downloads/ensures the Google `repo` tool in `~/.bin/repo`.
- `build_yocto_repo`
  - Runs `repo init -u <manifest> -b <branch>` if `.repo` is missing.
  - Runs `repo sync` in `MPSOC_YOCTO_DIR` (for example `~/kr260_yocto`).
- `config_yocto_project`
  - Sources `${MPSOC_YOCTO_DIR}/setupsdk`.
  - Renders `mpsoc-common.conf.in` and `mpsoc-target.conf.in` into
    `build/conf/mpsoc-local.conf`.
  - Adds the managed `include conf/mpsoc-local.conf` to `build/conf/local.conf`.
  - Adds `mpsoc/ps/common/meta-mpsoc` via `bitbake-layers add-layer`.
- `build_yocto_project`
  - Verifies the Yocto tree is configured.
  - Sources `setupsdk`.
  - Runs `bitbake ${MPSOC_IMAGE_NAME}` to build image, kernel, U-Boot,
    device tree, bitstream, and apps.
  - Publishes TFTP artifacts (`Image`, `system.dtb`, `system.bit`, boot scripts,
    rootfs, boot firmware).
  - Refreshes `/srv/nfs/kr260_rootfs` when present.
- `create_bootbin`
  - Sources `setupsdk`.
  - Runs `bitbake xilinx-bootbin`.
  - Assembles FSBL + PMUFW + bitstream + ATF + U-Boot into `boot.bin`.
- `deploy_buildartifacts`
  - Renders `boot.scr` and `boot-sd.scr` with `mkimage`.
  - Copies `Image`, `system.dtb`, `system.bit`, rootfs, and boot firmware to the
    TFTP/netboot directory.
  - Refreshes the NFS export (skipped when invoked from `build_ps` after the
    image publish).
- `build_ps`
  - Runs `install_yocto`.
  - Runs `build_yocto_repo`.
  - Runs `config_yocto_project`.
  - Runs `build_yocto_project`.
  - Runs `create_bootbin`.
  - Runs `deploy_buildartifacts` with NFS refresh disabled.
- `build_all`
  - Runs `build_pl`.
  - Runs the full `build_ps` flow.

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

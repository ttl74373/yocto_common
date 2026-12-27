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


See [commands.md](commands.md) for the complete command hierarchy and detailed
descriptions.

## Use cases

### Update PS C++: add a Hello World print

1. Edit `mpsoc/ps/modules/my_module/sw/apps/my_module_cli.cpp` and add a print
   loop, for example:

   ```cpp
   for (int k = 0; k < 10; ++k) {
       std::cout << "    Hello world!\n";
   }
   ```

2. Rebuild and publish the updated PS software:

   ```bash
   source setupProj.sh
   build_yocto_project kr260       # rebuild changed PS recipe(s) + publish artifacts
   image_test mpsoc_0_top kr260    # verify on the board over SSH
   ```

   `build_yocto_project` rebuilds only what changed and automatically publishes
   the updated netboot artifacts/NFS root. Reboot the board first if it boots
   from an SD rootfs; an NFS root sees the refreshed rootfs after the publish.
   Use `build_ps kr260` for a full PS build (config, boot firmware, and final
   publish).

   The image test runs `my_module --load 0x1000 --iterations 5` on the board.
   Expected output includes the `Hello world!` lines before `RESULT: PASS`.

### Update PL VHDL

After editing VHDL under `mpsoc/pl/modules/` or the target wrapper/block
diagram:

```bash
source setupProj.sh
build_pl kr260      # Vivado -> new XSA
build_ps kr260      # rebuild DTB/bitstream/boot.bin and publish artifacts
image_test mpsoc_0_top kr260    # verify on the board over SSH
```

`build_all kr260` runs the same `build_pl` + `build_ps` sequence in one command.
Update boot media with `qspi kr260` or `sd kr260` only if the board boots from
QSPI/SD rather than the published netboot/NFS artifacts.

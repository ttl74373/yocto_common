# Build
* `setupProj.sh` sets up the environment for the current shell
* `build_all` builds the mpsoc for the specified target
```bash
source setupProj.sh
build_all kr260
```

## Build command hierarchy

```text
build_all [target]
├── build_pl [target]
│   └── Vivado PL build -> XSA
└── build_ps [target]
    ├── build_deps           # host dependencies
    ├── build_repo           # repo init/sync Yocto manifest
    ├── build_configure      # local.conf + meta-mpsoc layer
    ├── build_yocto_build    # bitbake image
    ├── build_bootbin        # build BOOT.bin (FSBL/PMUFW/bitstream/ATF/U-Boot)
    └── build_deploy         # publish artifacts to TFTP/netboot dir
```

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
build_yocto_build kr260
ssh root@kr260.local reboot
```
* ssh into target and run my_module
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

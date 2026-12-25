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



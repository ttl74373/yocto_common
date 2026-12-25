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



## Quick iteration: changing C++ apps (for example `my_module.cpp`)

With network boot (TFTP kernel/DTB/bitstream + NFS root), a C++-only change
does not require `build_pl`, SD reflashing, or QSPI updates:

```bash
source setupProj.sh
export MPSOC_ASSUME_YES=1       # auto-confirm NFS root refresh

# 1. Optional fast host check:
module_test my_module

# 2. Edit the source, e.g.:
#    mpsoc/modules/my_module/sw/cpp/my_module.cpp
#    mpsoc/modules/my_module/sw/apps/my_module.cpp
#    mpsoc/systems/mpsoc_demo/sw/app/mpsoc-hello.cpp

# 3. Rebuild the image incrementally and publish TFTP + refreshed NFS root:
build_yocto_build kr260

# 4. Run the updated binary on the board (no reboot needed for SW-only changes):
my_module kr260
# or on the board:
#   my_module
#   test-my-module
#   mpsoc-hello selftest --dma-dev /dev/mpsoc_dma
```

Expected: the test prints `RESULT: PASS`.

Only rebuild the other layers when needed:

| Change | Commands |
| --- | --- |
| C++ app/module SW only | `build_yocto_build kr260`, then test over SSH/NFS |
| RTL / PL / XSA | `build_pl kr260`, `build_yocto_build kr260`, reboot board |
| FSBL/PMUFW/U-Boot or QSPI update | `build_bootbin kr260`, then `qspi kr260 ...` |

If target configuration/layers changed, run `build_configure kr260` before
`build_yocto_build kr260`. For a local SD-root board, flash/update the card
after rebuilding; the network-boot NFS root updates automatically when the
NFS refresh is confirmed.

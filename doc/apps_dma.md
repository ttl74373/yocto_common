# DMA tests (`mpsoc-hello` / `mpsoc-dma`)

The DMA test proves that the PS can move data through the PL AXI DMA in simple
mode using a stream loopback:

```text
DDR -> AXI DMA MM2S -> AXI-Stream loopback -> AXI DMA S2MM -> DDR
```

## Components

| Component | Location | Installed as |
| --- | --- | --- |
| Userspace self-test (C++) | `mpsoc/systems/mpsoc_demo/sw/app/mpsoc-hello.cpp` | `/usr/bin/mpsoc-hello` |
| Module C++ library | `mpsoc/modules/my_module/sw/cpp/` (`my_module.hpp` + `my_module.cpp`) | reused by `mpsoc-hello` for AXI-Lite discovery/UIO/register selftest |
| DMA helper kernel module | `mpsoc/ps/common/apps/mpsoc-dma/mpsoc_dma.c` | `/dev/mpsoc_dma`, autoloaded as `mpsoc_dma` |
| Yocto recipes | `mpsoc/ps/common/meta-mpsoc/recipes-apps/mpsoc-hello/` and `recipes-kernel/mpsoc-dma/` | included via `IMAGE_INSTALL` |

## Hardware requirements

The running device tree must contain the PL nodes from the same XSA as the
bitstream:

- AXI-Lite register block node (`my_module@...`, compatible
  `xlnx,my-module*`); `mpsoc-hello` uses the `my_module` C++ library to read its
  `reg` property and optional `xlnx,num-regs` from `/proc/device-tree` and map
  it through UIO (with `/dev/mem` fallback).
- AXI DMA node (`dma@...`, compatible `xlnx,axi-dma-7.1` or
  `xlnx,axi-dma-1.00.a`); the `mpsoc_dma` module reads its `reg` property from
  the device tree to find the DMA base address.

For debugging or old DTBs, overrides still work:

- `mpsoc-hello --reg-base <addr> --reg-count <n>` (AXI-Lite override)
- `mpsoc_dma` module parameter `dma_base=0x...` (DMA override)
- `mpsoc-hello --dma-dev <path>` (default `/dev/mpsoc_dma`)

The target profile's `MPSOC_AXI_LITE_BASE`/`MPSOC_DMA_BASE` values are no longer
passed by the normal host helper; they remain fallback/debug defaults.

The KR260 PL design puts the AXI DMA in simple mode with 64-bit MM/stream
widths, loops `M_AXIS_MM2S` directly into `S_AXIS_S2MM`, and maps the DMA DDR
master path through PS `S_AXI_HP0_FPD`.

## Run from the host

```bash
source setupProj.sh
mpsoc_hello kr260
# if the board uses a different/DHCP address:
MPSOC_BOARD_IP=192.168.1.170 mpsoc_hello kr260
```

This SSHes to the board and runs the installed self-test; AXI-Lite and DMA
addresses are discovered from the device tree.

## Run on the board

```bash
mpsoc-hello selftest --dma-dev /dev/mpsoc_dma
```

Useful options:

```text
mpsoc-hello --help
mpsoc-hello --device-tree /proc/device-tree
mpsoc-hello --axi-only --reg-base 0x80020000 --reg-count 8   # fallback override
mpsoc-hello --dma-only --dma-dev /dev/mpsoc_dma --size 4096
```

Expected successful output ends with:

```text
PASS: AXI-Lite write/read/verify
PASS: AXI-DMA stream loopback write/read/verify
RESULT: PASS
```

## What the DMA test does

- Allocates a userspace buffer of `--size` bytes (default 4096, must be greater
  than zero and at most 1 MiB).
- Fills it with a deterministic byte pattern.
- Calls the `MPSOC_DMA_IOC_LOOPBACK` ioctl on `/dev/mpsoc_dma`.
- The kernel module:
  - Validates the request size (must be an 8-byte multiple, 1 byte..1 MiB).
  - Allocates coherent DMA source/destination buffers with
    `dma_alloc_coherent`.
  - Copies the userspace input into the source buffer.
  - Resets and starts S2MM then MM2S channels.
  - Splits transfers into chunks up to 16376 bytes (`(1 << 14) - 8`) and polls
    both channel status registers with a 2-second timeout per chunk.
  - Copies the received destination buffer back to userspace and returns a
    status code (`0` OK, `1` timeout, `2` hardware error, `3` bad state).
- Userspace verifies every byte of the returned buffer matches the pattern.

## Debugging

Check the module and device:

```bash
ssh root@<board-ip> "ls -l /dev/mpsoc_dma; dmesg | grep mpsoc_dma"
```

If the module did not autoload:

```bash
ssh root@<board-ip> "modprobe mpsoc_dma"
# fallback override if the device tree lacks the DMA node:
ssh root@<board-ip> "modprobe mpsoc_dma dma_base=0x80030000"
```

Common failures:

- **`/dev/mpsoc_dma` missing**: the module failed to load or the image is old
  (rebuild/flash the image). Check `dmesg`.
- **AXI-Lite node not found**: the DTB is missing the `my_module`
  node (or the overlay was not bundled). Rebuild the DTB/bitstream from the
  same XSA, or fall back with `mpsoc-hello --axi-only --reg-base 0x80020000
  --reg-count 8`.
- **AXI-Lite magic check fails**: wrong/stale PL bitstream or DTB; rebuild the
  XSA, PL bitstream, boot firmware, and device tree from the same build.
- **DMA node not found or DMA timeout**: verify the DT has the AXI DMA node,
  the PL has the DMA at the configured base, `S_AXI_HP0_FPD` is connected, and
  the bitstream matches the device tree. Check `dmesg` for the DT node/base
  printed by `mpsoc_dma` and its `MM2S_DMASR`/`S2MM_DMASR` dump.
- **Size errors**: use a size that is a multiple of 8 bytes and no larger than
  1 MiB; the default 4096 bytes is safe.

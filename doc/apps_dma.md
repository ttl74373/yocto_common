# DMA tests (`mpsoc-hello` / `mpsoc-dma`)

The DMA test proves that the PS can move data through the PL AXI DMA in simple
mode using a stream loopback:

```text
DDR -> AXI DMA MM2S -> AXI-Stream loopback -> AXI DMA S2MM -> DDR
```

## Components

| Component | Location | Installed as |
| --- | --- | --- |
| Userspace self-test (C++) | `mpsoc/ps/common/apps/mpsoc-hello/mpsoc-hello.cpp` | `/usr/bin/mpsoc-hello` |
| DMA helper kernel module | `mpsoc/ps/common/apps/mpsoc-dma/mpsoc_dma.c` | `/dev/mpsoc_dma`, autoloaded as `mpsoc_dma` |
| Yocto recipes | `mpsoc/ps/common/meta-mpsoc/recipes-apps/mpsoc-hello/` and `recipes-kernel/mpsoc-dma/` | included via `IMAGE_INSTALL` |

## Hardware requirements

The target profile must define:

- AXI-Lite register block base: `MPSOC_AXI_LITE_BASE` (KR260 default
  `0x80020000`).
- AXI DMA register base: `MPSOC_DMA_BASE` (KR260 default `0x80030000`); the
  `mpsoc_dma` module also accepts `dma_base=0x...` as a module parameter.
- DMA device: `MPSOC_DMA_DEV` (default `/dev/mpsoc_dma`).
- A working PL bitstream built from the same XSA as the running device tree.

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

This SSHes to `root@$MPSOC_BOARD_IP` and runs the installed self-test with the
target profile's AXI-Lite/DMA settings.

## Run on the board

```bash
mpsoc-hello selftest --reg-base 0x80020000 --dma-dev /dev/mpsoc_dma
```

Useful options:

```text
mpsoc-hello --help
mpsoc-hello --axi-only --reg-base 0x80020000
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
# or with a non-default DMA base:
ssh root@<board-ip> "modprobe mpsoc_dma dma_base=0x80030000"
```

Common failures:

- **`/dev/mpsoc_dma` missing**: the module failed to load or the image is old
  (rebuild/flash the image). Check `dmesg`.
- **AXI-Lite magic check fails**: wrong/stale PL bitstream or DTB; rebuild the
  XSA, PL bitstream, boot firmware, and device tree from the same build.
- **DMA timeout or `DMA error`**: verify the PL has the DMA at the configured
  base, `S_AXI_HP0_FPD` is connected, and the bitstream matches the device
  tree. Check `dmesg` for the module's `MM2S_DMASR`/`S2MM_DMASR` dump.
- **Size errors**: use a size that is a multiple of 8 bytes and no larger than
  1 MiB; the default 4096 bytes is safe.

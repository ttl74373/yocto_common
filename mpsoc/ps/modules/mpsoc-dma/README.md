# mpsoc-dma

Generic AXI DMA userspace loopback helper kernel module, installed as
`/dev/mpsoc_dma` and autoloaded as `mpsoc_dma`.

The driver discovers the Xilinx AXI DMA node from the Linux device tree
(`xlnx,axi-dma-*` compatible strings), with a `dma_base` module parameter as a
debug override, and exposes an ioctl for simple-mode MM2S/S2MM loopback tests
used by `mpsoc-hello`.

```text
mpsoc/ps/modules/mpsoc-dma/
  README.md
  Makefile
  mpsoc_dma.c
```

Packaged by `mpsoc/ps/common/meta-mpsoc/recipes-kernel/mpsoc-dma/`.

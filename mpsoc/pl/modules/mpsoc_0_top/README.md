# mpsoc_0_top — PL top-level module

Target-agnostic PL top level for the `mpsoc_0_top` image. It instantiates the
reusable `my_module` register block and exposes its AXI4-Lite slave interface
for the target-specific block diagram to connect.

```text
mpsoc/pl/modules/mpsoc_0_top/
  README.md
  rtl/mpsoc_0_top.vhd       target-agnostic top level (instantiates my_module)
```

Target-specific integration lives under `mpsoc/pl/images/<image>/<target>/`.
For KR260, the block diagram is defined by
`mpsoc/pl/images/mpsoc_0_top/kr260/ip/block_diagram.tcl`; it instantiates this
module inside the Zynq PS/AXI/DMA/GPIO design. The generated block-diagram
wrapper is instantiated by
`mpsoc/pl/images/mpsoc_0_top/kr260/src/mpsoc_0_top_kr260.vhd`, which is the
target VHDL top level and uses the KR260 constraints in
`mpsoc/pl/images/mpsoc_0_top/kr260/src/mpsoc_0_top_kr260.xdc`.

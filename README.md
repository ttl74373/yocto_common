# yocto_common
A push-button vivado + yocto build flow with example project targeting various dev boards
- Vivado PL build for the selected target board (including the AXI-Lite +
  AXI-DMA demo IP)
- Yocto Linux image build using the Xilinx `rel-v2024.2` manifest
- SD card image flashing and optional TFTP/NFS boot helpers
- A standard C++ `mpsoc-hello` app that tests PS<->PL communication:
  - AXI-Lite write/read/verify
  - AXI-MM DMA stream loopback write/read/verify

## Documentation

- [Repository layout](doc/repository_layout.md)
- [Available targets](doc/available_targets.md)
- [Prerequisites (all targets)](doc/prerequisites.md)
- [Step-by-step instructions (general)](doc/step_by_step_instructions.md)
- [One-shot build](doc/one_shot_build.md)
- [Useful overrides](doc/useful_overrides.md)
- [More documentation](doc/more_documentation.md)

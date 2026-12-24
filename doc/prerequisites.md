# Prerequisites
- Supported Ubuntu Linux host (22.04 LTS recommended) with plenty of disk space.
- AMD/Xilinx Vivado/Vitis 2024.2 installed at
  `/opt/Xilinx/Vivado/2024.2` (override `MPSOC_XILINX_TOOLS_PATH` in the
  target profile if yours is elsewhere).
- A Xilinx license that allows the IP used by the PL design.
- The target board, an SD card (or USB card reader/stick for boot media), USB
  serial cable, Ethernet cable, and power supply.
- Ability to update the board's QSPI boot firmware from U-Boot (or Vivado/JTAG)
  when the XSA/PL design changes. The QSPI `BOOT.bin` must be built from the
  same XSA as the Linux DTB/bitstream (`mpsoc_bootbin <target>`); an old QSPI
  firmware results in a Linux `SError` when PL AXI peripherals are probed.
- `sudo` access on the host for package installs and SD/TFTP/NFS setup.


## Optional host validation tools

For host-side `mpsoc_module_test` / `mpsoc_ci` checks (no Vivado/board needed):

- `bash`, `python3`, and `g++` (C++17) for metadata, Python, and C++ checks.
- `ghdl` optionally for module RTL unit simulations (`mpsoc_ci` skips GHDL with
  a warning if `ghdl` is not installed).

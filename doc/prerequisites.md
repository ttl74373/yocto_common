# Prerequisites (all targets)

- Supported Ubuntu Linux host (22.04 LTS recommended) with plenty of disk space.
- AMD/Xilinx Vivado/Vitis 2024.2 installed at
  `/opt/Xilinx/Vivado/2024.2` (override `MPSOC_XILINX_TOOLS_PATH` in the
  target profile if yours is elsewhere).
- A Xilinx license that allows the IP used by the PL design.
- The target board, an SD card, USB serial cable, Ethernet cable, and power
  supply.
- `sudo` access on the host for package installs and SD/TFTP/NFS setup.

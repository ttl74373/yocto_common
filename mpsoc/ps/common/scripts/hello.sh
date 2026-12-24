mpsoc_serial_console() {
  mpsoc_select_target "${1:-}" || return 1
  mpsoc_require_cmd minicom || {
    mpsoc_err "minicom is not installed. Install it with: sudo apt-get install minicom"
    return 1
  }
  mpsoc_log ">>> Opening serial console on ${MPSOC_SERIAL_DEV} (Ctrl-A X to exit)..."
  minicom -D "${MPSOC_SERIAL_DEV}"
}

mpsoc_board_prompts() {
  mpsoc_select_target "${1:-}" || return 1
  local board_addr
  board_addr=$(mpsoc_board_addr)
  cat <<EOF
>>> Board setup steps for ${MPSOC_TARGET_DESCRIPTION:-${MPSOC_TARGET}}:

1. Flash the SD card:
     mpsoc_sd ${MPSOC_TARGET}

2. Plug the SD card into the board, connect the serial cable, and connect
   Ethernet. ${MPSOC_ETHERNET_NOTE:-}

   Make sure QSPI has a BOOT.bin built from the same XSA (run
   'mpsoc_bootbin ${MPSOC_TARGET}' and 'mpsoc_qspi ${MPSOC_TARGET} <boot_partition>'
   once if the board still has old QSPI boot firmware; the first boot flashes
   QSPI automatically and resets).

3. Open a serial console on the host:
     mpsoc_serial ${MPSOC_TARGET}
   (manual command: sudo minicom -D ${MPSOC_SERIAL_DEV})

4. Power-cycle the board. To interrupt U-Boot, press Enter during boot.
   The boot.scr on the boot partition loads and programs ${MPSOC_BITSTREAM_NAME}
   before starting Linux. If booting over TFTP, make sure the U-Boot network
   settings match and program the bitstream before booting:
     setenv ipaddr ${MPSOC_UBOOT_IPADDR}
     setenv serverip ${MPSOC_UBOOT_SERVERIP}
     setenv bootargs "${MPSOC_UBOOT_BOOTARGS}"
     setenv bitstream_addr ${MPSOC_BITSTREAM_ADDR}
     tftpboot \${bitstream_addr} ${MPSOC_BITSTREAM_NAME}
     fpga loadb 0 \${bitstream_addr} \${filesize}
     tftpboot \${kernel_addr_r} ${MPSOC_KERNEL_IMAGE_NAME}
     tftpboot \${fdt_addr_r} ${MPSOC_DTB_NAME}
     booti \${kernel_addr_r} - \${fdt_addr_r}

   To set the host Ethernet IP for the board network:
     sudo ip addr add ${MPSOC_HOST_TFTP_IP}/24 dev eth0
     sudo ip link set eth0 up

5. After Linux boots, test the network and SSH:
     ping ${MPSOC_HOST_TFTP_IP}
     ssh ${MPSOC_BOARD_USER}@${board_addr}

6. Run the standard PL hello-world self-test:
     mpsoc_hello ${MPSOC_TARGET}
   (on the board: mpsoc-hello selftest --reg-base ${MPSOC_AXI_LITE_BASE} --dma-dev ${MPSOC_DMA_DEV})

   Expected output ends with PASS for both AXI-Lite and AXI-DMA loopback.

7. Open the example_vhdl_module register control GUI:
     mpsoc_webserver ${MPSOC_TARGET} --open
   (or browse to $(mpsoc_webserver_url); the board also runs
   /usr/bin/mpsoc-webserver automatically via mpsoc-webserver.service)
EOF
}

mpsoc_hello_run() {
  mpsoc_select_target "${1:-}" || return 1
  mpsoc_require_cmd ssh || return 1
  local remote_cmd board_addr
  board_addr=$(mpsoc_board_addr)
  remote_cmd="mpsoc-hello selftest --reg-base ${MPSOC_AXI_LITE_BASE} --dma-dev ${MPSOC_DMA_DEV}"
  mpsoc_log ">>> Running hello-world on ${MPSOC_BOARD_USER}@${board_addr}..."
  mpsoc_log "    Remote command: ${remote_cmd}"
  ssh "${MPSOC_BOARD_USER}@${board_addr}" "${remote_cmd}"
}

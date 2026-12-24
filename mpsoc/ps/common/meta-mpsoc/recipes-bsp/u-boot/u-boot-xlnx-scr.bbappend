FILESEXTRAPATHS:prepend := "${THISDIR}/files:"
SRC_URI += "file://mpsoc-boot.cmd"

MPSOC_KERNEL_IMAGE_NAME ?= "Image"
MPSOC_DTB_NAME ?= "system.dtb"
MPSOC_BITSTREAM_NAME ?= "system.bit"
MPSOC_QSPI_UPDATE_NAME ?= "qspi_update.bin"
MPSOC_QSPI_ERASE_SIZE ?= "0xd00000"
MPSOC_QSPI_FLASH_SIZE ?= "0x4000000"
MPSOC_QSPI_UPDATE_OFFSET ?= "0x200000"

# Replace the packaged boot.scr with a script that programs the PL bitstream
# shipped in the boot partition before starting the kernel. The stock Xilinx
# generic boot script does not load a bitstream, which leaves the PL AXI nodes
# present in our device tree unresponsive (Linux hangs during early init).
do_compile:append() {
    sed -e 's/@@MPSOC_KERNEL_IMAGE@@/${MPSOC_KERNEL_IMAGE_NAME}/g' \
        -e 's/@@MPSOC_DTB@@/${MPSOC_DTB_NAME}/g' \
        -e 's/@@MPSOC_BITSTREAM@@/${MPSOC_BITSTREAM_NAME}/g' \
        -e 's/@@MPSOC_QSPI_UPDATE_NAME@@/${MPSOC_QSPI_UPDATE_NAME}/g' \
        -e 's/@@MPSOC_QSPI_ERASE_SIZE@@/${MPSOC_QSPI_ERASE_SIZE}/g' \
        -e 's/@@MPSOC_QSPI_FLASH_SIZE@@/${MPSOC_QSPI_FLASH_SIZE}/g' \
        -e 's/@@MPSOC_QSPI_UPDATE_OFFSET@@/${MPSOC_QSPI_UPDATE_OFFSET}/g' \
        "${WORKDIR}/mpsoc-boot.cmd" > "${WORKDIR}/mpsoc-boot.cmd.rendered"
    mkimage -A arm64 -T script -C none -n "mpsoc boot script" \
        -d "${WORKDIR}/mpsoc-boot.cmd.rendered" boot.scr
}

SUMMARY = "MPSOC AXI DMA userspace loopback helper kernel module"
DESCRIPTION = "Exposes /dev/mpsoc_dma so mpsoc-hello can run an AXI DMA \
simple-mode MM2S/S2MM stream loopback test without a custom driver per target."
LICENSE = "MIT"
LIC_FILES_CHKSUM = "file://${COMMON_LICENSE_DIR}/MIT;md5=0835ade698e0bcf8506ecda2f7b4f302"

inherit module

FILESEXTRAPATHS:prepend := "${THISDIR}/../../../apps/mpsoc-dma:"
SRC_URI = "file://Makefile file://mpsoc_dma.c"

S = "${WORKDIR}"
KERNEL_MODULE_AUTOLOAD += "mpsoc_dma"
RPROVIDES:${PN} += "kernel-module-mpsoc-dma"

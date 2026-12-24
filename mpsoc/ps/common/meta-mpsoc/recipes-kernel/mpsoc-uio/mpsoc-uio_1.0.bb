SUMMARY = "UIO configuration for example_vhdl_module"
DESCRIPTION = "Configures uio_pdrv_genirq to bind device-tree nodes compatible with generic-uio."
LICENSE = "MIT"
LIC_FILES_CHKSUM = "file://${COMMON_LICENSE_DIR}/MIT;md5=0835ade698e0bcf8506ecda2f7b4f302"

SRC_URI = "file://uio_pdrv_genirq.conf"

S = "${WORKDIR}"

inherit allarch

do_install() {
    install -d ${D}${sysconfdir}/modprobe.d
    install -m 0644 ${WORKDIR}/uio_pdrv_genirq.conf ${D}${sysconfdir}/modprobe.d/uio_pdrv_genirq.conf
}

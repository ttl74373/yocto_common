SUMMARY = "PL bitstream extracted from the target XSA"
LICENSE = "CLOSED"

PROVIDES = "virtual/bitstream"

MPSOC_BITSTREAM_NAME ?= "system.bit"

SRC_URI = "file://${MPSOC_XSA_PATH}"
DEPENDS += "unzip-native"

S = "${WORKDIR}"

inherit deploy

do_configure[noexec] = "1"
do_compile[noexec] = "1"

do_install() {
    install -d ${D}/boot ${D}/boot/bitstream
    unzip -p "${WORKDIR}${MPSOC_XSA_PATH}" '*.bit' > "${D}/boot/${MPSOC_BITSTREAM_NAME}"
    if [ ! -s "${D}/boot/${MPSOC_BITSTREAM_NAME}" ]; then
        bbfatal "Failed to extract a .bit file from ${MPSOC_XSA_PATH}"
    fi
    install -m 0644 "${D}/boot/${MPSOC_BITSTREAM_NAME}" "${D}/boot/bitstream/download-${MACHINE}.bit"
    ln -sf "download-${MACHINE}.bit" "${D}/boot/bitstream/${MPSOC_BITSTREAM_NAME}"
}

SYSROOT_DIRS += "/boot"
FILES:${PN} += "/boot/${MPSOC_BITSTREAM_NAME} /boot/bitstream/*"

do_deploy() {
    install -d ${DEPLOYDIR}
    install -m 0644 "${D}/boot/${MPSOC_BITSTREAM_NAME}" "${DEPLOYDIR}/${MPSOC_BITSTREAM_NAME}"
}
addtask deploy after do_install before do_build

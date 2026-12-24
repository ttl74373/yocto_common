SUMMARY = "example_vhdl_module AXI-Lite register webserver and test"
DESCRIPTION = "Web GUI and command-line test for the example_vhdl_module \
AXI4-Lite register block discovered from the Linux device tree."
LICENSE = "MIT"
LIC_FILES_CHKSUM = "file://${COMMON_LICENSE_DIR}/MIT;md5=0835ade698e0bcf8506ecda2f7b4f302"

FILESEXTRAPATHS:prepend := "${THISDIR}/files:${THISDIR}/../../../../python:"
SRC_URI = " \
    file://example_vhdl_module.py \
    file://mpsoc_webserver.py \
    file://test_example_vhdl_module.py \
    file://static/index.html \
    file://static/app.js \
    file://static/style.css \
    file://mpsoc-webserver.service \
"

inherit systemd

SYSTEMD_SERVICE:${PN} = "mpsoc-webserver.service"
SYSTEMD_AUTO_ENABLE:${PN} ?= "enable"

RDEPENDS:${PN} += " \
    python3-core \
    python3-json \
    python3-mmap \
    python3-netclient \
    python3-netserver \
    python3-threading \
"

S = "${WORKDIR}"
MPSOC_PYTHON_DIR = "${libdir}/mpsoc-python"

do_compile[noexec] = "1"

do_install() {
    install -d ${D}${MPSOC_PYTHON_DIR}/static ${D}${bindir}
    install -m 0644 ${WORKDIR}/example_vhdl_module.py ${D}${MPSOC_PYTHON_DIR}/
    install -m 0755 ${WORKDIR}/mpsoc_webserver.py ${D}${MPSOC_PYTHON_DIR}/
    install -m 0755 ${WORKDIR}/test_example_vhdl_module.py ${D}${MPSOC_PYTHON_DIR}/
    install -m 0644 ${WORKDIR}/static/index.html ${D}${MPSOC_PYTHON_DIR}/static/
    install -m 0644 ${WORKDIR}/static/app.js ${D}${MPSOC_PYTHON_DIR}/static/
    install -m 0644 ${WORKDIR}/static/style.css ${D}${MPSOC_PYTHON_DIR}/static/

    printf '#!/bin/sh\nexec python3 %s/mpsoc_webserver.py "$@"\n' "${MPSOC_PYTHON_DIR}" \
        > ${D}${bindir}/mpsoc-webserver
    printf '#!/bin/sh\nexec python3 %s/test_example_vhdl_module.py "$@"\n' "${MPSOC_PYTHON_DIR}" \
        > ${D}${bindir}/test-example-vhdl-module
    chmod 0755 ${D}${bindir}/mpsoc-webserver ${D}${bindir}/test-example-vhdl-module

    install -d ${D}${systemd_system_unitdir}
    install -m 0644 ${WORKDIR}/mpsoc-webserver.service ${D}${systemd_system_unitdir}/
}

FILES:${PN} += "${MPSOC_PYTHON_DIR}"

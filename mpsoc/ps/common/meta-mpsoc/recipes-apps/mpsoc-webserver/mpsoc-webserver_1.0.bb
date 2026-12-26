SUMMARY = "my_module AXI-Lite register webserver and test"
DESCRIPTION = "Web GUI and command-line test for the my_module \
AXI4-Lite register block discovered from the Linux device tree."
LICENSE = "MIT"
LIC_FILES_CHKSUM = "file://${COMMON_LICENSE_DIR}/MIT;md5=0835ade698e0bcf8506ecda2f7b4f302"

FILESEXTRAPATHS:prepend := "${THISDIR}/files:${MPSOC_CONTRACTS_DIR}/my_module:${MPSOC_PS_MODULES_DIR}/my_module/sw:${MPSOC_PS_MODULES_DIR}/common/python:${MPSOC_PS_MODULES_DIR}/common/tests:${MPSOC_PS_MODULES_DIR}/webserver:"
SRC_URI = " \
    file://module.json \
    file://python/my_module.py \
    file://tests/test_my_module.py \
    file://mpsoc_module.py \
    file://module_test_cli.py \
    file://module_registry.py \
    file://mpsoc_webserver.py \
    file://static/index.html \
    file://static/app.js \
    file://static/style.css \
    file://static/modules.html \
    file://static/modules.js \
    file://web/app.js \
    file://web/style.css \
    file://web/pages/counter.html \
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
    install -d ${D}${MPSOC_PYTHON_DIR}/static ${D}${bindir} \
        ${D}${datadir}/mpsoc/modules/my_module/web/pages
    install -m 0644 ${WORKDIR}/module.json ${D}${datadir}/mpsoc/modules/my_module/module.json
    install -m 0644 ${WORKDIR}/python/my_module.py ${D}${MPSOC_PYTHON_DIR}/
    install -m 0644 ${WORKDIR}/mpsoc_module.py ${D}${MPSOC_PYTHON_DIR}/
    install -m 0644 ${WORKDIR}/module_test_cli.py ${D}${MPSOC_PYTHON_DIR}/
    install -m 0644 ${WORKDIR}/module_registry.py ${D}${MPSOC_PYTHON_DIR}/
    install -m 0755 ${WORKDIR}/mpsoc_webserver.py ${D}${MPSOC_PYTHON_DIR}/
    install -m 0755 ${WORKDIR}/tests/test_my_module.py ${D}${MPSOC_PYTHON_DIR}/
    install -m 0644 ${WORKDIR}/static/index.html ${D}${MPSOC_PYTHON_DIR}/static/
    install -m 0644 ${WORKDIR}/static/app.js ${D}${MPSOC_PYTHON_DIR}/static/
    install -m 0644 ${WORKDIR}/static/style.css ${D}${MPSOC_PYTHON_DIR}/static/
    install -m 0644 ${WORKDIR}/static/modules.html ${D}${MPSOC_PYTHON_DIR}/static/
    install -m 0644 ${WORKDIR}/static/modules.js ${D}${MPSOC_PYTHON_DIR}/static/
    install -m 0644 ${WORKDIR}/web/app.js ${D}${datadir}/mpsoc/modules/my_module/web/app.js
    install -m 0644 ${WORKDIR}/web/style.css ${D}${datadir}/mpsoc/modules/my_module/web/style.css
    install -m 0644 ${WORKDIR}/web/pages/counter.html \
        ${D}${datadir}/mpsoc/modules/my_module/web/pages/counter.html

    printf '#!/bin/sh\nexec python3 %s/mpsoc_webserver.py "$@"\n' "${MPSOC_PYTHON_DIR}" \
        > ${D}${bindir}/mpsoc-webserver
    printf '#!/bin/sh\nexec python3 %s/test_my_module.py "$@"\n' "${MPSOC_PYTHON_DIR}" \
        > ${D}${bindir}/test-my-module
    chmod 0755 ${D}${bindir}/mpsoc-webserver ${D}${bindir}/test-my-module

    install -d ${D}${systemd_system_unitdir}
    install -m 0644 ${WORKDIR}/mpsoc-webserver.service ${D}${systemd_system_unitdir}/
}

FILES:${PN} += "${MPSOC_PYTHON_DIR} ${datadir}/mpsoc/modules"

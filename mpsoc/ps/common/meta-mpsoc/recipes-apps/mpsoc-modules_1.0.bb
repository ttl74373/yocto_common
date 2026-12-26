SUMMARY = "MPSOC module contracts, Python adapters, tests, and module web assets"
DESCRIPTION = "Convention-based packaging for all enabled PS modules: installs \
contract module.json, optional Python adapters/tests, module web UI assets, and \
the shared Python module runtime."
LICENSE = "MIT"
LIC_FILES_CHKSUM = "file://${COMMON_LICENSE_DIR}/MIT;md5=0835ade698e0bcf8506ecda2f7b4f302"

inherit allarch

SRC_URI = ""
S = "${WORKDIR}"

do_fetch[noexec] = "1"
do_unpack[noexec] = "1"
do_compile[noexec] = "1"

do_install() {
    install -d ${D}${libdir}/mpsoc-python

    install -m 0644 "${MPSOC_PS_MODULES_DIR}/common/python/mpsoc_module.py" \
        ${D}${libdir}/mpsoc-python/
    install -m 0644 "${MPSOC_PS_MODULES_DIR}/common/tests/module_test_cli.py" \
        ${D}${libdir}/mpsoc-python/

    for module in ${MPSOC_SYSTEM_MODULES}; do
        ps_sw="${MPSOC_PS_MODULES_DIR}/$module/sw"
        contract="${MPSOC_CONTRACTS_DIR}/$module"

        if [ -f "$contract/module.json" ]; then
            install -d ${D}${datadir}/mpsoc/modules/$module
            install -m 0644 "$contract/module.json" \
                ${D}${datadir}/mpsoc/modules/$module/module.json
        fi

        if [ -d "$ps_sw/python" ]; then
            for module_py in "$ps_sw"/python/*.py; do
                [ -f "$module_py" ] || continue
                install -m 0644 "$module_py" ${D}${libdir}/mpsoc-python/
            done
        fi

        if [ -f "$ps_sw/tests/test_$module.py" ]; then
            install -m 0755 "$ps_sw/tests/test_$module.py" \
                ${D}${libdir}/mpsoc-python/
            install -d ${D}${bindir}
            printf '#!/bin/sh\nexec python3 %s/test_%s.py "$@"\n' \
                "${libdir}/mpsoc-python" "$module" > ${D}${bindir}/test-$module
            chmod 0755 ${D}${bindir}/test-$module
        fi

        if [ -d "$ps_sw/web" ]; then
            install -d ${D}${datadir}/mpsoc/modules/$module/web
            cp -R "$ps_sw/web/." ${D}${datadir}/mpsoc/modules/$module/web/
        fi
    done
}

FILES:${PN} += "${libdir}/mpsoc-python ${datadir}/mpsoc/modules ${bindir}/test-*"

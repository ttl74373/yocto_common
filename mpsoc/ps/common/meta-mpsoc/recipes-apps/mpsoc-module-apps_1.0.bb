SUMMARY = "Convention-based MPSOC module CLI apps"
DESCRIPTION = "Builds a standard C++ CLI app for every enabled module that \
provides sw/cpp + sw/apps/<module>_cli.cpp using the shared PS module runtime."
LICENSE = "MIT"
LIC_FILES_CHKSUM = "file://${COMMON_LICENSE_DIR}/MIT;md5=0835ade698e0bcf8506ecda2f7b4f302"

inherit python3native

SRC_URI = ""
S = "${WORKDIR}"

do_fetch[noexec] = "1"
do_unpack[noexec] = "1"
do_configure[noexec] = "1"

do_compile() {
    install -d ${B}/include
    for module in ${MPSOC_SYSTEM_MODULES}; do
        module_sw="${MPSOC_PS_MODULES_DIR}/$module/sw"
        module_app="$module_sw/apps/$module"_cli.cpp
        [ -f "$module_app" ] || continue
        [ -f "$module_sw/cpp/$module.cpp" ] || continue

        MPSOC_CONTRACTS_DIR="${MPSOC_CONTRACTS_DIR}" \
            ${PYTHON} "${MPSOC_COMMON_DIR}/scripts/module_meta.py" \
            render-cpp "$module" --output "${B}/include/$module"_contract.hpp

        ${CXX} ${CXXFLAGS} -std=c++17 -O2 -Wall -Wextra \
            -I "${B}/include" \
            -I "${MPSOC_PS_MODULES_DIR}/common/cpp/include" \
            -I "${MPSOC_PS_MODULES_DIR}/common/apps/include" \
            -I "$module_sw/cpp/include" \
            "${MPSOC_PS_MODULES_DIR}/common/cpp/mpsoc_module.cpp" \
            "${MPSOC_PS_MODULES_DIR}/common/apps/module_cli.cpp" \
            "$module_sw/cpp/$module.cpp" "$module_app" \
            -o "${B}/$module" ${LDFLAGS}
    done
}

do_install() {
    install -d ${D}${bindir}
    for module in ${MPSOC_SYSTEM_MODULES}; do
        [ -f "${B}/$module" ] || continue
        install -m 0755 "${B}/$module" ${D}${bindir}/$module
    done
}

FILES:${PN} += "${bindir}"

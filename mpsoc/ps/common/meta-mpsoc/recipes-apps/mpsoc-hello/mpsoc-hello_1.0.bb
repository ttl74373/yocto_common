SUMMARY = "MPSOC PS<->PL hello-world self-test (AXI-Lite and AXI-DMA loopback)"
DESCRIPTION = "Standard demo C++ application for all MPSOC targets. \
Verifies an AXI-Lite register block and an AXI-DMA stream loopback."
LICENSE = "MIT"
LIC_FILES_CHKSUM = "file://${COMMON_LICENSE_DIR}/MIT;md5=0835ade698e0bcf8506ecda2f7b4f302"

FILESEXTRAPATHS:prepend := "${MPSOC_SYSTEMS_DIR}/mpsoc_demo/sw/app:${MPSOC_PS_MODULES_DIR}/my_module/sw:${MPSOC_PS_MODULES_DIR}/common:${MPSOC_CONTRACTS_DIR}/my_module:${MPSOC_COMMON_DIR}/scripts:"
SRC_URI = " \
    file://mpsoc-hello.cpp \
    file://cpp/include/my_module.hpp \
    file://cpp/my_module.cpp \
    file://cpp/include/mpsoc_module.hpp \
    file://cpp/mpsoc_module.cpp \
    file://module.json \
    file://module_meta.py \
"

inherit python3native

S = "${WORKDIR}"
B = "${WORKDIR}/build"

do_compile() {
    install -d ${B}/include
    MPSOC_CONTRACTS_DIR="${MPSOC_CONTRACTS_DIR}" \
        ${PYTHON} ${S}/module_meta.py render-cpp my_module \
        --output ${B}/include/my_module_contract.hpp
    ${CXX} ${CXXFLAGS} -std=c++17 -O2 -Wall -Wextra \
        -I ${B}/include -I ${S}/cpp/include \
        ${S}/cpp/mpsoc_module.cpp ${S}/cpp/my_module.cpp ${S}/mpsoc-hello.cpp \
        -o ${B}/mpsoc-hello ${LDFLAGS}
}

do_install() {
    install -d ${D}${bindir}
    install -m 0755 ${B}/mpsoc-hello ${D}${bindir}/mpsoc-hello
}

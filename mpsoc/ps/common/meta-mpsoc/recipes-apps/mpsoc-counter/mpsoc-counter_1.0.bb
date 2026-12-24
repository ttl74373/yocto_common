SUMMARY = "MPSOC PL/PS counter register example application"
DESCRIPTION = "Small C++ application that locates the example_vhdl_module \
AXI-Lite register block via the Linux device tree, loads the 32-bit counter \
register, and prints counter reads in a loop."
LICENSE = "MIT"
LIC_FILES_CHKSUM = "file://${COMMON_LICENSE_DIR}/MIT;md5=0835ade698e0bcf8506ecda2f7b4f302"

FILESEXTRAPATHS:prepend := "${THISDIR}/../../../apps/mpsoc-counter:"
SRC_URI = "file://mpsoc-counter.cpp"

S = "${WORKDIR}"
B = "${WORKDIR}/build"

do_compile() {
    install -d ${B}
    ${CXX} ${CXXFLAGS} -std=c++17 -O2 -Wall -Wextra \
        ${S}/mpsoc-counter.cpp -o ${B}/mpsoc-counter ${LDFLAGS}
}

do_install() {
    install -d ${D}${bindir}
    install -m 0755 ${B}/mpsoc-counter ${D}${bindir}/mpsoc-counter
}

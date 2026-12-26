SUMMARY = "MPSOC PL/PS counter register example application"
DESCRIPTION = "Small C++ application that locates the my_module \
AXI-Lite register block via the Linux device tree, loads the 32-bit counter \
register, and prints counter reads in a loop."
LICENSE = "MIT"
LIC_FILES_CHKSUM = "file://${COMMON_LICENSE_DIR}/MIT;md5=0835ade698e0bcf8506ecda2f7b4f302"

FILESEXTRAPATHS:prepend := "${MPSOC_PS_MODULES_DIR}/my_module/sw:${MPSOC_PS_MODULES_DIR}/common:"
SRC_URI = " \
    file://cpp/include/my_module.hpp \
    file://cpp/my_module.cpp \
    file://cpp/include/mpsoc_module.hpp \
    file://cpp/mpsoc_module.cpp \
    file://apps/include/module_cli.hpp \
    file://apps/module_cli.cpp \
    file://apps/my_module_cli.cpp \
"

S = "${WORKDIR}"
B = "${WORKDIR}/build"

do_compile() {
    install -d ${B}
    ${CXX} ${CXXFLAGS} -std=c++17 -O2 -Wall -Wextra \
        -I ${S}/cpp/include -I ${S}/apps/include \
        ${S}/cpp/mpsoc_module.cpp ${S}/cpp/my_module.cpp \
        ${S}/apps/module_cli.cpp ${S}/apps/my_module_cli.cpp \
        -o ${B}/my_module ${LDFLAGS}
}

do_install() {
    install -d ${D}${bindir}
    install -m 0755 ${B}/my_module ${D}${bindir}/my_module
}

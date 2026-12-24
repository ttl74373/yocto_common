FILESEXTRAPATHS:prepend := "${THISDIR}/../../../../../pl/modules/example_vhdl_module/dts:"

# Compile the shared example_vhdl_module overlay to example_vhdl_module.dtbo
# and deploy it alongside the other device-tree blobs.
EXTRA_DT_FILES += "example_vhdl_module.dtso"

# Apply the overlay to the generated base DTB and to the final board DTBs
# produced by meta-kria's UBOOT_DTFILES_BUNDLE step. This works regardless of
# whether this append runs before or after the board overlay append.
devicetree_do_compile:append() {
    import subprocess

    b = d.getVar("B") or "."
    overlay = os.path.join(b, "example_vhdl_module.dtbo")
    if not os.path.isfile(overlay):
        bb.warn("example_vhdl_module.dtbo was not built; skipping overlay")
        return

    targets = []

    base_dtb = d.getVar("DTB_FILE_NAME") or ""
    if base_dtb:
        targets.append(base_dtb)

    base_name = (d.getVar("BASE_DTS") or "system-top") + ".dtb"
    targets.append(base_name)

    if d.getVar("UBOOT_DTFILES_BUNDLE"):
        prefix = d.getVar("UBOOT_DTFILE_PREFIX") or ""
        for dtsfile in (d.getVar("UBOOT_DT_FILES") or "").split():
            dtname = os.path.splitext(os.path.basename(dtsfile))[0]
            targets.append("%s-%s.dtb" % (prefix, dtname))

    for target in sorted(set(targets)):
        path = target if os.path.isabs(target) else os.path.join(b, target)
        if not os.path.isfile(path):
            continue
        output = path + ".mpsoc-overlay"
        subprocess.run(
            ["fdtoverlay", "-o", output, "-i", path, overlay],
            check=True,
            stdout=subprocess.PIPE,
            stderr=subprocess.STDOUT,
        )
        os.replace(output, path)
        bb.note("Applied %s to %s" % (overlay, path))
}

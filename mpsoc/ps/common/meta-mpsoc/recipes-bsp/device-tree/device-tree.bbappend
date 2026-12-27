FILESEXTRAPATHS:prepend := "${@':'.join(os.path.join(d.getVar('MPSOC_PL_MODULES_DIR'), m) for m in (d.getVar('MPSOC_IMAGE_MODULES') or '').split())}:"

# Compile each enabled module overlay to <module>.dtbo and deploy it alongside
# the other device-tree blobs.
EXTRA_DT_FILES += "${@' '.join(m + '.dtso' for m in (d.getVar('MPSOC_IMAGE_MODULES') or '').split())}"

# Apply the overlay to the generated base DTB and to the final board DTBs
# produced by meta-kria's UBOOT_DTFILES_BUNDLE step. This works regardless of
# whether this append runs before or after the board overlay append.
devicetree_do_compile:append() {
    import subprocess

    # Only the Linux domain DTB carries the PL node overlay; the FSBL/PMU
    # multiconfig device trees are bare-metal and have no /pl-bus node.
    if d.getVar("BB_CURRENT_MC") != "default":
        return

    b = d.getVar("B") or "."
    overlays = []
    for module in (d.getVar("MPSOC_IMAGE_MODULES") or "").split():
        overlay = os.path.join(b, module + ".dtbo")
        if not os.path.isfile(overlay):
            bb.warn("%s.dtbo was not built; skipping overlay" % module)
            continue
        overlays.append((module, overlay))
    if not overlays:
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
        for module, overlay in overlays:
            output = path + ".mpsoc-overlay"
            subprocess.run(
                ["fdtoverlay", "-o", output, "-i", path, overlay],
                check=True,
                stdout=subprocess.PIPE,
                stderr=subprocess.STDOUT,
            )
            os.replace(output, path)
            bb.note("Applied %s (%s) to %s" % (overlay, module, path))
}

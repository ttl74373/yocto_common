# Remove stale XSCT workspace/platform so a changed XSA is not applied on top of
# a previous hardware handoff (which makes platform update fail).
do_configure:prepend() {
    rm -rf "${S}/${PN}" "${S}/${PN}_plat"
}

# Build

```bash
source setupProj.sh
build_all kr260
```

`build_all` runs PL -> host tools -> Yocto image/DT/bitstream -> BOOT.bin and
publishes all bootable artifacts to the TFTP/netboot directory.

Follow-on deploy commands (use what the board/card needs):

```bash
sd kr260                              # write the full .wic image to an SD/USB card
qspi kr260 /media/$USER/boot          # stage BOOT.bin/QSPI update on the card
netboot kr260                         # publish artifacts and print U-Boot boot steps
boot kr260 local|netboot|netboot-sd|qspi   # switch boot mode/update boot.scr
pxe_server kr260                      # one-time host TFTP + NFS server setup
serial kr260                          # open the board serial console
hello kr260                           # run the on-board self-test after boot
```

# Issue #7 plan: PXE / network boot for fast development

## Goal

Avoid reflashing QSPI and the SD card on every PL/Yocto iteration while keeping
the existing SD/QSPI flow as the reliable fallback for first bring-up and
recovery.

## Current building blocks

The repo already has most of the network-boot plumbing:

- `mpsoc_deploy_tftp` copies `Image`, `system.dtb`, `system.bit`, and the
  rendered `boot.scr` to `MPSOC_TFTP_DIR`.
- `mpsoc_nfs_setup` installs `nfs-kernel-server`, unpacks the rootfs tarball to
  `MPSOC_NFS_EXPORT_DIR`, adds `/etc/exports`, and installs the NFS `boot.scr`
  generated from `mpsoc/ps/<target>/boot/cmd-nfs.scr`.
- `cmd.scr` / `cmd-nfs.scr` already fetch the bitstream, kernel, and DTB over
  TFTP and either use SD root or NFS root.
- `mpsoc_configure_yocto` keeps PL, bitstream, and DTB generated from the same
  XSA.

What is still missing is a single documented, scripted network-boot server flow
and automatic publication of fresh build artifacts into the server directory.

## Options

| Option | Pros | Cons |
| --- | --- | --- |
| **A. Keep SD + QSPI flash flow** | Fully self-contained; no host services; closest to production; works offline | Slow iteration; SD card swap and QSPI writes; risk of wearing/locking flash; easiest to forget to update one of rootfs/bitstream/DTB/boot firmware |
| **B. TFTP kernel/DTB/bitstream + NFS root** (natural extension of current scripts) | Fast iteration for kernel/DTB/bitstream/rootfs; no SD/QSPI reflash; uses existing `tftpboot` and `nfs` scripts; easy rollback by keeping previous artifacts | Host needs TFTP + NFS services and an Ethernet link to the board; network loss can hang boot; NFS root has permission/timing/performance caveats; U-Boot still has to be booted from QSPI/SD first; initial `boot.bin`/provisioning still needed |
| **C. Network boot from U-Boot using DHCP + TFTP boot script / PXE** | Removes most per-iteration card handling; can serve `boot.scr`/kernel/DTB automatically; can grow into multi-board or per-MAC configs | Requires a DHCP server (`dnsmasq`/ISC DHCP) or DHCP proxy on the lab network; risk of conflicting with the site router DHCP; U-Boot must support and be configured for DHCP/TFTP/PXE (`boot_targets`, `sysboot`/`pxe`/`dhcp`); target boot firmware still lives in QSPI/SD for the BootROM; more moving parts and network-specific docs |
| **D. NFS root only (still boot bitstream/kernel/DTB from SD/QSPI)** | Smallest change; avoids reflashing rootfs on every app/recipe change; useful even without TFTP boot | Still requires refreshing boot media for PL/DTB/kernel changes; NFS caveats as in option B; does not fully solve “no flash each iteration” |
| **E. Ramdisk / initramfs root over TFTP** | No NFS server; artifacts are immutable per boot; good for automated tests | Rebuilds/transfers larger initramfs on every change; limited disk space; less convenient for iterative userspace development; still needs boot firmware/media |

## Recommendation

Start with **Option B** (TFTP artifacts + NFS root), implemented as a thin
wrapper around the existing `mpsoc_deploy_tftp` / `mpsoc_nfs_setup` code, and
keep Option A as the recovery/fallback path. Add Option C only after verifying
the KR260 U-Boot network boot capabilities on hardware.

Rationale: Option B gives the main developer benefit (edit/build -> boot without
flashing QSPI/SD) with much less host-network risk than running a competing
DHCP/PXE server, and it matches the scripts and boot scripts already in the
repo.

## Proposed implementation steps

1. **Align server configuration in the target profile**
   - Keep `MPSOC_TFTP_DIR` and `MPSOC_NFS_EXPORT_DIR`, add an explicit
     `MPSOC_NETBOOT_DIR` (or make the PXE root default under the TFTP dir) and
     document `MPSOC_HOST_TFTP_IP` / board IP settings for direct versus DHCP
     addressing.
   - Clarify who supplies DHCP for the board. If using the site router, the
     board needs a stable lease/reservation or manual `ipaddr`/`serverip` in
     U-Boot. A local `dnsmasq` is optional and must not conflict with the site
     DHCP server.

2. **Auto-publish build outputs**
   - Update `mpsoc_deploy_tftp` (and `mpsoc_build_all`/`mpsoc_yocto`) so after a
     successful Yocto build the kernel, DTB, bitstream, `boot.scr`, and rootfs
     tarball are copied to the configured network-boot/TFTP directory.
   - Keep `boot.bin` provisioning separate: do not overwrite QSPI on every
     iteration; only publish `boot.bin` when explicitly running
     `mpsoc_bootbin`/`mpsoc_qspi`/`mpsoc_kr260_provision`.
   - Make copying atomic/symlink-friendly (e.g. versioned files plus stable
     names) so a board cannot boot a half-copied kernel/DTB pair.

3. **Document host server setup (ELI5)**
   - Document `tftpd-hpa` or `dnsmasq` TFTP root, permissions, and firewall;
     document NFS export and `nfs-kernel-server`; document the host Ethernet IP
     and the KR260 lower-right port quirk.
   - Document two board paths:
     - **SD/USB seed boot**: card contains only `boot.scr`/small bootstrap;
       U-Boot fetches bitstream/kernel/DTB over TFTP and mounts NFS root.
     - **U-Boot network boot**: after confirming the KR260 U-Boot env supports
       DHCP/TFTP/PXE, configure it to fetch the boot script automatically; if
       the stock U-Boot only scans USB/SD, document the manual U-Boot commands
       and mark this path as optional/experimental.

4. **Add a one-command network-boot setup/run flow**
   - Add commands such as `mpsoc_pxe_server <target>` (install/check/start
     TFTP+NFS+dnsmasq, render configs, publish artifacts) and
     `mpsoc_netboot <target>` (deploy artifacts and print board U-Boot
     instructions).
   - Keep prompts and `MPSOC_ASSUME_YES`/`MPSOC_NONINTERACTIVE` behavior
     consistent with the existing SD/QSPI helpers.

5. **Validate on KR260**
   - Confirm the exact U-Boot `boot_targets`/network commands (`dhcp`, `tftpboot`,
     `pxe`, `sysboot`) on the current QSPI firmware.
   - Test a clean iteration: change a recipe or RTL constant, rebuild, verify
     artifacts appear in the network server dir, power-cycle without flashing,
     and confirm Linux boots with the new bitstream/DTB/rootfs.
   - Verify fallback to SD/QSPI still works when the server is unavailable.

## Resolved decisions (from issue feedback)

1. **Automatic U-Boot network boot is unverified.** Do not require it for the
   first implementation. Use the existing SD/USB `boot.scr` as a small seed (or
   manual U-Boot `dhcp`/`tftpboot` commands) to boot bitstream/kernel/DTB over
   TFTP and mount NFS root. Investigate whether the current KR260 U-Boot
   (`2024.01`) has `boot_targets`/PXE support later on hardware.
2. **DHCP: use the existing router DHCP.** Do not run a repo-managed DHCP server
   by default (avoid conflicts with the site router). The board gets its IP from
   the router; the host/TFTP/NFS server should use a stable static address or a
   router DHCP reservation. A `dnsmasq` PXE/DHCP setup remains optional and only
   for a later, isolated-lab phase.
3. **NFS root is acceptable.** Make TFTP kernel/DTB/bitstream + NFS root the
   first network-boot implementation. Keep the SD root and QSPI/SD recovery
   paths as fallbacks.
4. **Auto-publish all build artifacts.** After a successful build, publish
   `Image`, `system.dtb`, `system.bit`, `boot.scr`, the rootfs tarball and NFS
   root extraction, and stage `boot.bin`/`qspi_update.bin` in the network-boot
   directory. Never automatically write QSPI from the build; flashing remains
   an explicit `mpsoc_qspi`/`mpsoc_kr260_provision` action.

## Concrete next implementation steps

1. Add a `MPSOC_NETBOOT_DIR` (defaulting under the existing TFTP directory, or
   aliasing `MPSOC_TFTP_DIR`) and an `mpsoc_netboot_publish` helper that copies
   all artifacts listed above atomically to stable filenames.
2. Extend `mpsoc_build_all`/`mpsoc_build_image`/`mpsoc_deploy_tftp` to call
   `mpsoc_netboot_publish` automatically after a successful build. Copy the
   rootfs tarball and refresh/unpack the NFS export when enabled, but require
   user confirmation before destructive NFS cleanup.
3. Render the `cmd-nfs.scr` boot script with the host TFTP/NFS IP settings and
   publish it as `boot.scr`; keep the SD-root `cmd.scr` available as fallback.
4. Document router-DHCP + host-static-IP setup, `tftpd-hpa`/`dnsmasq` TFTP-only
   service, `nfs-kernel-server` export setup, firewall ports, and the KR260
   lower-right Ethernet port note. Include both the SD-seed workflow and manual
   U-Boot commands.
5. Validate on KR260: build once, verify all artifacts appear in the netboot
   dir, boot with a seed `boot.scr`/manual U-Boot commands, and confirm a
   recipe or RTL change can be tested by rebuilding and power-cycling without
   flashing the SD card or QSPI. Keep SD/QSPI recovery verified as fallback.

## Implementation status

Implemented as the first network-boot phase:

- `mpsoc_netboot_publish` / `mpsoc_deploy` auto-publish kernel, DTB, bitstream,
  NFS/SD boot scripts, rootfs tarball, and staged `boot.bin`/`qspi_update.bin`.
- `mpsoc_build_image` publishes automatically after a successful Yocto build;
  `mpsoc_build_all` also builds `boot.bin` and republishes it.
- `mpsoc_pxe_server` performs the prompted host TFTP + NFS setup (router DHCP,
  no DHCP server managed by this repo).
- `mpsoc_netboot` publishes artifacts and prints board boot instructions.
- `cmd-nfs.scr` uses router DHCP, then TFTP kernel/DTB/bitstream and NFS root.
- Automatic U-Boot PXE/network boot remains unverified on KR260 hardware.

# Useful overrides

| Variable | Purpose |
| --- | --- |
| `MPSOC_YOCTO_DIR` | Yocto build area (default set by target profile) |
| `MPSOC_XSA_FILE` | Reuse an existing XSA instead of building PL |
| `MPSOC_TFTP_DIR` | Host TFTP output directory (use a writable path to avoid `sudo`) |
| `MPSOC_NFS_EXPORT_DIR` | Host NFS root directory |
| `MPSOC_SD_DEV=/dev/sdX` | Non-interactive SD target (still requires `MPSOC_ASSUME_YES=1`) |
| `MPSOC_NONINTERACTIVE=1` | Prefer defaults/no prompts |
| `MPSOC_ASSUME_YES=1` | Auto-confirm prompt-driven actions (use carefully) |
| `MPSOC_CLEAN_HEADERS=1` | Run `bitbake -c cleanall linux-libc-headers` before building |
| `MPSOC_TAR_BIN=/path/to/tar` | Use a specific host `tar` binary for BitBake (legacy tar for pseudo 1.9.0 compatibility) |

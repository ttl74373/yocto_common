# One-shot build

After the environment is ready, the build steps can be run together:

```bash
source setupProj.sh
mpsoc_build_all <target>
```

This runs PL build -> host dependencies -> repo sync -> Yocto configure/build ->
TFTP deploy. It does not flash the SD card or modify the board; those remain
explicit commands.

Notes on repeatability:

- `mpsoc_deps` checks what is already installed and skips `apt-get` when the
  required packages/tools are present; otherwise it uses `sudo` to install only
  the missing packages and downloads the `repo` tool if needed.
- `mpsoc_repo` is safe to re-run; if the Yocto tree already exists it just
  runs `repo sync` again.
- `mpsoc_configure` is safe to re-run and always rewrites the managed
  `conf/mpsoc-local.conf` fragment from the templates.
- `mpsoc_deploy` writes to `MPSOC_TFTP_DIR` (for KR260 the default is
  `/var/lib/tftpboot/Kria_KR260_yocto`). If that directory is root-owned, the
  script uses `sudo`; to avoid a password prompt, export a user-writable
  `MPSOC_TFTP_DIR` and point your TFTP server at it.

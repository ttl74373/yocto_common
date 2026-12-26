# Change and test `my_module` C++ software

This example edits the `my_module` demo app, rebuilds the Yocto image, reboots
the board, and runs the updated app. It assumes the board is already set up and
booting (see [getting started](../getting_started.md)) and that you are in the
repository root on the Ubuntu host.

## 1. Edit the app

Add a loop to `mpsoc/modules/my_module/sw/apps/my_module_cli.cpp`:

```cpp
for (int k = 0; k < 10; k++) {
  std::cout << "    Hello world!\n";
}
```

## 2. Rebuild and reboot the target

```bash
source setupProj.sh
build_yocto_project kr260
ssh root@kr260.local reboot
```

`build_yocto_project` rebuilds the image and republishes the boot artifacts
(`Image`, `system.dtb`, `system.bit`, boot scripts, rootfs) to the netboot/TFTP
directory. If the board boots from TFTP/NFS, power-cycling or rebooting picks up
the new artifacts; if it boots locally from SD, reflash the card with
`sd kr260` (or switch it to network boot with `boot kr260 netboot`).

## 3. Run the app on the board

```bash
ssh root@kr260.local
my_module
```

## 4. Verify the result

Expected output includes:

```text
    backend: UIO /dev/uio4
    Hello world!
    Hello world!
    Hello world!
    Hello world!
    Hello world!
    Hello world!
    Hello world!
    Hello world!
    Hello world!
    Hello world!
```

See also: [build](../build.md), [testing](../testing.md),
[`mpsoc/modules/my_module/README.md`](../../mpsoc/modules/my_module/README.md).

# Tests

All commands are host-side unless noted. Load the helpers first:

```bash
source setupProj.sh
```

## Fast host checks

Check scripts, Python unit tests, module metadata/RTL/SW tests, C++ builds,
system composition, and board-name leakage:

```bash
ci kr260
```

Equivalent targeted checks:

```bash
validate kr260                 # metadata/contracts + system composition + leakage
module_test my_module          # metadata, GHDL sim, Python SW test, C++ compile
python3 -m unittest discover -s mpsoc/ps/python/tests -v
python3 mpsoc/modules/my_module/sw/tests/test_my_module.py --simulate
```

`module_test` requires `python3` and `g++`; GHDL is used when installed.

Run `module_test` for every module (covers each module app's metadata, RTL
simulation, SW unit test, and C++ compile):

```bash
for module_dir in mpsoc/modules/*/; do
  module=$(basename "${module_dir}")
  module_test "${module}" || break
done
```

Run only all Python module unit tests:

```bash
for test_file in mpsoc/modules/*/sw/tests/test_*.py; do
  python3 "${test_file}" --simulate || break
done
```

## Build checks

Full end-to-end build (PL -> Yocto image -> `BOOT.bin` -> TFTP publish):

```bash
build_all kr260
```

Standalone halves:

```bash
build_pl kr260
build_ps kr260
```

If publishing to `/var/lib/tftpboot/Kria_KR260_yocto` is not writable, use a
writable directory (for a non-interactive run, also disable NFS refresh):

```bash
MPSOC_TFTP_DIR=/tmp/tftp_test MPSOC_NFS_AUTO_REFRESH=0 build_all kr260
```

## Board tests

Run on a provisioned, booted board over SSH:

```bash
hello kr260                   # mpsoc-hello selftest
my_module kr260               # module demo/selftest
webserver_test kr260          # web register write/read/verify
system_test mpsoc_demo kr260  # configured system test commands (hello, my_module)
```

System test commands are defined by `mpsoc/systems/<system>/system.conf` in
`MPSOC_SYSTEM_TEST_COMMANDS`.

## CI order

Recommended verification order for changes:

1. `module_test <module>`
2. `validate <target>`
3. `ci <target>`
4. `build_all <target>`
5. Board tests when hardware is available.

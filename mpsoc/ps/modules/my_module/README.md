# my_module — PS side

PS/software sources for the reference `my_module` module.

```text
mpsoc/ps/modules/my_module/
  README.md                    this PS-side overview
  sw/python/my_module.py       reusable Python register/UIO library + test CLI
  sw/cpp/include/my_module.hpp reusable C++ adapter API
  sw/cpp/include/my_module_contract.hpp generated C++ constants/prefixes
  sw/cpp/my_module.cpp         thin ModuleConfig adapter
  sw/tests/test_my_module.py   CLI register test (--simulate on host)
  sw/apps/my_module_cli.cpp    thin C++ demo app using the library
  sw/web/                      module-owned webserver UI (Counter page)
  scripts/my_module.sh         host SSH helper / mpsoc module command
```

The shared register/interface contract (including `ui` metadata and generated DT
overlay) lives in
[`mpsoc/contracts/my_module/`](../../../contracts/my_module/README.md); the
PL/RTL side lives in
[`mpsoc/pl/modules/my_module/`](../../../pl/modules/my_module/README.md).

Boilerplate runtime code is shared from
[`mpsoc/ps/modules/common/`](../common/README.md): `my_module.py` is a thin
`ModuleSpec` adapter, `my_module.cpp` is a thin `ModuleConfig` adapter,
`my_module_cli.cpp` calls the shared app helper, and `test_my_module.py` calls
the shared test CLI. `my_module_contract.hpp` is generated from
`contracts/my_module/module.json` by `module_meta.py render-cpp` (also
regenerated during `module_test`/Yocto builds).

Host checks:

```bash
python3 mpsoc/ps/modules/my_module/sw/tests/test_my_module.py --simulate
source setupProj.sh
module_test my_module
validate kr260
```

On the board:

```bash
test-my-module
my_module --load 0x1000 --iterations 5
webserver kr260 --open
```

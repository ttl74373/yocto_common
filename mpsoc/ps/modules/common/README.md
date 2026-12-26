# Shared PS module infrastructure (`ps/modules/common`)

Reusable PS-side code shared by MPSOC modules. A new module should contain only
its contract, register/feature behavior, and module-specific assets; device-tree
discovery, UIO/devmem access, register banking, selftests, CLI boilerplate, and
host helpers live here.

## Layout

```text
mpsoc/ps/modules/common/
  README.md
  apps/
    README.md
    include/module_cli.hpp     generic thin CLI (options, counter load/read, PASS/FAIL)
    module_cli.cpp
  cpp/
    README.md
    include/mpsoc_module.hpp   ModuleConfig, RegisterBlock, AxiLiteMap
    mpsoc_module.cpp           DT discovery, UIO/devmem mapping, selftest
  python/
    README.md
    mpsoc_module.py            ModuleSpec, DT discovery, backends, RegisterBank, selftest
  tests/
    README.md
    module_test_cli.py         generic --base/--count/--simulate register test CLI
  web/
    README.md                  module-owned UI contract notes
  scripts/
    module_helpers.sh          generic SSH host-command helper
```

## What a module keeps

For `my_module`:

```text
mpsoc/ps/modules/my_module/
  README.md
  sw/python/my_module.py       optional ~50-line adapter (generic adapter otherwise)
  sw/cpp/include/my_module.hpp wrapper type + include generated contract header
  sw/cpp/include/my_module_contract.hpp generated constants/prefixes
  sw/cpp/my_module.cpp         ModuleConfig + forwarding wrappers
  sw/apps/my_module_cli.cpp    ~10 lines calling mpsoc::module_cli::run()
  sw/tests/test_my_module.py   ~20 lines calling run_module_test_cli()
  sw/web/                      module-specific UI pages/assets
  scripts/my_module.sh         ~3 lines: host helper binds module name
```

A new PL/PS module therefore only needs:

1. A contract in `mpsoc/contracts/<name>/module.json` (and generated `.dtso`).
2. PL RTL/sim under `mpsoc/pl/modules/<name>/` if it has hardware.
3. Optional custom PS adapter under `mpsoc/ps/modules/<name>/sw/python/<name>.py`
   using `ModuleSpec.from_descriptor()`; standard modules use the generic
   adapter built from `module.json`.
4. Thin C++ adapter using generated `<name>_contract.hpp` + one-line CLI calling
   `mpsoc::module_cli::run`.
5. Optional one-line test calling `run_module_test_cli(adapter)` (or
   `load_generic_adapter()`).
6. Optional module-owned UI files under `sw/web/`.
7. Its name in the selected `mpsoc/systems/<system>/system.conf`.

See the subdirectory READMEs for API details.

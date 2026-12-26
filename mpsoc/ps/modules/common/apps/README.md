# Common module CLI app

`module_cli.cpp` provides the standard thin demo app behavior for modules with
an AXI-Lite register block and optional counter:
`--device-tree`, `--base`, `--load`, `--iterations`, `--delay-ms`, `--devmem`,
and `--help`.

A module app is just:

```cpp
#include "module_cli.hpp"
#include "my_module.hpp"

int main(int argc, char** argv)
{
    return mpsoc::module_cli::run(argc, argv,
                                  mpsoc::my_module::module_config(),
                                  "my_module");
}
```

Standard modules are packaged by the convention-based `mpsoc-module-apps`
recipe, which builds every enabled module with `sw/cpp` +
`sw/apps/<name>_cli.cpp` using these shared sources.

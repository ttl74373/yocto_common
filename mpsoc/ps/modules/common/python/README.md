# Common Python runtime

`mpsoc_module.py` is the shared implementation for module Python adapters.

- `load_module_descriptor(module_name)` finds `contracts/<name>/module.json`
  from source or installed paths.
- `ModuleSpec.from_descriptor(descriptor)` extracts register names/kinds,
  magic, counter index, compatible/node prefixes, and UIO names.
- `discover_register_block`, `find_uio_device`, `UioBackend`, `DevMemBackend`,
  `SimulatedBackend`, `RegisterBank`, `make_register_bank`, `selftest`, and
  `selftest_counter` operate on a `ModuleSpec`.

Module adapter pattern:

```python
import mpsoc_module as _common

def load_module_descriptor():
    return _common.load_module_descriptor("my_module")

MODULE_DESCRIPTOR = load_module_descriptor()
SPEC = _common.ModuleSpec.from_descriptor(MODULE_DESCRIPTOR)
```

Then bind the module-specific defaults and expose the adapter fields expected by
`mpsoc_webserver.py`.

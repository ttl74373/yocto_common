# Common C++ runtime

`mpsoc_module.hpp/.cpp` provide the shared C++ PL register runtime:

- `mpsoc::ModuleConfig` — module name, node/compatible prefixes, UIO names,
  default register count, magic, and counter index.
- `mpsoc::RegisterBlock` / `mpsoc::discover_register_block` — device-tree
  discovery.
- `mpsoc::find_uio_device` — `/sys/class/uio` scan.
- `mpsoc::AxiLiteMap` — UIO or `/dev/mem` mmap and register read/write.
- `mpsoc::selftest_register_block` — magic/scratch/counter self-test.
- `mpsoc::parse_u64` — decimal/hex option parsing.

A module library defines one `ModuleConfig` and exposes thin wrappers/types in
its own namespace (see `ps/modules/my_module/sw/cpp/my_module.hpp/.cpp`).

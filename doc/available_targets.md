# Targets

| Target | Status | Instructions |
| --- | --- | --- |
| KR260 | Implemented | [PS target README](../mpsoc/ps/kr260/README.md), [PL README](../mpsoc/pl/kr260/README.md) |
| ZCU102 | Planned | [PS target README](../mpsoc/ps/zcu102/README.md), [PL README](../mpsoc/pl/zcu102/README.md) |
| Genesys ZU-5EV | Planned | [PS target README](../mpsoc/ps/genesyszuev5/README.md), [PL README](../mpsoc/pl/genesyszuev5/README.md) |

Also see [`doc/targets.md`](targets.md) for the target summary,
[`doc/architecture.md`](architecture.md) for how modules/systems/targets fit
together, and [`doc/modules.md`](modules.md) for the module/system philosophy. The KR260
requires a matching QSPI `BOOT.bin` built with `build_build_bootbin kr260`; see
[`mpsoc/ps/kr260/README.md`](../mpsoc/ps/kr260/README.md) and
[`doc/setup.md`](setup.md) step 5.

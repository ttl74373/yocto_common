# Targets

| Target | Status | Instructions |
| --- | --- | --- |
| KR260 | Implemented | [PS target README](../mpsoc/ps/images/mpsoc_0_top/kr260/README.md), [PL README](../mpsoc/pl/images/mpsoc_0_top/kr260/README.md) |
| ZCU102 | Planned | [PS target README](../mpsoc/ps/images/mpsoc_0_top/zcu102/README.md), [PL README](../mpsoc/pl/images/mpsoc_0_top/zcu102/README.md) |
| Genesys ZU-5EV | Planned | [PS target README](../mpsoc/ps/images/mpsoc_0_top/genesyszuev5/README.md), [PL README](../mpsoc/pl/images/mpsoc_0_top/genesyszuev5/README.md) |

`ci <target>` is a local host-side check only and currently works for
implemented targets (`kr260`); planned targets fail target selection until
implemented, and no hosted CI workflow is configured.

Also see [`doc/targets.md`](targets.md) for the target summary,
[`doc/architecture.md`](architecture.md) for how modules/images/targets fit
together, and [`doc/modules.md`](modules.md) for the module/image philosophy. The KR260
requires a matching QSPI `BOOT.bin` built with `create_bootbin kr260`; see
[`mpsoc/ps/images/mpsoc_0_top/kr260/README.md`](../mpsoc/ps/images/mpsoc_0_top/kr260/README.md) and
[`doc/setup.md`](setup.md) step 5.

# Candidate 1 — Task-based guides + reference

## Idea

Split docs by *what the reader is doing* (follow a task) versus *what they need
to look up* (reference). Keep the top-level `README.md` link list as the only
navigation spine.

```text
doc/
  guides/                     # linear "how do I…" documents
    getting-started.md        # prerequisites + setup.md (condensed) + first hello
    build-and-deploy.md       # build.md + boot.md + netboot/QSPI/SD flows
    develop-software.md       # the "change C++/VHDL" loop (moved from build.md)
    simulation.md             # unchanged
    hardware-tests.md         # hwtest.md + app usage (DMA/webserver)
  reference/                  # lookup / orientation, not a reading order
    architecture.md           # current architecture.md + repository_layout.md
    modules-and-images.md     # modules.md
    targets.md                # targets.md + available_targets.md
    scripts.md                # command hierarchy (kept, most useful)
    overrides.md              # useful_overrides.md
  archive/                    # historical / planning, out of the reading path
    specs/                    # spec_3, spec_15, spec_18, spec_24, spec_26
    pxeboot_plan.md
```

## File mapping

| Current | New |
| --- | --- |
| `setup.md` | `guides/getting-started.md` (trim troubleshooting to its own page) |
| `build.md` | `guides/build-and-deploy.md` + `guides/develop-software.md` |
| `boot.md` | `guides/build-and-deploy.md` |
| `hwtest.md`, `apps.md`, `apps_dma.md`, `apps_webserver.md` | `guides/hardware-tests.md` + `reference/apps.md` |
| `simulation.md` | `guides/simulation.md` |
| `architecture.md`, `repository_layout.md` | `reference/architecture.md` |
| `modules.md` | `reference/modules-and-images.md` |
| `targets.md`, `available_targets.md` | `reference/targets.md` |
| `scripts.md` | `reference/scripts.md` (unchanged) |
| `useful_overrides.md` | `reference/overrides.md` |
| `spec_*.md`, `pxeboot_plan.md` | `archive/` |

## Where the build.md example goes

The "Example - change/build/test software" block in `build.md` becomes
`guides/develop-software.md`, the home for the *edit → rebuild → run* loop for
both C++ (PS) and VHDL (PL), cross-linked from `reference/scripts.md` use cases.

## Top-level README

```markdown
- [Getting started](doc/guides/getting-started.md)
- [Build & deploy](doc/guides/build-and-deploy.md)
- [Develop software](doc/guides/develop-software.md)
- [Simulation](doc/guides/simulation.md)
- [Hardware tests](doc/guides/hardware-tests.md)
- [Architecture](doc/reference/architecture.md)
- [Modules & images](doc/reference/modules-and-images.md)
- [Targets](doc/reference/targets.md)
- [Scripts](doc/reference/scripts.md)
- [Overrides](doc/reference/overrides.md)
```

## Pros / cons

- Pro: clear "where do I start" (`getting-started`), task docs stay short and
  focused; reference stays discoverable; history removed from the main path.
- Pro: `scripts.md` stays as the single at-a-glance command map.
- Con: more directories and cross-links to maintain; some content (setup vs
  build) overlaps and needs dedup.

# Candidate 2 — Fewer, larger hub pages

## Idea

Keep a **flat `doc/` directory** but collapse 19+ markdown files into ~8 hub
pages, each with its own table of contents. Keep the top-level `README.md` link
list pointed at the hubs.

```text
doc/
  README.md               # (optional) index, mirrors top-level README
  getting-started.md      # prerequisites + setup + first hello-world
  build.md                # build + deploy + boot (merged boot.md)
  develop.md              # edit/rebuild/test loop + simulation
  hardware.md             # hwtest + apps (DMA + webserver) usage
  architecture.md         # architecture + repository layout + modules/images
  reference.md            # targets + available targets + overrides
  scripts.md              # command hierarchy + use cases (unchanged)
  archive/                # specs + plans only
    spec_*.md
    pxeboot_plan.md
```

## File mapping

| Current | New |
| --- | --- |
| `setup.md`, `prerequisites.md` | `getting-started.md` |
| `build.md`, `boot.md`, `useful_overrides.md` (build parts) | `build.md` |
| `build.md` example, `simulation.md` | `develop.md` |
| `hwtest.md`, `apps.md`, `apps_dma.md`, `apps_webserver.md` | `hardware.md` |
| `architecture.md`, `repository_layout.md`, `modules.md` | `architecture.md` |
| `targets.md`, `available_targets.md`, `useful_overrides.md` (env vars) | `reference.md` |
| `scripts.md` | `scripts.md` (keep as-is) |
| `spec_*.md`, `pxeboot_plan.md` | `archive/` |

## Where the build.md example goes

The example becomes its own `## Change, rebuild, run` section at the top of
`develop.md`, with the two minimal flows (PS C++ and PL VHDL) from
`scripts.md` cross-referenced.

## Top-level README

```markdown
- [Getting started](doc/getting-started.md)
- [Build & deploy](doc/build.md)
- [Develop](doc/develop.md)
- [Hardware](doc/hardware.md)
- [Architecture](doc/architecture.md)
- [Reference](doc/reference.md)
- [Scripts](doc/scripts.md)
```

## Pros / cons

- Pro: fewest files, least clicking, easy to search one page; `scripts.md` still
  gives the command map; archive is cleanly isolated.
- Pro: merging removes duplicate/overlapping prose across `targets` and
  `available_targets`.
- Con: hub pages can get long; harder to share a single section link; need
  careful dedup during the merge.

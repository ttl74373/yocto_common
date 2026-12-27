# Candidate 3 — Audience-based tree

## Idea

Group docs by **who is reading**: a brand-new user, a developer iterating on
the project, an operator deploying/booting, and reference/history. Keep the
top-level `README.md` links but re-point them into the four folders.

```text
doc/
  start/                     # onboarding, sequential, "just get it running"
    prerequisites.md
    setup.md                 # condensed ELI5
    quickstart.md            # one-shot build + hello
  develop/                   # day-to-day changes
    software-loop.md         # C++/VHDL edit → rebuild → run (from build.md)
    simulation.md
    hardware-tests.md        # hwtest + app usage
    adding-board.md          # "Adding a new board" from architecture.md
    adding-module.md         # from modules.md
  operate/                   # build, deploy, boot for a live board
    build.md
    boot.md
    deploy.md                # TFTP/NFS/QSPI/SD from boot.md + deploy docs
  reference/
    architecture.md
    modules-and-images.md
    scripts.md
    targets.md               # targets + available_targets
    overrides.md
  archive/
    specs/
    pxeboot_plan.md
```

## File mapping

| Current | New |
| --- | --- |
| `prerequisites.md`, `setup.md` | `start/prerequisites.md`, `start/setup.md` |
| `setup.md` one-shot + `build.md` overview | `start/quickstart.md` |
| `build.md` example, `simulation.md` | `develop/software-loop.md`, `develop/simulation.md` |
| `hwtest.md`, `apps*.md` | `develop/hardware-tests.md` |
| `architecture.md` checklist, `modules.md` | `develop/adding-board.md`, `develop/adding-module.md` |
| `build.md`, `boot.md` | `operate/build.md`, `operate/boot.md` |
| `apps_webserver.md`, `apps_dma.md` deploy/usage | `operate/deploy.md` (fold) |
| `architecture.md`, `repository_layout.md`, `modules.md` | `reference/architecture.md`, `reference/modules-and-images.md` |
| `scripts.md` | `reference/scripts.md` (unchanged) |
| `targets.md`, `available_targets.md`, `useful_overrides.md` | `reference/targets.md`, `reference/overrides.md` |
| `spec_*.md`, `pxeboot_plan.md` | `archive/` |

## Where the build.md example goes

The example becomes `develop/software-loop.md`, framed as "After you change
C++" and "After you change VHDL" with the exact commands from
`reference/scripts.md`.

## Top-level README

```markdown
- [Getting started](doc/start/quickstart.md)
- [Develop](doc/develop/software-loop.md)
- [Build & deploy](doc/operate/build.md)
- [Reference](doc/reference/architecture.md)
- [Scripts](doc/reference/scripts.md)
- [Archive](doc/archive/)
```

## Pros / cons

- Pro: strongest signal about *why* a reader opens a file and where to start;
  task docs stay short; history fully separated.
- Con: most folders and moves; some content (build vs operate) overlaps; needs
  a small per-folder index to avoid losing the reader.

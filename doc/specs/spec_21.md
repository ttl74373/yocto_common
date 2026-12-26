### Overview
* now that we have a working kr260 target
want to cleanup docs
* we want the same basic structure it has now - top level README.md with links to 
other .md files in root doc dir, or scoped docs dirs at other levels
* to review, the repo is intended to allow a starting point for yocto-based soc fpga designs
featuring working targets like kr260 that user can get running quickly
* also as a learning repo for fpga people who previously worked on fpga-only chips
and transitionint go ps + pl chips (although we don't want to mention fpga people specifically
to avoid appearing assumetric) we want this repo to help everyone
* also want to doc webserver, how it works from front-end/back-end perspective, how it
accesses and uses the devicetree to access pl registers on my_module
* create a standalone webserver.md for this, and add any mermaid diagrams 
to illustrate the flow of data from webpage to pl, and block diagram of the parts that
make it up
also a reference to how it was enabled from yocto perspective
* in general, would like to start scoping .md files that describe a part of the system
locally to the respective dir if it exists, for example a README.md in each relevant layer, with a local doc dir
if things get more elaborate (e.g. README would have links to ms in respective doc dir)
* the example to change c++ code for my_module described in build.md probably belongs somewhere else
e.g. some examples section, which could grow to include how-tos on other things
### Tasks
* Come up with proposed doc structure, doc names and scopes to achieve the above,
and append plan to /home/randy/projects/yocto_common/doc/spec_21.md

---

## Proposed documentation structure

### Guiding rules

1. **One entry point per level.** The top-level `README.md` is the map of the
   repo. Every significant directory (`mpsoc/`, `mpsoc/pl/`, `mpsoc/ps/`,
   `mpsoc/ps/common/meta-mpsoc/`, `mpsoc/modules/`, `mpsoc/systems/`, each
   board/module/system) gets a short `README.md` that explains what lives
   there and links to deeper docs.
2. **Root `doc/` is for cross-cutting, target-independent material** (getting
   started, build flow, boot, architecture, testing, webserver, examples).
   Anything that only makes sense for one board, layer, module, or system
   lives next to that thing.
3. **A local `doc/` directory only when a README is not enough.** Start with a
   `README.md`; if a component needs several pages, add `<component>/doc/` and
   link to it from that component's README.
4. **Audience-neutral wording.** Describe the repo as a starting point for
   Yocto-based SoC FPGA designs and a learning path for PS+PL systems; avoid
   assuming prior FPGA-only or software-only background.
5. **No duplicated procedures.** Board READMEs hold board-specific values and
   quirks; generic procedures live in root `doc/` and are linked, not copied.
6. **Historical/design notes are separated** from user-facing docs so the main
   tree stays focused.

### Proposed tree

```text
README.md                         # repo overview, quick start, doc map, target table
doc/
  README.md                       # optional: full doc index (replaces more_documentation.md)
  getting_started.md              # ELI5 end-to-end walkthrough (from setup.md)
  prerequisites.md                # host/tool/hardware prerequisites
  build.md                        # build command hierarchy + command descriptions only
  boot.md                         # QSPI/SD/TFTP/NFS boot options and switching
  architecture.md                 # modules/systems/targets model, PL<->PS contract
  repository_layout.md            # annotated directory tree (or fold into architecture.md)
  modules.md                      # module/system philosophy and contracts
  testing.md                      # host simulation + on-board tests (merges simulation.md + hwtest.md)
  webserver.md                    # standalone webserver architecture, data flow, DT, Yocto
  targets.md                      # target status/quick reference (merges available_targets.md)
  useful_overrides.md             # environment variable reference
  examples/
    README.md                     # index of how-to examples
    change_my_module_sw.md        # C++ change/build/deploy/test walkthrough moved from build.md
  design/
    pxeboot.md                    # design/plan note moved from pxeboot_plan.md
  specs/                          # optional: move spec_*.md here to keep doc/ user-facing
mpsoc/
  README.md                       # overview of modules/systems/pl/ps and links
  pl/
    README.md                     # shared PL conventions (from pl/common/README.md)
    common/README.md              # short pointer or keep conventions here
    kr260/README.md               # KR260 PL specifics only
    genesyszuev5/README.md        # planned-board placeholder
  ps/
    README.md                     # PS overview: scripts, config, Yocto layer, apps
    common/
      README.md                   # shared scripts/config/apps overview
      meta-mpsoc/README.md        # Yocto layer: recipes, bbappends, image config, how to add
      doc/                        # optional: layer details (recipes, DT overlay, bootbin)
    python/README.md              # webserver source-level notes (links to doc/webserver.md)
    kr260/README.md               # KR260 PS specifics only (address map, quirks, commands)
    genesyszuev5/README.md        # planned-board placeholder
  modules/
    README.md                     # what a module is, module.json contract, adding a module
    my_module/
      README.md                   # module overview, register map, usage, copy/modify guide
      sim/README.md               # GHDL simulation notes
  systems/
    README.md                     # what a system is, system.conf contract, adding a system
    mpsoc_demo/
      README.md                   # system composition overview
      doc/                        # optional: system-specific app/test docs (DMA, hello, etc.)
```

### Root `doc/` file scopes

| File | Scope / contents | Source today |
| --- | --- | --- |
| `getting_started.md` | First-time user path: prerequisites -> build -> boot -> hello test, ELI5, troubleshooting. Links to board READMEs for board values. | `setup.md` |
| `prerequisites.md` | Supported host OS, Vivado/Vitis, license, board/cables, sudo. | `prerequisites.md` |
| `build.md` | `build_all` hierarchy, each `build_*` command, what artifacts it produces. No app-editing example. | `build.md` (minus example) |
| `boot.md` | QSPI/SD/TFTP/NFS boot matrix, switching commands, recovery/provisioning overview. | `boot.md` |
| `architecture.md` | Repo model: modules vs systems vs targets, PL/PS contract, how to add a board/module/system. | `architecture.md` |
| `repository_layout.md` | Annotated directory tree; may be folded into `architecture.md` if it stays short. | `repository_layout.md` |
| `modules.md` | Module/system philosophy, `module.json`, reusable libs, test layers, CI commands. | `modules.md` |
| `testing.md` | Host-side simulation (GHDL, Python/C++ checks) and on-board tests grouped by system/module/Xilinx (DMA), plus webserver test pointer. | `simulation.md` + `hwtest.md` |
| `webserver.md` | Standalone webserver doc: components, front-end/back-end, device-tree/UIO register access, Yocto enablement, mermaid diagrams, API, debugging. | new; absorbs `apps_webserver.md` |
| `targets.md` | Target status table + per-board quick reference and board checklist. | `targets.md` + `available_targets.md` |
| `useful_overrides.md` | Environment variable reference table. | `useful_overrides.md` |
| `examples/README.md` | Index of how-to examples; grows over time. | new |
| `examples/change_my_module_sw.md` | Edit `my_module_cli.cpp`, rebuild Yocto, reboot, SSH, run `my_module`, verify output. | moved from `build.md` |
| `design/pxeboot.md` | Design/plan note for network boot. | `pxeboot_plan.md` |
| `specs/` | Historical specs (`spec_*.md`) kept out of the user-facing doc index. | existing `spec_*.md` |

Notes:
- `apps.md` becomes a short index (or is folded into `testing.md` /
  `systems/mpsoc_demo/README.md`); `apps_dma.md` moves to
  `mpsoc/systems/mpsoc_demo/doc/dma.md` (or stays as `doc/dma.md` if it is
  considered cross-system). `apps_webserver.md` is replaced by
  `doc/webserver.md`.
- `more_documentation.md` is retired in favor of `doc/README.md` and the
  top-level README doc map.

### Scoped README/doc scopes

| Location | Scope |
| --- | --- |
| `README.md` | What the repo is (quick-start Yocto SoC FPGA starting point + learning repo), target status table, quick start commands, doc map grouped by journey (Get started / Build & boot / Architecture / Testing / Examples / Reference), links to scoped READMEs. |
| `mpsoc/README.md` | Map of `modules/`, `systems/`, `pl/`, `ps/` and how they relate. |
| `mpsoc/pl/README.md` | Shared PL conventions: module RTL inclusion, clock/FREQ_HZ rules, XSA output, adding a board PL script. |
| `mpsoc/pl/<board>/README.md` | Board-specific PL scripts, part/clock/address map, build notes. |
| `mpsoc/ps/README.md` | PS overview: common scripts/config, `meta-mpsoc`, shared apps, target profiles. |
| `mpsoc/ps/common/README.md` | Shared scripts, config templates, shared apps, layer pointer. |
| `mpsoc/ps/common/meta-mpsoc/README.md` | Yocto layer docs: recipes, bbappends (XSA/bitstream/device-tree/bootbin), image config, how to add a package/overlay. |
| `mpsoc/ps/python/README.md` | Source-level webserver/registry notes; links to `doc/webserver.md` for architecture and flow. |
| `mpsoc/ps/<board>/README.md` | Board-specific profile values, address map, boot/network/serial quirks, board commands. Generic procedures link to root `doc/`. |
| `mpsoc/modules/README.md` | Module contract (`module.json`, RTL/sim/sw layout), how to add a module. |
| `mpsoc/modules/<module>/README.md` | Module overview, register map, DT/UIO binding, SW APIs, tests, copy/modify guide. |
| `mpsoc/systems/README.md` | System contract (`system.conf`), composition rules, how to add a system. |
| `mpsoc/systems/<system>/README.md` | System composition, integration apps, test commands. |
| `mpsoc/systems/<system>/doc/` | Optional deeper pages (e.g. `dma.md`, `hello.md`) linked from the system README. |

### `doc/webserver.md` outline

1. **Overview** — generic register webserver + GUI, how it discovers modules.
2. **Block diagram (mermaid)** — browser GUI (`static/index.html`, `app.js`,
   `style.css`) -> HTTP/JSON -> `mpsoc_webserver.py`
   (`ThreadingHTTPServer`, `RegisterRequestHandler`, `WebServerState`) ->
   `module_registry.py` -> `my_module.py` adapter (`RegisterBank`,
   `UioBackend` / `DevMemBackend` / `SimulatedBackend`) -> `/dev/uioN` or
   `/dev/mem` -> AXI4-Lite -> `my_module` RTL registers in PL.
3. **Data flow (mermaid sequence diagram)** — user click -> `fetch()` ->
   `GET /api/registers` or `POST /api/registers/<index>` -> handler parses
   value -> `RegisterBank` -> backend `mmap` read/write -> AXI-Lite transaction
   -> PL register -> readback -> JSON response -> DOM update. Include counter
   load/read path and read-only register 0 rejection.
4. **Front-end** — static assets, refresh/auto-refresh, write flow, counter
   panel, error/status display.
5. **Back-end** — `mpsoc_webserver.py` endpoints (`/`, `/static/...`,
   `/api/info`, `/api/registers`, `POST /api/registers/<index>`), locking,
   readback verification, module registry/adapter loading, `module.json`
   register metadata.
6. **Device tree and PL register access** — `my_module.dtso` node
   (`compatible = "xlnx,my-module-1.0", "generic-uio"`, `reg`,
   `xlnx,num-regs`, `linux,uio-name`), discovery in `/proc/device-tree`,
   `uio_pdrv_genirq` with `of_id=generic-uio`, `/sys/class/uio/uioN/name` ->
   `/dev/uioN` map0 `mmap`, `/dev/mem` fallback, base/size/count resolution.
7. **Yocto enablement** — `meta-mpsoc` `mpsoc-webserver` recipe (installs
   server, static assets, module descriptor, adapter, CLI test, systemd unit),
   `mpsoc-webserver.service` on port 8080, `IMAGE_INSTALL` via
   `MPSOC_SYSTEM_PACKAGES`/`system.conf`, `device-tree.bbappend` overlay
   bundling, `mpsoc-uio` recipe/modprobe config, Python runtime deps.
8. **Running, testing, debugging** — host helpers (`webserver`,
   `webserver_restart`, `webserver_test`), `test-my-module`, `--simulate`,
   curl examples, common failures, security note (no auth, trusted network).

### Migration / implementation steps

1. **Webserver doc first:** create `doc/webserver.md` with the mermaid block
   and sequence diagrams and the Yocto-enablement section; replace
   `doc/apps_webserver.md` with a pointer or remove it and update links.
2. **Examples split:** create `doc/examples/README.md` and
   `doc/examples/change_my_module_sw.md`; move the "Example - change/build/test
   software" section out of `doc/build.md` and link to it.
3. **Root doc consolidation:** merge `available_targets.md` into `targets.md`;
   merge `simulation.md` + `hwtest.md` into `testing.md`; move
   `pxeboot_plan.md` to `design/pxeboot.md`; retire `more_documentation.md`
   (replace with `doc/README.md` or README doc map); decide whether
   `repository_layout.md` stays standalone or folds into `architecture.md`.
4. **Scoped READMEs:** add `mpsoc/README.md`, `mpsoc/pl/README.md`,
   `mpsoc/ps/README.md`, `mpsoc/ps/common/README.md`,
   `mpsoc/ps/common/meta-mpsoc/README.md`, `mpsoc/ps/python/README.md`,
   `mpsoc/modules/README.md`, `mpsoc/systems/README.md`; trim existing board /
   module / system READMEs to local content and link generic procedures to
   root `doc/`; add `mpsoc/systems/mpsoc_demo/doc/` only if app docs grow.
5. **Top-level README rewrite:** audience-neutral intro, target table, quick
   start, doc map, links to scoped READMEs; remove merge-conflict leftovers
   (`README.md.orig` should be deleted).
6. **Link and content check:** verify all relative markdown links, mermaid
   syntax, and that no generic procedure is duplicated between root docs and
   board/module READMEs.
### Overview
* the webserver is a major component of the example design this repo embodies
* it is useful because it 1. creates a simple gui to pl/sw app 2. works on any platform
* it has multiple parts (front end, back end, how it interacts with device tree, how it was
added using Yocto
* we want to document its major subcomponenets and how it talks to device tree
* we want mermaid diagrams to describe its internal interconnect at a high level
* we want to explore maintaining the webserver as a "module" and have its own dir + README/docs
### Tasks
* implement the above
### Implementation status

* Moved the webserver into its own software-module directory:
  `mpsoc/ps/common/webserver/` with `mpsoc_webserver.py`,
  `module_registry.py`, `static/`, `tests/`, a `README.md`, and `docs/`.
* Added architecture, device-tree/UIO, Yocto/systemd, and module-maintenance
  documentation with Mermaid diagrams:
  * `mpsoc/ps/common/webserver/docs/architecture.md`
  * `mpsoc/ps/common/webserver/docs/device-tree.md`
  * `mpsoc/ps/common/webserver/docs/yocto.md`
  * `mpsoc/ps/common/webserver/docs/module-mentality.md`
* Expanded `doc/apps_webserver.md` with subcomponent paths, Mermaid interconnect
  diagrams, and the device-tree/Yocto flow.
* Updated the Yocto recipe `FILESEXTRAPATHS`, CI test discovery in
  `quality.sh`, `module_registry.py` descriptor-root discovery, test paths, and
  references across the docs and module READMEs.
* Explored the `mpsoc/modules/` question in `docs/module-mentality.md`:
  keep the webserver as a self-contained software module under
  `ps/common/webserver/` because it has no RTL/DT overlay/module.json contract,
  with a documented path to promote it if formal software-module support is
  added later.

### Follow-up: moving DMA and webserver from `ps/common` to `mpsoc/modules/`

**Question:** What would feasibility be for moving the DMA and webserver apps
from `ps/common` to the higher-scoped `mpsoc/modules/` directory?

**Assessment:** Mechanically high, semantically medium. The file moves and
recipe path updates are simple, but the current `mpsoc/modules/` contract
assumes every module is a PL+PS hardware product with `module.json`,
`<name>.dtso`, `rtl/<name>.vhd`, `sw/python`, and `sw/cpp`. Moving either
component as-is into `modules/` would make `module_test`, `module_meta.py
validate`, and `ci` fail because the hardware-only files are missing.

Per-component feasibility:

* **Webserver** (`ps/common/webserver/`): low move effort, medium risk. It is
  already structured as a self-contained software module with README/docs/tests.
  The main hazard is `module_registry.py` scanning all `*/module.json` files; a
  software-module manifest would need to be ignored when selecting hardware
  adapters.
* **DMA helper** (`ps/common/apps/mpsoc-dma/`): low move effort, low/medium
  risk. It is only `Makefile` + `mpsoc_dma.c` plus a thin recipe. It is a
  shared kernel service that discovers Xilinx AXI DMA via the device tree, not
  a repo-owned RTL/DT module, so it needs a non-hardware module type.

Required changes for a clean promotion to `mpsoc/modules/`:

1. Add a module kind/type marker, e.g. `"kind": "service"` for webserver and
   `"kind": "kernel-module"` for DMA (or a lightweight manifest).
2. Teach `module_meta.py` to validate hardware modules with the existing RTL /
   DT / C++ / Python contract and software modules with only their applicable
   files and tests.
3. Update `modules.sh` / `quality.sh` / `ci` so `module_test` runs only the
   applicable checks per module kind.
4. Make `module_registry.py` skip non-hardware descriptors.
5. Update Yocto recipe paths:
   * `mpsoc-webserver_1.0.bb`: `FILESEXTRAPATHS` from `../../../webserver` to
     `../../../../../modules/webserver`.
   * `mpsoc-dma_1.0.bb`: `FILESEXTRAPATHS` from `../../../apps/mpsoc-dma` to
     `../../../../../modules/mpsoc-dma` (or `modules/dma`).
6. Update tests, docs, and cross-references.

**Recommendation:**

* To make `mpsoc/modules/` the single home for all reusable products: add the
  `kind` support first, then move both directories; roughly half a day of
  tooling/path work plus a Yocto rebuild check.
* To preserve strict hardware-module semantics: leave both under `ps/common`
  (or introduce a separate `mpsoc/services/` category) rather than weakening the
  module contract.
* Lowest-risk option: keep both under `ps/common` for now and link their docs
  from `doc/modules.md`; promote later only if non-hardware modules are needed.

### Follow-up: naming for a non-HW directory (`mpsoc/services/`?)

**Question:** Would `mpsoc/services/` interfere or be a misnomer with the
concept of a Linux service?

**Assessment:** Yes, somewhat. `services/` strongly implies long-running Linux
daemons / systemd units. The webserver is indeed a Linux service, but
`mpsoc-dma` is a kernel module/driver helper, not a service; future reusable
items may also be libraries, CLIs, or build helpers. The name would be a
partial misnomer and could be confused with systemd `*.service` units.

Candidate names for a non-hardware reusable category:

* `mpsoc/software/` — broad and accurate for daemons, kernel helpers, libs,
  and tools.
* `mpsoc/shared/` — emphasizes reuse across systems and targets.
* `mpsoc/components/` — neutral reusable-building-block name.
* `mpsoc/sw/` — short and tooling-friendly, but potentially confused with the
  `sw/` subdirectory inside each hardware module.

Alternative: keep `mpsoc/services/` only for daemon-like apps and place the DMA
helper elsewhere, but that introduces an extra category to maintain.

**Recommendation:** Use `mpsoc/software/` with a README defining it as
reusable non-hardware products (services, kernel helpers, libraries, tools), or
keep both under `ps/common` until a second non-hardware component justifies the
directory.

### Feedback
* it seems these various ideas are all ways to slice the system different ways
for example slicing across pure "function" boundaries, e.g. putting all
pl/ps/whatever source in a single module dir for a given function, versus distrubuting sources
accross physical boundaires (e.g. ps/pl)
* also assumes that the system is primarily pl-module based, including the sw part
however this won't always be the case, and the pl will likely have modules/accelerators
meant for specific sw apps, that may embody more than just modules
* in addition there are personel differences between ps/pl
  * historically pl was done on circuite boards by ee and ps was sepatate computer hardware with separate team
### Tasks
* with above in mind, propose a completely new repo structure for sources and docs,
and append to 
/home/randy/projects/yocto_common/doc/spec_22.md
### Proposal: a new repo structure for sources and docs

The current structure mixes three independent axes:

1. **Function/product slicing** — one directory per PL module with its RTL,
   software adapter, DT overlay, tests, and docs.
2. **Source-type slicing** — `pl/` vs `ps/`, separating RTL from software.
3. **Composition** — systems like `mpsoc_demo` that combine reusable pieces.

The module-per-directory layout assumes the primary product is a PL IP block
with software attached. That breaks down when:

* a product is **software-only**;
* a PL accelerator exists primarily to serve one software application and is
  not a reusable standalone `module`;
* one software app spans several PL blocks;
* a feature spans PL and PS sources and should be developed and reviewed as one
  unit.

The new structure separates **source type** from **function/composition** while
supporting one unified PL+PS team. `hw/` and `sw/` organize sources by technical
domain for clarity, not organizational boundaries. The product manifests
provide the functional view, and the team works across both domains from design
through software, integration, build, and test.

#### Proposed top-level layout

```text
yocto_common/
  README.md
  CODEOWNERS               # optional: maintainers per component/product
  docs/
  hw/
  sw/
  contracts/
  boards/
  products/
  yocto/
  tools/
```

#### `hw/` — PL / RTL sources

```text
hw/
  README.md
  ip/                      # reusable RTL IP and accelerators
    my_module/
      README.md
      rtl/
        my_module.vhd
      sim/
        tb_my_module.vhd
        run_ghdl.sh
        README.md
      constraints/         # optional IP-local timing/floorplan notes
  common/                  # shared RTL utilities, conventions, Tcl helpers
  platforms/               # optional board-independent PL integration helpers
```

Rule: `hw/ip/` contains reusable hardware blocks only. Product-specific
accelerators can live in `products/<product>/hw/` until they become reusable.

#### `sw/` — PS / software sources

```text
sw/
  README.md
  drivers/                 # kernel modules
    mpsoc-dma/
      README.md
      Makefile
      mpsoc_dma.c
  services/                # long-running Linux daemons
    webserver/
      README.md
      docs/
      mpsoc_webserver.py
      module_registry.py
      static/
      tests/
  libs/                    # reusable userspace libraries/adapters
    python/
      my_module/
        my_module.py
        tests/
        README.md
    cpp/
      my_module/
        include/my_module.hpp
        my_module.cpp
        README.md
  apps/                    # reusable user-facing CLIs/utilities
  common/                  # shared PS conventions/helpers
```

Rule: reusable software is grouped by software role (`drivers`, `services`,
`libs`, `apps`), not forced into a hardware module directory. A software-only
product lives naturally under `products/` with no `hw/` subtree at all.

#### `contracts/` — the PL/PS seam

```text
contracts/
  README.md
  <interface-name>/
    interface.json         # logical register map, compatible, UIO name, version, owner
    <name>.dtso            # generated/source DT overlay for this interface
    README.md              # register map, memory map references, ABI notes
```

`interface.json` is the single source of truth previously called `module.json`,
but it describes an **interface** between hardware and software rather than
asserting that the whole product is a PL module. It can describe:

* a reusable IP block's registers (`my_module`),
* a product-specific accelerator interface,
* a pure software contract if needed.

The contract owns the DT overlay and register metadata; `hw/ip/<name>` and
`sw/libs/.../<name>` consume it. `module_meta.py` becomes a contract/interface
validator and overlay generator.

Example `contracts/my_module/`:

```text
contracts/my_module/
  interface.json
  my_module.dtso
  README.md
```

#### `boards/` — board support in one place

```text
boards/
  kr260/
    README.md
    pl/                    # board-specific PL sources
      syn_par.tcl
      constraints/
      bd/
    ps/                    # board-specific PS/boot/config sources
      profile.sh
      conf/mpsoc-target.conf.in
      boot/cmd.scr
      boot/cmd-nfs.scr
    board.json             # optional: machine, clock, fixed addresses, boot artifacts
  zcu102/
  genesyszuev5/
```

This keeps board-specific PL and PS artifacts together in one board product
directory while preserving a clear source-type split. The board folder never
contains reusable IP or product software.

#### `products/` — explicit compositions and product-owned sources

```text
products/
  mpsoc_demo/
    README.md
    product.json           # composition manifest: IP, contracts, SW, overlays, packages, tests
    hw/                    # optional product-specific PL accelerators/glue
    sw/
      app/
        mpsoc-hello.cpp    # integration app using sw/libs and sw/services
      tests/
    dt/                    # optional product-specific overlays
```

`product.json` (or `product.conf`) makes composition explicit. A product can
be hardware+software, software-only, or hardware-only:

```json
{
  "name": "mpsoc_demo",
  "owner": "mpsoc",
  "version": "1.0",
  "boards": ["kr260"],
  "hardware": {
    "ip": ["hw/ip/my_module"],
    "contracts": ["contracts/my_module"]
  },
  "software": {
    "drivers": ["sw/drivers/mpsoc-dma"],
    "services": ["sw/services/webserver"],
    "libs": ["sw/libs/cpp/my_module", "sw/libs/python/my_module"],
    "apps": ["products/mpsoc_demo/sw/app/mpsoc-hello.cpp"]
  },
  "packages": ["mpsoc-hello", "my-module", "mpsoc-webserver"],
  "test_commands": ["hello", "my_module"]
}
```

This supports **functional slicing without forcing sources into one directory
per function**: the product manifest is the functional/composition view; `hw/`
and `sw/` are source-type views. It also supports
product-local accelerators that serve one app and do not need to pretend to be
reusable standalone modules.

#### `yocto/` — thin packaging layer

```text
yocto/
  meta-mpsoc/
    conf/layer.conf
    recipes-apps/
      mpsoc-hello/
      mpsoc-webserver/
    recipes-kernel/
      mpsoc-dma/
      mpsoc-uio/
    recipes-bsp/
      device-tree/
      bitstream/
      fsbl-firmware/
      pmu-firmware/
      u-boot/
      hdf/
```

Recipes stay thin and point at `sw/`, `products/`, `contracts/`, and `boards/`.
`FILESEXTRAPATHS` references stable source paths without coupling Yocto recipe
placement to source-type directories.

#### `tools/` — build and validation tooling

```text
tools/
  scripts/                 # setupProj.sh, build/boot/deploy/test helpers
  python/
    module_meta.py         # rename later to contract validation/render tool
    module_registry.py     # descriptor discovery (may move if only webserver uses it)
  ci/                      # host-side CI scripts/checks
```

#### `docs/` — organized by task/audience, with component docs co-located

```text
docs/
  README.md                # map of documentation and repo layout
  architecture/
    overview.md            # source domains, product model, composition (Mermaid)
    product-model.md       # components, contracts, products, boards
    interfaces-and-dt.md   # contracts, generated overlays, DT/UIO flow
    composition.md         # product manifests and how sources are assembled
  guides/
    setup.md
    build.md
    boot.md
    testing.md
    adding-pl-ip.md
    adding-sw-component.md
    adding-product.md
    adding-board.md
  reference/
    layout.md
    manifests.md
    commands.md
    target-profiles.md
    env-overrides.md
  apps/
    index.md
    dma.md
    webserver.md
  specs/
    spec_15.md ... spec_22.md
```

Documentation rules:

* Each reusable component (`hw/ip`, `sw/drivers`, `sw/services`, `sw/libs`),
  each product, and each board has its own `README.md` beside its sources.
* Cross-cutting docs live in `docs/` and are organized by reader task, not by
  mirroring every directory.
* Mermaid diagrams belong in the component/service/architecture docs for
  interconnect, sequence, DT, and packaging flows.
* `docs/specs/` holds historical task specs/proposals; `docs/decisions/` can
  hold ADRs if design decisions need a stable record.

#### Mapping the current example into the new structure

| Current location | Proposed location |
| --- | --- |
| `mpsoc/modules/my_module/rtl`, `sim` | `hw/ip/my_module/rtl`, `sim` |
| `mpsoc/modules/my_module/module.json`, `.dtso` | `contracts/my_module/interface.json`, `my_module.dtso` |
| `mpsoc/modules/my_module/sw/python/my_module.py` | `sw/libs/python/my_module/` |
| `mpsoc/modules/my_module/sw/cpp/` | `sw/libs/cpp/my_module/` |
| `mpsoc/modules/my_module/sw/apps/my_module_cli.cpp` | `sw/apps/my_module/` or product app |
| `mpsoc/ps/common/apps/mpsoc-dma/` | `sw/drivers/mpsoc-dma/` |
| `mpsoc/ps/common/webserver/` | `sw/services/webserver/` |
| `mpsoc/systems/mpsoc_demo/` | `products/mpsoc_demo/` |
| `mpsoc/pl/<board>/` | `boards/<board>/pl/` |
| `mpsoc/ps/<board>/` | `boards/<board>/ps/` |
| `mpsoc/ps/common/meta-mpsoc/` | `yocto/meta-mpsoc/` |
| `mpsoc/ps/common/scripts/` | `tools/scripts/` |
| `mpsoc/ps/python/module_registry.py` | `tools/python/` or `sw/services/webserver/` |
| `doc/*.md` | `docs/**/**` (task/audience-oriented) |

#### Tradeoffs / notes

* **Pros:** supports software-first products; keeps RTL and software source
  domains clear while one unified team works across them; allows
  product-specific accelerators and apps; makes PL/PS contracts explicit;
  scalable to many boards/products; docs organized by reader task.
* **Cons:** more top-level directories; requires manifests and validation so
  composition stays coherent; migration touches every build script, recipe,
  test path, and doc.
* **Migration approach:** introduce the new trees and manifests alongside the
  current `mpsoc/modules`/`systems` layout, add resolver/validation support,
  migrate one slice at a time (contracts + `my_module`, then services/drivers,
  then boards/products), update CI and docs, then remove compatibility paths.
* **Maintainership:** the unified PL+PS team owns all source domains and
  reviews changes end-to-end. Optional `CODEOWNERS` entries, if used, identify
  maintainers per component, product, or board.

### Feedback
* all looks good
* one thing though, is that we are trying to combine the concept
of a ps and pl team, more closely into one
* therefore we don't want any notion of separate hw/sw teams to be part of this
strategy or documentation
* please update plan in 
/home/randy/projects/yocto_common/doc/spec_22.md
with this in mind
### Implementation status: per-module web pages and module-owned UI

Implemented module-owned UI pages/sections:

* `my_module/module.json` now declares `ui` metadata (title, styles, scripts,
  pages/fragment).
* Module UI lives under `mpsoc/modules/my_module/sw/web/`
  (`app.js`, `style.css`, `pages/counter.html`); the Counter panel was moved out
  of the shared frontend.
* Webserver now discovers all modules via `module_registry.discover_descriptors()`,
  serves `/modules/`, `/modules/<name>/`, and guarded module assets under
  `/modules/<name>/ui/<path>`, and exposes module-scoped APIs at
  `/api/modules/<name>/...` while keeping legacy default-module routes.
* Module scripts/styles are injected from `module.json` metadata; module JS
  hooks register through `window.MpsocUI.register({init, onRefresh, onWrite})`.
* Shared frontend owns navigation, module index, generic register table, and
  errors; module pages/fragments/styles/scripts are owned by the module.
* Yocto recipe installs module web assets to
  `/usr/share/mpsoc/modules/<name>/web/` and shared `modules.html`/`modules.js`.
* Host tests added for module listing, per-module page/assets, traversal
  rejection, and module-scoped APIs; `ci kr260` passes (16 Python tests + all
  existing module/system checks).

### Recommendations: simplifying adding a new module (using `my_module` as example)

`my_module` is a good reference, but copying it currently requires editing many
files manually (`module.json`, `.dtso`, RTL/sim, Python/C++ libraries, tests,
CLI app, web UI, scripts, Yocto recipes, `system.conf`, `syn_par.tcl`,
`main.sh`, and docs). Recommended simplifications:

1. **Add a scaffold generator** (`new_module <name>` /
   `tools/scaffold_module.py`) that copies from `my_module`, renames symbols and
   files, generates `module.json` + `ui` metadata, runs
   `module_meta.py render-dt`, creates RTL/sim/Python/C++/app/web/script stubs,
   and renders thin Yocto recipe(s) from templates.
2. **Make `module.json` the single composition manifest**. Extend it to declare
   or drive RTL source/instance, DT overlay/interface contract, Python/C++/UI
   artifacts, Yocto recipe/package names, host script/command, and capability
   flags (`has_rtl`, `has_sim`, `has_cpp`, `has_ui`, etc.). Then build, test, and
   validation tooling derive behavior from declared capabilities instead of
   requiring every module to contain every artifact.
3. **Remove remaining hardcoded `my_module` wiring**:
   * `syn_par.tcl` should resolve module RTL, instance, and reference from the
     selected system's enabled modules instead of hardcoding `my_module`.
   * `main.sh` should provide a generic `module <name> ...` dispatcher; module
     scripts register a standard entrypoint instead of adding per-module
     wrappers.
   * `device-tree.bbappend` should continue iterating enabled modules, deriving
     overlays/sources from manifests.
   * Yocto should either generate per-module thin recipes from a template or use
     a generic recipe driven by the module manifest.
4. **Generate DT overlays during builds**. `module.json` already drives
   `module_meta.py render-dt`, but it is a manual step. Generate the `.dtso` in
   the module/PL/Yocto flow so committed/generated overlays cannot drift.
5. **Share DT/UIO/register helpers**. Module Python/C++ libraries should contain
   metadata and module-specific behavior; move common DT discovery, UIO/devmem
   mapping, and register helpers into shared runtime libraries so new modules do
   not copy boilerplate.
6. **Zero-config webserver integration**. The generic register page already
   works when a module has no `ui` metadata; document `module.json` as the only
   requirement and `sw/web/` as optional module-owned pages/sections.
7. **One canonical “adding a module” guide**. Keep `docs/modules.md` as the
   single checklist, make `my_module/README.md` a short annotated example, and
   use `module_test <name>` + `validate <target>` to verify a scaffolded module
   without hardware.

Priority order: scaffold generator -> capability-based manifest/validation ->
remove hardcoded `syn_par.tcl`/`main.sh` wiring -> build-time overlay generation
-> shared DT/UIO helpers.

### Feedback
* Agree, there are too many files to change manually
* However don't want a scaffolding generator
* Instead want to simplify if possible
* Go back to having separate modules dirs for both ps and pl
with respective sources, since that's consistent with existing ps/pl split
in other places

### Revised structure decision (supersedes the `hw/`/`sw/`/`products/` proposal)

Feedback decisions:

* **No scaffolding generator.** Simplify by convention, manifests, and automatic
  discovery rather than generating files.
* **Return to separate `pl` and `ps` module directories**, consistent with the
  existing `pl`/`ps` split used elsewhere in the repo.
* Keep the **unified PL+PS team** concept: `pl/` and `ps/` are source locations,
  not separate team boundaries.

#### Revised layout

```text
yocto_common/
  doc/
  mpsoc/
    pl/
      modules/
        my_module/
          README.md          # PL-side overview: RTL, sim, constraints
          rtl/my_module.vhd
          sim/tb_my_module.vhd
          sim/run_ghdl.sh
          sim/README.md
        <other_pl_module>/
      common/                # shared RTL/Tcl conventions
      <board>/               # board PL scripts (kr260, zcu102, ...)
    ps/
      modules/
        my_module/
          README.md          # PS-side overview: libs, tests, app, web UI
          sw/python/my_module.py
          sw/cpp/include/my_module.hpp
          sw/cpp/my_module.cpp
          sw/tests/test_my_module.py
          sw/apps/my_module_cli.cpp
          sw/web/            # optional module-owned UI pages/assets
          scripts/my_module.sh
        webserver/
          README.md
          docs/
          mpsoc_webserver.py
          module_registry.py
          static/
          tests/
        mpsoc-dma/
          README.md
          Makefile
          mpsoc_dma.c
        <other_ps_module>/
      common/                # shared scripts, conf, meta-mpsoc, shared apps
      <board>/               # board PS profile/boot/conf (kr260, ...)
    contracts/
      my_module/
        module.json          # single source of truth: registers/interface/ui
        my_module.dtso       # generated from module.json + board base/size
        README.md            # cross-boundary contract/register map
      <other_module>/
    systems/
      mpsoc_demo/
        README.md
        system.conf          # composition: enabled modules/overlays/packages/tests
        sw/app/mpsoc-hello.cpp
```

Rules:

* A module name is the shared key across `pl/modules/<name>/`,
  `ps/modules/<name>/`, and `contracts/<name>/`.
* Only create the side(s) a module needs:
  * PL-only accelerator: `pl/modules/<name>/` + `contracts/<name>/`
  * Software-only component/service: `ps/modules/<name>/` only
  * PL+PS product module: both `pl/modules/<name>/` and `ps/modules/<name>/`
    plus `contracts/<name>/`
* `contracts/<name>/module.json` is the single manifest for register map,
  interface metadata, compatible/UIO name, register count, and optional UI
  metadata. Physical base/size/clock stay in board profiles.
* `contracts/<name>/<name>.dtso` is generated during the build from the contract
  and board mapping, not hand-edited.
* `pl`/`ps` directory separation matches the rest of the repo; one unified
  team works across both.

#### Simplifying “add a module” without a generator

The standard module path should require editing only:

1. Add/modify sources under `pl/modules/<name>/` and/or `ps/modules/<name>/`.
2. Add/update `contracts/<name>/module.json` (existing module already needs
   this).
3. Add `<name>` to the selected system's `mpsoc/systems/<system>/system.conf`
   (existing module already needs this).
4. Update the board address/clock mapping only if the PL block needs a new
   physical slot.

Everything else should be convention/discovery-driven instead of manually
edited:

* **PL build**: `syn_par.tcl` resolves enabled module RTL from
  `pl/modules/<name>/rtl/` and creates/connects the AXI-Lite block generically;
  no per-module Tcl edits.
* **DT generation**: build renders overlays from `contracts/<name>/module.json`
  + board profile; no manual `.dtso` edit.
* **Yocto packaging**: replace per-module boilerplate recipes with a generic
  convention-based module recipe (or recipe templates without a generator) that
  installs declared/standard `sw/python`, `sw/cpp`, `sw/apps`, `sw/web`, and
  host scripts; special cases can add a small `.bbappend`.
* **Host commands**: `ps/modules/<name>/scripts/*.sh` auto-loads via
  `modules.sh`; `main.sh` exposes a generic `module <name> ...` dispatcher
  instead of adding a `my_module()` wrapper per module.
* **Validation**: extend `module.json` capability fields so `module_test` and
  `validate` check only the sides/artifacts that exist (allow PS-only/PL-only
  modules) while still enforcing the contract when a side is present.
* **Webserver**: `module.json` is sufficient for the generic register page;
  `ps/modules/<name>/sw/web/` is optional for module-owned pages/sections and
  is discovered/installed automatically.

#### What stays shared/common

* `mpsoc/ps/common/`: build/boot/deploy scripts, Yocto layer (`meta-mpsoc`),
  shared config templates, and generic helpers (e.g. `mpsoc-uio`).
* `mpsoc/pl/common/`: shared RTL/Tcl/constraints conventions.
* `mpsoc/systems/<system>/`: explicit composition only (modules, overlays,
  packages, test commands, owner); system integration apps remain under
  `systems/<system>/sw/app/`.
* `mpsoc/contracts/`: only cross PL/PS interfaces (register map + generated DT
  overlay + contract README).

This keeps the existing `pl`/`ps` mental model, avoids per-module wiring in
build scripts/recipes/host commands, and reduces adding a new module to its
sources + contract manifest + system composition entry.


### Implementation status: split PL/PS module layout

Implements the revised structure (no scaffolding generator):

* Module sources are split consistently with `pl`/`ps`:
  * `mpsoc/pl/modules/my_module/` (RTL, sim, PL README)
  * `mpsoc/ps/modules/my_module/` (Python/C++ libs, tests, app, web UI, host script, PS README)
  * `mpsoc/ps/modules/webserver/` (moved from `ps/common/webserver/`)
  * `mpsoc/ps/modules/mpsoc-dma/` (moved from `ps/common/apps/`)
* Cross-boundary contracts moved to `mpsoc/contracts/my_module/`
  (`module.json`, generated `my_module.dtso`, contract README).
* `modules.sh` now exposes PL/PS/contracts path helpers and discovers modules
  across all three trees; host scripts load from `ps/modules/<name>/scripts/`.
* `module_meta.py` validates split sources with capability-based checks and
  regenerates overlays into `contracts/<name>/`.
* `quality.sh` runs module tests across PL sim + PS tests/C++ and discovers
  contract modules; webserver tests move with the service module.
* `systems.sh` validates contracts and PL/PS side presence; module requirements
  read version from `contracts/<name>/module.json`.
* PL build (`syn_par.tcl`) resolves enabled module RTL from
  `MPSOC_PL_MODULES_DIR` and creates/connects one AXI-Lite instance per module
  with sequential slots from `MPSOC_AXI_LITE_BASE`; no per-module Tcl edits.
* Yocto `layer.conf` defines `MPSOC_PL_MODULES_DIR`, `MPSOC_PS_MODULES_DIR`,
  `MPSOC_CONTRACTS_DIR` (with `MPSOC_MODULES_DIR` compatibility alias) and
  recipes/device-tree bbappend point at the new paths.
* Host commands expose generic `module <module> <target> [args]` dispatch while
  keeping `my_module`.
* Docs updated to the split layout; `ci kr260`, `validate kr260`, and
  `module_test my_module` pass.

### Overview
* there seems to be a lot of boilerplate code in 
/home/randy/projects/yocto_common/mpsoc/ps/modules/my_module
* please try and refactor/reuse common items, and put those items in ps/modules/common
directory structure, with same apps/cpp/python/tests/web/README directories
* this is so that new modules can be created with minimal copy/pasting required
sharing common module infra


### Implementation status: shared PS module infrastructure

* Added `mpsoc/ps/modules/common/` with module-style subdirectories:
  `python/`, `cpp/`, `apps/`, `tests/`, `web/`, `scripts/`, and `README.md`.
* Extracted shared Python runtime `mpsoc_module.py` (`ModuleSpec`, descriptor
  lookup, DT discovery, UIO/devmem/simulated backends, RegisterBank, selftest)
  and generic `module_test_cli.py`.
* Extracted shared C++ runtime `mpsoc_module.hpp/.cpp` (`ModuleConfig`,
  `RegisterBlock`, `AxiLiteMap`, DT/UIO discovery, selftest) and generic
  `module_cli.hpp/.cpp`.
* Extracted shared host helper `module_helpers.sh` and loaded common module
  scripts before module scripts.
* Made `my_module` files thin adapters: `my_module.py`, `my_module.hpp/.cpp`,
  `my_module_cli.cpp` (~10 lines), `test_my_module.py` (~20 lines), and
  `scripts/my_module.sh` (~3 lines).
* Updated `quality.sh` to compile/link common C++ sources, `modules.sh` to
  expose `mpsoc_common_ps_dir()` and skip `common` as a module, and Yocto
  recipes/install to include the shared Python/C++/CLI files.
* `ci kr260`, `validate kr260`, and `module_test my_module` pass.


### Update
* Create step-by-step procedure in
/home/randy/projects/yocto_common/mpsoc/ps/modules/README.md
describing how to create a new module using my_module as a reference
* It shall include web/c++/python updates

### Implementation status: new-module procedure

Added `mpsoc/ps/modules/README.md` with a step-by-step checklist for creating a
new module from `my_module`, covering:

* contract creation and DT overlay generation
* PL RTL/sim wiring
* thin PS Python adapter over `ps/modules/common/python/mpsoc_module.py`
* thin PS C++ library/app adapters over `ps/modules/common/cpp/` and
  `common/apps/module_cli.cpp`
* optional module-owned web pages/sections via `module.json` `ui` metadata and
  `sw/web/` using `window.MpsocUI`
* thin Python tests and host helper scripts
* system.conf composition and Yocto packaging
* host/hardware validation commands


### Implementation status: reduce per-module boilerplate

* Generic Python adapter: added `mpsoc_module.build_module_adapter(descriptor)`
  and webserver fallback. Standard modules need no `sw/python/<name>.py`; a
  custom adapter file is loaded only when present. Added
  `module_test_cli.load_generic_adapter()` for tests.
* Generated C++ contract header: added `module_meta.py render-cpp <module>`,
  generating `<name>_contract.hpp` (name, prefixes, counts, register count,
  magic, counter index) in `mpsoc::<name>`. `my_module.hpp/.cpp` no longer
  duplicate constants; `quality.sh` and Yocto recipes regenerate the header
  during builds, and `module_meta.py validate` checks committed/generated
  headers are current.
* Convention-based Yocto packaging: added generic `mpsoc-modules` recipe
  (contracts, optional Python adapters/tests, module web assets, shared Python
  runtime) and `mpsoc-module-apps` recipe (builds all enabled modules with
  `sw/cpp` + `sw/apps/<name>_cli.cpp`). Removed the per-module `my-module`
  recipe; `mpsoc-webserver` now depends on `mpsoc-modules`.
* Updated `system.conf` package defaults, module docs, and the new-module guide.
* `ci kr260` passes including the new generic-adapter test.

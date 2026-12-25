### Overview
* `my_module` is the reference module for adding a new PL/PS product
* its sources are in git and documented in
  `/home/randy/projects/yocto_common/mpsoc/modules/my_module/README.md`
* the README describes all relevant portions of the module, including PL/PS
  parts and how to test it, so someone can copy/modify it to add something new
### Tasks
* implement the above



### Overview
* Want to explore a change in direction for the repo
* Rather than having the repo split between ps and pl, where each has a module by the same name as necessary
want to explore having e.e. a single "modules" dir, with ps and pl portions, treating it essentially as
a single "product" with ps and pl parts to realize it
* Idea here is to deviate from the traditional hw/sw split in tooling/training/personnel, and treat
then as parts of the same product worked on by same personel
### Tasks
* Create a plan and append to 
/home/randy/projects/yocto_common/doc/spec_15.md
---

## Plan: unify PL/PS per-module into `mpsoc/modules/`

### Goal / direction

Stop treating the repository as two parallel products (`mpsoc/pl/*` and
`mpsoc/ps/*`) with a module split across both trees. Instead, make each module a
single product owned by one person/team, containing the PL and PS parts needed
to realize it, under one top-level `mpsoc/modules/<module>/` directory.

```text
mpsoc/
  modules/
    my_module/
      README.md
      my_module.dtso
      rtl/my_module.vhd
      sim/tb_my_module.vhd
      sim/run_ghdl.sh
      sim/README.md
      sw/cpp/include/my_module.hpp
      sw/cpp/my_module.cpp
      sw/python/my_module.py
      sw/tests/test_my_module.py
      sw/apps/my_module.cpp
      scripts/my_module.sh        # host helper / mpsoc command
  systems/
    mpsoc_demo/
      README.md
      system.conf                # explicit module/overlay composition
      sw/app/mpsoc-hello.cpp     # integration app
  pl/<board>/                       # board-specific PL integration (unchanged in phase 1)
  ps/<board>/                       # board-specific PS profile/boot/conf (unchanged in phase 1)
  ps/common/                        # shared infrastructure only (no module code)
```

Scope decision for this plan: keep board folders (`pl/<board>`, `ps/<board>`)
and shared infra (`ps/common`) in place for now; only module-owned artifacts
move. Moving board folders can be a later phase if still desired.

### Principles

* One module directory is the source of truth for that product: RTL, DT overlay,
  simulation, userspace app/helper, recipe(s), module docs, and module test
  entrypoint live together.
* Shared infrastructure stays shared: build scripts, Yocto layer, common apps
  (`mpsoc-hello`, `mpsoc-dma`, webserver core), UIO config, board profiles/boot.
* Tooling should discover modules by convention (`mpsoc/modules/<name>/...`)
  rather than hardcoding split PL/PS paths.
* Existing repo conventions remain: target profiles are board-only, common code
  never hardcodes a board name, and no board-specific artifacts are placed in a
  module directory.
* Preserve a compatibility window (path resolver or symlinks) so the existing
  `mpsoc_*` commands and docs keep working while migration completes.

### Phased tasks

#### Phase 1 - Define module contract and layout

* Document the module contract in `doc/architecture.md` and
  `doc/repository_layout.md`: required/optional subdirectories, naming rules
  (`y-module` recipe names due to BitBake `_` semantics), how a module declares
  PL sources, DT overlay(s), app recipe(s), host helper(s), and tests.
* Decide whether module metadata is pure convention or a small manifest (for
  example `mpsoc/modules/<name>/module.conf` or `module.yaml`) listing:
  module display name, PL RTL files, DT overlays, GHDL sim command, Yocto
  recipe(s) to add to `IMAGE_INSTALL`, host script(s) to source/enable,
  python/webserver hooks, and default register metadata. Prefer convention first
  with an optional manifest only if discovery gets ambiguous.
* Choose and document a single discovery API for scripts/Tcl/BitBake, for example:
  * Bash: `mpsoc_modules_dir`, `mpsoc_module_dir`, `mpsoc_list_modules`,
    `mpsoc_module_enabled` in `ps/common/scripts/modules.sh`.
  * Tcl: `modules_dir` pointing at `mpsoc/modules`, with module RTL paths
    derived from `<name>/rtl`.
  * BitBake: `MPSOC_MODULES_DIR` plus per-module `FILESEXTRAPATHS`/recipe paths
    relative to the module directory, or a generated staging directory populated
    by the build scripts.

#### Phase 2 - Create unified tree and migrate existing modules

* Create `mpsoc/modules/` (initially empty or with git moves).
* Migrate modules into the flattened product layout:
  * RTL -> `mpsoc/modules/<name>/rtl/<name>.vhd`.
  * GHDL testbench/runner -> `mpsoc/modules/<name>/sim/`.
  * DT overlay -> `mpsoc/modules/<name>/<name>.dtso` at the module root
    (PL<->PS contract).
  * Unit SW (app/demo, register helpers, unit tests) ->
    `mpsoc/modules/<name>/sw/`.
  * Host helper script -> `mpsoc/modules/<name>/scripts/`.
  * Single `README.md` at the module root.
  * Integration products and apps -> `mpsoc/systems/<name>/` with an explicit
    `system.conf` and `sw/app/`.
* Keep Yocto recipes in `mpsoc/ps/common/meta-mpsoc` as thin wrappers pointing
  at the unified module paths; keep shared webserver/infra under `ps/common`.

#### Phase 3 - Update build/tooling wiring

* `mpsoc/pl/kr260/scripts/syn_par.tcl` (and any other board Tcl):
  * Set `pl_modules_dir` to `mpsoc/modules` (or a resolved `MPSOC_MODULES_DIR`).
  * Point RTL at `$modules_dir/<module>/rtl/<module>.vhd`.
  * Prefer reading the module name from board config/profile where reasonable;
    at minimum keep a single clearly named module variable instead of scattered
    paths.
* `mpsoc/ps/common/scripts/`:
  * Update `yocto.sh`/`pl.sh`/`deploy.sh`/`qspi.sh` for new paths
    (`ps/common` references that move; module app/script discovery).
  * Add a registry/loader for module host helpers (replace hardcoded
    `my_module.sh` sourcing in `setupProj.sh` if modules become discoverable).
  * Update `ps/common/scripts/main.sh` help/compat wrappers as needed.
* Yocto layer:
  * `recipes-bsp/device-tree/device-tree.bbappend`: update
    `FILESEXTRAPATHS`/overlay search to
    `${MPSOC_MODULES_DIR}/<name>/<name>.dtso`; consider supporting multiple
    module overlays via a module list instead of editing bbappend per module.
  * Module recipes: adjust `FILESEXTRAPATHS` and `SRC_URI` to the unified paths
    (for example `${THISDIR}/.../modules/my_module/sw`), or stage app
    sources into `WORKDIR` via a common helper.
  * Keep shared recipes (`mpsoc-uio`, `mpsoc-dma`, `mpsoc-webserver`,
    `mpsoc-hello`, `mpsoc-bitstream`, `external-hdf`, `u-boot`) under
    `ps/common/meta-mpsoc` unless a file is truly module-owned.
  * Update `ps/common/conf/mpsoc-common.conf.in` only for shared packages; move
    module-specific packages to a documented per-board/module selection step.
* Python/webserver:
  * Module-specific Python helpers/tests live in module `python/`; the
    shared webserver stays in `ps/python/` and imports the enabled module helper.
    Avoid breaking the existing `test-my-module` command; preserve aliases
    until phase 5.
* Board profiles:
  * Keep `ps/<board>/profile.sh` as-is except any module path/name variables.
  * Verify no board-specific paths leak into module directories.

#### Phase 4 - Documentation and examples

* Update `doc/repository_layout.md` and `doc/architecture.md` with the unified
  layout and the module contract.
* Document the flattened module layout in `doc/modules.md` and
  `mpsoc/modules/my_module/README.md`, including:
  * copying `my_module` into `modules/<name>/`,
  * adding `rtl/`, `sim/`, `<name>.dtso`, `app/`, `python/`, `scripts/`,
  * registering the module with the build/tooling,
  * test sequence (GHDL, host Python/C++ compile, PL build, Yocto build, boot,
    host helper, webserver).
* Update `mpsoc/modules/my_module/README.md` paths and the "modifying this
  example" checklist to the flattened module layout.
* Update `doc/build.md`, `setup.md`, `modules.md`, `architecture.md`,
  `repository_layout.md`, and `more_documentation.md` where paths/examples
  change.

#### Phase 5 - Compatibility cleanup and validation

* Remove temporary compatibility symlinks/aliases after all scripts, recipes,
  and READMEs use the flattened `mpsoc/modules/<name>/...` layout.
* Search for stale references:
  * `grep -R "modules/.*/pl\|modules/.*/ps" .`
  * `grep -R "ps/src\|ps/python\|pl/src\|pl/sim" .`
  * `grep -R "my_module/dts" .`
* Verification checklist (host, no board required first):
  * `bash -n setupProj.sh mpsoc/ps/common/scripts/*.sh`
  * `python3 -m unittest discover -s mpsoc/ps/python/tests -v`
  * `python3 mpsoc/modules/my_module/sw/tests/test_...py --simulate` (path per final
    layout)
  * GHDL: `(cd mpsoc/modules/my_module/sim && ./run_ghdl.sh)`
  * Compile C++ app from its new module path with
    `g++ -std=c++17 -O2 -Wall -Wextra ...`.
  * `source setupProj.sh && status kr260`
  * `build_pl kr260` (or dry-run/inspect Tcl resolves new RTL path)
  * `configure kr260 && yocto_build kr260`
  * Verify the device-tree bbappend finds the module overlay and the image
    includes module packages.
* On-board validation:
  * boot updated image/DTB/bitstream,
  * `my_module kr260 --load 0x1000 --iterations 5`,
  * `hello kr260`,
  * `webserver_test kr260` / `webserver kr260 --open`.

### Risks / notes

* BitBake recipe/layer paths are sensitive to `THISDIR` depth; changing module
  placement requires updating every `FILESEXTRAPATHS` and `SRC_URI` carefully.
* `syn_par.tcl` hardcodes module RTL paths and a module reference
  (`my_module`); keep instance/address wiring stable during migration to avoid
  breaking the block design and DT node expectations.
* `my_module` is currently partially integrated into shared apps
  (`mpsoc-hello`, webserver, Python helper) rather than strictly module-local;
  phase 3 must explicitly decide what stays shared vs module-owned, otherwise
  the unified layout will be cosmetic only.
* Dual-maintaining old and new paths during transition can cause silent drift;
  prefer git `mv` plus a short-lived path resolver, and remove old directories
  in the same change where feasible.
* Yocto `IMAGE_INSTALL` in `mpsoc-common.conf.in` is global; per-module packages
  need a clear mechanism (board/target config or module registry) so common
  images do not accidentally include modules a board does not build.

### Open questions to resolve before implementation

1. Should board folders also be unified later (for example
   `mpsoc/targets/<board>/{pl,ps}`), or only modules in this change?
2. Are module apps/recipes moved physically into the module directory, or do
   recipes stay in `meta-mpsoc` as thin wrappers that reference module sources?
3. Do we want a module manifest, or is directory convention plus naming enough
   for discovery?
4. Should the module's PS app/script/webserver pieces be auto-registered by the
   build scripts, or explicitly selected per target?
5. What compatibility period is required for existing `mpsoc_*` commands and
   tutorial paths?

### Feedback
1. list pros and cons of this
2. list pros and cons of this
3. list pros and cons of this
4. list pros and cons of this
5. what is a compatibility period
append to 
/home/randy/projects/yocto_common/doc/spec_15.md
---

## Answers to open questions

### 1. Unify board folders too (`mpsoc/targets/<board>/{pl,ps}`) vs keep `pl/<board>` / `ps/<board>`?

**Pros (unify boards too):**
* Matches the "one product" mental model end-to-end: board files also live in
  one place, owned by one board bring-up person.
* Removes the last split where a board change touches both `pl/` and `ps/`
  trees.
* Simpler top-level layout: `modules/`, `targets/`, `common/` (or similar),
  no parallel PL/PS hierarchies.
* Easier to document and teach: one directory per thing you work on.

**Cons (unify boards too):**
* Larger migration touching profiles, boot templates, targets docs, and every
  `mpsoc/pl/<board>`/`mpsoc/ps/<board>` path; higher risk in the same change.
* Board work is inherently a mix of PL and PS, but Xilinx/Vivado and Yocto
  tooling still have hard PL/PS boundaries, so some split reappears inside the
  board folder anyway.
* More merge conflicts if multiple people touch the same board directory during
  bring-up.
* Board profiles are sourced by `select_target`; moving them needs extra
  path resolution work with no functional gain during module migration.

**Recommendation:** keep board folders split in this change; revisit after the
module layout stabilizes.

### 2. Physically move module apps/recipes into the module dir vs keep recipes in `meta-mpsoc` as thin wrappers?

**Pros (move physically into module):**
* True single source of truth: everything for a module is in its directory,
  matching the stated goal.
* Adding/removing a module is mostly a directory add/remove plus recipe
  registration.
* Module owner can edit RTL, DT, unit test, app, and recipe in one commit
  without navigating the Yocto layer tree.

**Cons (move physically into module):**
* Yocto layer `THISDIR`/`FILESEXTRAPATHS` paths become fragile and less
  conventional; BitBake layers usually hold recipes under
  `recipes-*/*/*.bb`.
* Recipe discovery, `IMAGE_INSTALL` naming, and layer tooling expect recipes in
  the layer tree; moving recipes out can confuse `bitbake-layers` and future
  maintainers.
* Shared apps/recipes (`mpsoc-hello`, `mpsoc-webserver`, `mpsoc-dma`, `mpsoc-uio`)
  are not module-owned and must stay in `meta-mpsoc`, creating a split model.

**Pros (recipes stay in `meta-mpsoc` as thin wrappers):**
* Keeps Yocto layer structure conventional and tooling-friendly.
* Small blast radius in the build system; recipes point at module paths.
* Easy for shared infrastructure and module recipes to coexist.

**Cons (recipes stay in `meta-mpsoc`):**
* Module is still split across `modules/<name>` and `meta-mpsoc/recipes-*`,
  partly defeating the single-product goal in the PS packaging dimension.
* Adding a module requires edits in two trees (module dir + layer tree).
* Wrapper recipes can drift from module layout.

**Recommendation:** keep the Yocto layer as the packaging home, but make recipes
thin and path-driven from a `MPSOC_MODULES_DIR`/module registry; allow module
sources to live in `modules/<name>/`.

### 3. Module manifest vs pure directory convention?

**Pros (manifest):**
* Explicit machine-readable list of RTL files, overlays, recipes, scripts,
  Python/webserver hooks, and tests; tooling does not guess.
* Supports unusual modules with multiple overlays, multiple recipes, extra
  sim commands, or generated files.
* Easier to validate (`mpsoc_check_modules`) and to select packages per target.
* Module author documents intent in one place; less hidden magic.

**Cons (manifest):**
* Another file/schema to maintain and version; can drift from actual files.
* Boilerplate for simple modules like `my_module`.
* Tooling must implement and parse the manifest in Bash, Tcl, Python, and
  BitBake (or generate intermediates), adding complexity.
* Two sources of truth if filenames also follow convention.

**Pros (pure convention):**
* Zero boilerplate; copying a module directory is enough.
* Simple to understand and teach: fixed names (`rtl`, `sim`, `<name>.dtso`,
  `app`, `python`, `scripts`).
* No parser/schema needed; globbing by convention works everywhere.
* Less documentation and no schema migration.

**Cons (pure convention):**
* Ambiguous when a module has multiple apps, overlays, test types, or optional
  PS pieces; globbing may pull in unintended files.
* No place for module-level metadata (register map, default package list,
  enabled targets) other than parsing source/doc files.
* Harder to validate and to auto-register per-target `IMAGE_INSTALL`/helpers
  cleanly.

**Recommendation:** start with convention for the common case and add an
optional manifest only when a module needs non-standard artifacts; document
what convention auto-discovers.

### 4. Auto-register module PS pieces vs explicit per-target selection?

**Pros (auto-register):**
* Adding a module under `modules/` makes its app recipe/script/test discoverable
  with minimal wiring, reinforcing single-product ownership.
* Less chance a module is built but its host helper or package is forgotten.
* Consistent behavior across modules and boards.

**Cons (auto-register):**
* Every module's packages/overlays could leak into every image, bloating images
  and changing DT for boards that do not use the module.
* Hard to handle board-specific module sets, address conflicts, or
  incompatible clock/interface assumptions.
* Hidden coupling makes builds harder to reason about and debug; silencing a
  module needs an exclusion mechanism.
* Auto-sourced host scripts can introduce command-name collisions or side
  effects in `setupProj.sh`.

**Pros (explicit per-target selection):**
* Clear, inspectable contract: each board/profile lists enabled modules and
  packages.
* No accidental image bloat or DT overlay leakage; easy to keep boards minimal.
* Supports modules that are mutually exclusive or board-specific.
* Matches existing explicit `IMAGE_INSTALL` and `syn_par.tcl` wiring model.

**Cons (explicit per-target selection):**
* Adding a module requires edits to board/target config and build scripts.
* Duplicated wiring across boards can drift.
* Slightly more friction for a module author, weakening the "copy a directory"
  story.
* Shared vs module-specific package lists need clear documentation to avoid
  inconsistency.

**Recommendation:** keep module enablement explicit per target through the
profile/manifest, while making discovery/registration boilerplate-free (for
example `MPSOC_MODULES="my_module"` in the target profile
and a common resolver that maps module name to paths, recipes, overlays, and
host scripts).

### 5. What is a compatibility period?

A compatibility period is a transitional window during a migration where both
the old and new layouts/interfaces remain supported at the same time.

* Old paths/commands (existing `mpsoc_<name>` commands, old doc paths, old Yocto
  recipe source paths) continue to work, usually via symlinks, path-resolver
  fallbacks in scripts, and alias commands.
* New paths (`mpsoc/modules/<name>/{rtl,sim,app,python,scripts}` plus
  `<name>.dtso`) are introduced and become the documented default.
* During the window, changes are kept in sync or the old paths are thin
  forwarders so nothing silently drifts; all new work and docs use the new
  layout.
* The period ends (phase 5) when scripts, recipes, tests, tutorials, and READMEs
  have been verified against the new layout and the shims are removed in one
  explicit cleanup change.
* In this repo, a short compatibility period is recommended (for example one
  milestone/merge cycle) mainly for `setupProj.sh` command names, Yocto recipe
  paths, and tutorial/documentation links; keeping dual paths much longer
  increases maintenance and drift risk.

### Feedback
* Follow your recommendation for 1-5
* Also remove superseded tutorial/example files; `my_module` is the reference.
---

## Implementation status

Implemented per the recommendations above:

* Boards stay split under `mpsoc/pl/<board>` and `mpsoc/ps/<board>`.
* Modules use the flattened `mpsoc/modules/<module>/` layout (`rtl/`, `sim/`,
  `<module>.dtso`, `sw/`, `scripts/`); `my_module` is the sole reference
  module. Integration product source lives in `mpsoc/systems/mpsoc_demo/`
  (`system.conf` + `sw/app/mpsoc-hello.cpp`), selected by `MPSOC_SYSTEM`
  (KR260 profile selects `mpsoc_demo`; `systems.sh` loads it).
* Yocto recipes stay in `meta-mpsoc` as thin wrappers driven by
  `MPSOC_MODULES_DIR` (set in `meta-mpsoc/conf/layer.conf`).
* Directory convention is used (no manifest yet); targets explicitly enable
  modules via `MPSOC_MODULES=my_module` in `mpsoc/ps/kr260/profile.sh`, with
  `mpsoc/ps/common/scripts/modules.sh` providing discovery/helper loading.
* Removed the obsolete tutorial docs; `my_module`/`test-my-module` are the
  canonical module/helper/CLI names, and docs/scripts/recipes reflect that.

### Tasks
* update When adding a new register: section in
/home/randy/projects/yocto_common/mpsoc/modules/my_module/README.md
with details on what to update in the DT overlay


### Question
* Is the current modules concept, which pairs sw + rtl at an rtl-module level,
extensible to a larter system with many rtl modules and test sw for each for unit test,
as well as a larger sw entity that integrates many modules?
* what is a recommended dir hierarch strategy for this?


---

## Extensibility: modules vs systems

### Question

* Is the current modules concept, which pairs SW + RTL at an RTL-module level,
  extensible to a larger system with many RTL modules and unit-test SW for each,
  as well as a larger SW entity that integrates many modules?
* What is a recommended directory hierarchy strategy for this?

### Answer

Yes—the concept scales up to the **unit level**: one module directory works well
for one reusable RTL block plus its unit SW/tests. A larger product needs a
second entity level: a **system** that composes many modules and owns the
integration SW. Putting the integration app inside one module breaks ownership
and module reuse.

Recommended hierarchy: `modules/` for units and `systems/` for integration.

```text
mpsoc/
  modules/                       # reusable HW + unit-SW products
    my_module/
      README.md
      my_module.dtso             # module DT fragment/metadata
      rtl/my_module.vhd
      sim/tb_my_module.vhd
      sim/run_ghdl.sh
      sw/
        my_module.py             # register map / library / driver helper
        test_my_module.py        # unit test (host/sim/target)
        my_module.cpp            # optional module demo
      scripts/                   # host helper commands
  systems/                       # integration products combining modules
    my_system/
      README.md
      system.conf                # enabled modules, addresses, package/test list
      rtl/                       # top-level wrappers/interconnect if any
      dt/                        # system overlay applying/combining module nodes
      sw/
        app/                     # integration app/service (uses module libs)
        tests/                   # system/integration tests
      scripts/
  pl/<board>/                    # board-specific Vivado scripts/build wiring
  ps/<board>/                    # board profile/conf/boot
  ps/common/                     # shared infra, webserver, Yocto layer
```

Rules that make this scale:

* **Module owns unit contract**: RTL, unit testbench, register map/helper
  library, unit test SW, module docs. Keep module SW small and importable—no
  large app or system-specific policy.
* **System owns composition**: which modules are included, address map, combined
  DT overlay, integration app/tests, and cross-module configuration.
* **Board owns physical build**: Vivado target scripts, Xilinx part/clocking,
  boot/profile config. Systems should be board-agnostic; board + system
  selection happens via profile/manifest.
* **Explicit composition manifests at system level** (`system.conf`/YAML)
  listing modules, overlays, SW packages, and tests. Convention is enough for
  modules; composition needs an explicit list once there are many.
* **Avoid deep nesting inside modules**; add a named subdir only for real
  multiplicity (e.g. `rtl/subblocks/`, `sw/kernel/`, `sw/lib/`), not per-file.
* **DT ownership**: module can own its node properties/register metadata, but
  base addresses are system/board-specific. Put final address assignment/overlay
  composition in `systems/<name>/dt/` (or generate from `system.conf`), rather
  than duplicating per-module overlays with hardcoded addresses.

Migration from today: keep `mpsoc/modules/my_module/` mostly as-is (optionally
introduce `sw/`), and add `mpsoc/systems/` when the first multi-module product
appears; move the large integrating C++/Python app and system tests into
`systems/<name>/sw/`.

### Feedback
* This seems similar to images/modules concept in ~/projects/axcelis
* Would images be a suitable name instead of systems?
### Feedback: is `images/` a suitable name instead of `systems/`?

* This seems similar to the `images/` + `modules/` concept in
  `~/projects/axcelis`.
* Would `images` be a suitable name instead of `systems`?

**Assessment:** the analogy is reasonable, but `images/` is less suitable in
this repo than `systems/`.

* In Axcelis, `images/` means "a complete FPGA/board implementation composed
  from `modules/`", and is board/revision-specific
  (`images/<design>/<pcb_rev>/...`).
* In this repo, "image" already means generated build artifacts: Yocto `.wic`
  images, kernel `Image`, boot images, and bitstream images. A source directory
  called `images/` would be confusing alongside `build_yocto_project`,
  `IMAGE_INSTALL`, and `MPSOC_IMAGE_NAME`.
* The proposed concept is broader than an FPGA image: it owns PL composition,
  DT overlay composition, and the integrating PS software/tests. `systems/`
  communicates that best.

**Recommendation:** keep `systems/` for this repo. If an alternative to
`systems` is desired, `designs/` or `products/` fit better than `images/`; keep
`images/` for Axcelis where "FPGA image project" is the established domain
term.

### Feedback
* ok let's use systems, and go with your approach

### Feedback: use `systems` and adopt the hierarchy

* Decision: use `systems/` (not `images/`) and implement the module/system
  hierarchy.
* Implemented:
  * `mpsoc/modules/my_module/` now holds `rtl/`, `sim/`, `sw/`, `scripts/`, and
    root `my_module.dtso`.
  * `mpsoc/systems/mpsoc_demo/` contains `system.conf`, `README.md`, and
    `sw/app/mpsoc-hello.cpp` (moved from `ps/common/apps`).
  * `mpsoc/ps/common/scripts/systems.sh` resolves/loads `system.conf`;
    `ps/kr260/profile.sh` selects `MPSOC_SYSTEM=mpsoc_demo`.
  * Yocto layer defines `MPSOC_SYSTEMS_DIR`; recipes point at system/module
    paths via those variables.

### Additional recommendations for unified PS + PL development

Beyond the directory layout, the biggest wins are making the PS/PL boundary a
shared contract instead of duplicated knowledge:

1. **Single source of truth for register/interface metadata.**
   Define each module's register map, offsets, access, compatible, UIO name, and
   reset defaults once (for example `module.yaml`/`register_map.yaml`). Generate
   or validate VHDL constants, DT overlay metadata, Python helpers, C++ constants,
   docs, and unit tests. This removes multi-place sync (`NUM_REGS`,
   `xlnx,num-regs`, `DEFAULT_REG_COUNT`, `kDefaultRegCount`, README tables).

2. **Separate module logical interface from system physical mapping.**
   Modules should describe logical registers/offsets/IRQs, not board base
   addresses or clock frequencies. Move `0x80020000`, node unit-address, and
   `FREQ_HZ 99999000` into system/board config or block-design wiring so a module
   can be reused on another board/system.

3. **Unified commands per product.**
   Add commands such as:
   * `module_test <module>` — GHDL sim + host Python/C++ tests + metadata
     consistency checks.
   * `system_build <system> <target>` — PL build, DT/Yocto generation,
     deploy.
   * `system_test <system> <target>` — on-board integration tests.
   Users should not need to know which step is PS vs PL; tooling can still
   invoke Vivado/Yocto underneath.

4. **Make `system.conf` drive more than module names.**
   Generate Yocto `IMAGE_INSTALL` fragments, DT overlay lists, PL module lists,
   and test lists from the system manifest rather than editing multiple files.
   Include module dependencies/version constraints in the manifest when modules
   start depending on each other.

5. **Contract tests across the boundary.**
   Use the same register metadata to drive the RTL GHDL testbench, Python/software
   simulated backend, and on-board UIO/devmem selftest. Add a lightweight host
   check that verifies DT overlay fields, VHDL constants, Python metadata, and
   C++ metadata agree.

6. **Generic shared runtime, module-owned adapters.**
   Keep the webserver, `mpsoc-hello`, and build scripts generic/parameterized.
   Have modules contribute descriptors (register map, kind, selftest hooks)
   instead of hardcoding `my_module` conditionals in shared apps.

7. **Ownership and documentation at product level.**
   One README per module/system, clear ownership (`CODEOWNERS` or owner field),
   and a consistent "what is a module vs system" glossary. Add a module/system
   validation command that checks naming, required files, no board-specific
   leakage, and no missing overlay/recipe references.

8. **Host-side CI checks.**
   Run shell syntax checks, Python unit tests, C++ compile checks, GHDL unit
   sims, metadata validation, and "no board names in `modules/`/`systems/`"
   checks without needing Vivado or a board. Reserve Vivado/Yocto runs for
   targeted build validation.

9. **Consistent test layering.**
   Unit tests (RTL sim + module SW tests), system tests (composed PL+PS
   behavior), and board tests (electrical/clock/boot checks). Keep these tiers
   named consistently so a failure points to the right layer.

**Highest-leverage next step:** module metadata/register-map source of truth plus
a `module_test` command; that directly enforces the unified ownership model
and prevents PS/PL drift.


### Implementation status: unified PS + PL recommendations

Implemented the recommendations above:

1. **Metadata source of truth**: added `mpsoc/modules/my_module/module.json`;
   `mpsoc/ps/common/scripts/module_meta.py` validates VHDL/Python/C++/DT
   agreement and renders the DT overlay from descriptor + board base/size.
   `my_module.py` now loads register metadata from `module.json`.
2. **Logical vs physical mapping**: module descriptor has no base address or
   clock; base/size come from board profile (`MPSOC_AXI_LITE_BASE/SIZE`) and
   clock from `MPSOC_PL_CLOCK_HZ`; `my_module.dtso` is generated and marked
   generated.
3. **Unified commands**: added `module_test`, `system_build`,
   `system_test`, `validate`, and `ci`.
4. **system.conf driven**: `mpsoc_demo/system.conf` now carries modules,
   version requirements, DT overlays, packages, test commands, and owner.
   `mpsoc-common.conf.in` renders `@MPSOC_SYSTEM_PACKAGES@` into
   `IMAGE_INSTALL`; device-tree bbappend iterates `MPSOC_SYSTEM_MODULES`.
5. **Contract tests**: module_meta validation cross-checks RTL, Python, C++,
   and DT overlay; CI runs it across modules/systems.
6. **Generic shared runtime**: added `ps/python/module_registry.py`; shared
   webserver selects the module descriptor/adapter dynamically; module Python
   adapter is metadata-driven.
7. **Ownership**: `owner` in `module.json` and `MPSOC_SYSTEM_OWNER` in
   `system.conf` (validated); one README per module/system; board-leakage check
   in `validate`.
8. **Host CI**: `ci` runs bash syntax, Python tests, GHDL module tests,
   C++ compile checks, metadata/system validation, and board-leakage checks.
9. **Test layers**: module unit tests via `module_test`; system tests
   via `system_test`; board checks remain `hello`/module/webserver
   commands; documented in `doc/modules.md`.

### Validation of the implementation

* `ci kr260` passes: bash syntax checks, 14 Python unit tests, module
  metadata validation + GHDL simulation + module SW test + C++ compile,
  system app compile, system composition validation, and board-leakage check.
* Rendered `mpsoc-common.conf.in` confirms `@MPSOC_SYSTEM_PACKAGES@` expands to
  `mpsoc-hello my-module mpsoc-webserver` from `system.conf`.

### Feedback: reusable Python/C++ per module for system-level use

**Question:** Would it make sense to add reusable Python/C++ to each module that
can be used at the system level in `mpsoc_demo`?

**Answer:** Yes—the right distinction is that each module should expose a
reusable library/API, while unit tests and demo CLIs stay separate. Systems like
`mpsoc_demo` should import/link module libraries rather than re-implement
discovery, mapping, and register access.

Suggested module SW layout:

```text
mpsoc/modules/my_module/
  module.json                 # metadata source of truth
  sw/
    python/
      my_module.py            # reusable Python library/API
    cpp/
      include/my_module.hpp   # reusable C++ API + constants
      my_module.cpp           # library implementation (DT/UIO/mmap helpers)
    tests/
      test_my_module.py       # unit tests
    apps/
      my_module.cpp           # thin module demo/CLI
```

Systems compose those libraries:

```text
mpsoc/systems/mpsoc_demo/
  sw/app/mpsoc-hello.cpp      # includes my_module.hpp, uses module API
```

Rules:

* **Modules export APIs, not full system apps.** A module may provide Python
  and/or C++ libraries depending on its needs.
* **Unit tests live with the module** and test the library + RTL contract.
* **Demo apps are thin examples** using the module API; they should not contain
  the only copy of reusable logic.
* **System apps depend on module libraries**: C++ via header/static lib installed
  in sysroot (or compiled from module sources through recipe dependency), Python
  via import from `/usr/lib/mpsoc-python`.
* **Metadata drives both**: generate or validate C++ constants/register maps
  from `module.json` (as Python already does), so apps and tests share one
  descriptor.
* **Avoid forcing C++**: a pure register/control module may only need a Python
  library; another may export C++ for performance or kernel-side helpers. The
  module descriptor declares/provides what exists.

At the time of this feedback, `my_module` C++ mixed reusable logic with CLI
handling. This has since been split into a reusable library plus a thin demo app
(see the implementation status below), and
`systems/mpsoc_demo/sw/app/mpsoc-hello.cpp` now uses that library.


### Implementation status: reusable module C++/Python libraries

Implemented the recommended library split:

* Module SW layout:
  * `sw/python/my_module.py` — reusable Python library (metadata-driven).
  * `sw/cpp/include/my_module.hpp` + `sw/cpp/my_module.cpp` — reusable C++
    library (DT discovery, UIO/devmem mapping, register access, selftest).
  * `sw/tests/test_my_module.py` — module unit/CLI test.
  * `sw/apps/my_module.cpp` — thin module demo app using the library.
* `systems/mpsoc_demo/sw/app/mpsoc-hello.cpp` now includes `my_module.hpp` and
  reuses the module library instead of duplicating register/UIO code.
* Yocto recipes (`my-module`, `mpsoc-hello`, `mpsoc-webserver`) updated for the
  new paths; `module_meta.py` validates required module files, C++ library
  constants, and system app use of the module header.
* `module_test` compiles the module library and thin app; `ci`
  compiles system apps against module libraries.
* Docs updated (`modules/my_module/README.md`, `doc/modules.md`,
  `doc/architecture.md`, `doc/apps_webserver.md`, `doc/repository_layout.md`).
* Validated with `ci kr260` (all checks pass).

### Overview
* in doc/build.md
add back at the top, the simple setupProj.sh, and single mpmc_build_all command
* updates scripts so that mpmc_build_all builds all steps from end to end, putting files in tftp dir at end


### Overview
* Refactor build commands in this hierarchy
  * build_all
    * build_pl
    * build_ps
* mpmc_build_pl and mpmc_build_ps should be runnable standalone
* figure out where to put all existing mpmc_ commands with respect to these, and remove the mpmc_ prefix



### Overview 12/24/2026 17:34
* got error running
source ~/setupProj_yocto_common
build_all kr260
* here is the error
[randy@ yocto_common](15-verify-tutorial)$ build_all kr260 
>>> Enabling Xilinx tools: /opt/Xilinx/Vivado/2024.2/settings64.sh
>>> Building PL for AMD/Xilinx Kria KR260 Robotics Starter Kit...
    Scripts: /home/randy/projects/yocto_common/mpsoc/pl/kr260/scripts
    XSA output: /home/randy/projects/yocto_common/mpsoc/pl/kr260/scripts/design_1_wrapper.xsa
Thu Dec 24 05:18:32 PM EST 2026
                 build_targets : Running Synthesis and PAR...

real  12m53.119s
user  24m35.543s
sys 1m11.199s
>>> PL build complete: /home/randy/projects/yocto_common/mpsoc/pl/kr260/scripts/design_1_wrapper.xsa
>>> Checking Ubuntu host dependencies for Yocto/Vivado builds...
>>> Host dependencies already installed.
>>> Initializing and syncing Yocto manifest for kr260...
Thu Dec 24 05:31:26 PM EST 2026
ERROR: Target 'sync' not found (missing /home/randy/projects/yocto_common/mpsoc/ps/sync/profile.sh).

real  0m0.001s
user  0m0.001s
sys 0m0.000s
ERROR: repo init/sync failed.
[randy@ yocto_common](15-verify-tutorial)$ 
### Tasks
* run build_all and get it to finish without errors

### Update
* update
/home/randy/projects/yocto_common/doc/test.md
to include how to run unit tests for all module apps
### Summary

* Fixed `build_all kr260` end-to-end:
  * Avoided the `repo` shell function shadowing the external `repo` binary
    (`command repo`, `type -P repo`).
  * Cleared stale XSCT app/platform workspaces before `pmu-firmware` and
    `fsbl-firmware` configure so a changed PL XSA applies cleanly.
* Added `doc/test.md` and linked it from `README.md`, including host-side CI,
  module unit tests for all modules/apps, build checks, and board tests.
* Network boot decision:
  * One-time card setup: `boot kr260 netboot /dev/sdX` (TFTP kernel/DTB/bitstream
    + NFS root), with `MPSOC_HOST_TFTP_IP=192.168.1.219` (previously published
    scripts used `192.168.0.100`).
  * Refresh the NFS export (`nfs kr260` or `deploy_buildartifacts`) after rootfs changes.
  * After that, normal rebuilds only publish updated TFTP/NFS artifacts; no
    further SD/QSPI updates are needed unless FSBL/PMUFW/U-Boot or XSA PS config
    changes. QSPI boot firmware and the card's network `boot.scr` remain the
    fixed bootstrap.
* Hostname: image uses `kr260` (set via `MPSOC_HOSTNAME`) with `avahi-daemon` enabled, so
  `kr260.local` should resolve via mDNS; repo helpers default to it.

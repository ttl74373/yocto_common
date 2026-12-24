### Overview
* we now have a working tutorial on adding a new module called my_module
* however now we would like to add all of its sources to git (already done)
and create a description doc for it in
/home/randy/projects/yocto_common/mpsoc/pl/modules/my_module/README.md
using info from
/home/randy/projects/yocto_common/doc/tutorials/creating_pl_ps_module_app.md
to describe all of the relevant portions to creating the module
* rather than being a tutorial, this will serve as an example module
that is well enough explained, that someone can modify it to add something,
including the pl and ps, and a way to test it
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
    example_vhdl_module/
      README.md                  # single module overview (PL + PS + test flow)
      pl/
        src/example_vhdl_module.vhd
        dts/example_vhdl_module.dtso
        sim/tb_example_vhdl_module.vhd
        sim/run_ghdl.sh
        sim/README.md
      ps/
        app/example_vhdl_module.py
        test_example_vhdl_module.py
        recipes/example-vhdl-module_1.0.bb
    my_module/
      README.md
      pl/
        src/my_module.vhd
        dts/my_module.dtso
        sim/tb_my_module.vhd
        sim/run_ghdl.sh
        sim/README.md
      ps/
        app/my_module.cpp
        recipes/my-module_1.0.bb
        scripts/my_module.sh        # host helper / mpsoc command
        python/example_vhdl_module.py
        webserver/                  # module-specific GUI/API pieces if separated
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
* Tooling should discover modules by convention (`mpsoc/modules/<name>/pl`,
  `.../ps`) rather than hardcoding `pl/modules/...` and `ps/common/apps/...`.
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
  * Bash: `mpsoc_module_dir <name>`, `mpsoc_module_pl_dir`, `mpsoc_module_ps_dir`
    in `ps/common/scripts/common.sh` (or a new `modules.sh`).
  * Tcl: `pl_modules_dir` pointing at `mpsoc/modules`, with module PL paths
    derived from `<name>/pl`.
  * BitBake: `MPSOC_MODULES_DIR` plus per-module `FILESEXTRAPATHS`/recipe paths
    relative to the module directory, or a generated staging directory populated
    by the build scripts.

#### Phase 2 - Create unified tree and migrate existing modules

* Create `mpsoc/modules/` (initially empty or with git moves).
* Migrate `example_vhdl_module`:
  * `mpsoc/pl/modules/example_vhdl_module/{src,dts,sim}` ->
    `mpsoc/modules/example_vhdl_module/pl/{src,dts,sim}`.
  * Move its PS-side helper/test/recipe references into
    `mpsoc/modules/example_vhdl_module/ps/` where they are module-owned; leave
    shared webserver/app files under `ps/common` if still shared, and link or
    hook them from the module.
  * Move or write its single `README.md` at the module root.
* Migrate `my_module` the same way:
  * PL `src/`, `dts/`, `sim/` -> `mpsoc/modules/my_module/pl/...`.
  * `ps/common/apps/my_module/my_module.cpp` ->
    `mpsoc/modules/my_module/ps/app/my_module.cpp`.
  * `ps/common/meta-mpsoc/recipes-apps/my_module/my-module_1.0.bb` ->
    `mpsoc/modules/my_module/ps/recipes/my-module_1.0.bb` (or keep the layer
    recipe as a thin stub pointing at the unified module path; pick one and
    document it).
  * `ps/common/scripts/my_module.sh` -> `mpsoc/modules/my_module/ps/scripts/`
    with a loader in `setupProj.sh` or a module registry.
  * Move its root `README.md` to `mpsoc/modules/my_module/README.md` and update
    all paths inside it.
* Remove the old `mpsoc/pl/modules/` tree once no path references remain, or
  leave a compatibility symlink for one release if needed.

#### Phase 3 - Update build/tooling wiring

* `mpsoc/pl/kr260/scripts/syn_par.tcl` (and any other board Tcl):
  * Set `pl_modules_dir` to `mpsoc/modules` (or a resolved `MPSOC_MODULES_DIR`).
  * Point RTL at `$pl_modules_dir/<module>/pl/src/<module>.vhd`.
  * Prefer reading the module name from board config/profile where reasonable;
    at minimum keep a single clearly named module variable instead of scattered
    paths.
* `mpsoc/ps/common/scripts/`:
  * Update `yocto.sh`/`pl.sh`/`deploy.sh`/`qspi.sh` for new paths
    (`ps/common` references that move; module app/script discovery).
  * In `mpsoc/ps/common/scripts/qspi.sh` update any `example_vhdl_module` DT
    expectations if generated/checked paths change.
  * Add a registry/loader for module host helpers (replace hardcoded
    `my_module.sh` sourcing in `setupProj.sh` if modules become discoverable).
  * Update `ps/common/scripts/main.sh` help/compat wrappers as needed.
* Yocto layer:
  * `recipes-bsp/device-tree/device-tree.bbappend`: update
    `FILESEXTRAPATHS`/overlay search from `pl/modules/<name>/dts` to
    `modules/<name>/pl/dts`; consider supporting multiple module overlays via a
    module list instead of editing bbappend per module.
  * Module recipes: adjust `FILESEXTRAPATHS` and `SRC_URI` to the unified paths
    (for example `${THISDIR}/.../modules/my_module/ps/app`), or stage app
    sources into `WORKDIR` via a common helper.
  * Keep shared recipes (`mpsoc-uio`, `mpsoc-dma`, `mpsoc-webserver`,
    `mpsoc-hello`, `mpsoc-bitstream`, `external-hdf`, `u-boot`) under
    `ps/common/meta-mpsoc` unless a file is truly module-owned.
  * Update `ps/common/conf/mpsoc-common.conf.in` only for shared packages; move
    module-specific packages to a documented per-board/module selection step.
* Python/webserver:
  * Decide whether `example_vhdl_module.py` and webserver hooks remain shared
    common code parameterized by module name/register map, or move to module
    `ps/` and get imported/registered by the webserver. Avoid breaking the
    existing `test-example-vhdl-module` command; preserve aliases until phase 5.
* Board profiles:
  * Keep `ps/<board>/profile.sh` as-is except any module path/name variables.
  * Verify no board-specific paths leak into module directories.

#### Phase 4 - Documentation and examples

* Update `doc/repository_layout.md` and `doc/architecture.md` with the unified
  layout and the module contract.
* Update `doc/tutorials/creating_pl_ps_module_app.md` to teach adding a module
  in `mpsoc/modules/<name>/{pl,ps}` with a single root README, including:
  * copying `example_vhdl_module` into `modules/`,
  * adding PL RTL/DT/sim under `pl/`,
  * adding PS app/recipe/script under `ps/`,
  * registering the module with the build/tooling,
  * test sequence (GHDL, host Python/C++ compile, PL build, Yocto build, boot,
    host helper, webserver).
* Update `mpsoc/modules/my_module/README.md` paths and the "modifying this
  example" checklist; update any docs under `doc/` that reference
  `mpsoc/pl/modules/` or `mpsoc/ps/common/apps/my_module`.
* Update `doc/build.md`, `setup.md`, `modules.md` (currently empty), and
  `more_documentation.md` where paths/examples change.

#### Phase 5 - Compatibility cleanup and validation

* Remove temporary compatibility symlinks/aliases after all scripts, recipes,
  tutorials, and READMEs use `mpsoc/modules/<name>/...`.
* Search for stale references:
  * `grep -R "pl/modules" .`
  * `grep -R "apps/my_module\|apps/example_vhdl_module" .`
  * `grep -R "ps/common/meta-mpsoc/recipes-apps/my_module" .`
  * `grep -R "pl_modules_dir" .`
* Verification checklist (host, no board required first):
  * `bash -n setupProj.sh mpsoc/ps/common/scripts/*.sh`
  * `python3 -m unittest discover -s mpsoc/ps/python/tests -v`
  * `python3 mpsoc/modules/my_module/ps/.../test_...py --simulate` (path per final
    layout)
  * GHDL: `(cd mpsoc/modules/my_module/pl/sim && ./run_ghdl.sh)`
  * Compile C++ app from its new module path with
    `g++ -std=c++17 -O2 -Wall -Wextra ...`.
  * `source setupProj.sh && mpsoc_status kr260`
  * `mpsoc_pl kr260` (or dry-run/inspect Tcl resolves new RTL path)
  * `mpsoc_configure kr260 && mpsoc_yocto_build kr260`
  * Verify the device-tree bbappend finds the module overlay and the image
    includes module packages.
* On-board validation:
  * boot updated image/DTB/bitstream,
  * `mpsoc_my_module kr260 --load 0x1000 --iterations 5`,
  * `mpsoc_hello kr260`,
  * `mpsoc_webserver_test kr260` / `mpsoc_webserver kr260 --open`.

### Risks / notes

* BitBake recipe/layer paths are sensitive to `THISDIR` depth; changing module
  placement requires updating every `FILESEXTRAPATHS` and `SRC_URI` carefully.
* `syn_par.tcl` currently hardcodes module RTL paths and a module reference
  (`my_module`) while keeping the instance name `example_vhdl_module_0`; keep
  instance/address wiring stable during migration to avoid breaking the
  block design and DT node expectations.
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
* Board profiles are sourced by `mpsoc_select_target`; moving them needs extra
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
sources to live in `modules/<name>/ps/`.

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
* Boilerplate for simple modules like `example_vhdl_module`.
* Tooling must implement and parse the manifest in Bash, Tcl, Python, and
  BitBake (or generate intermediates), adding complexity.
* Two sources of truth if filenames also follow convention.

**Pros (pure convention):**
* Zero boilerplate; copying a module directory is enough.
* Simple to understand and teach: fixed names (`pl/src`, `pl/dts`, `pl/sim`,
  `ps/app`, `ps/recipes`, `ps/scripts`).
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
example `MPSOC_MODULES="example_vhdl_module my_module"` in the target profile
and a common resolver that maps module name to paths, recipes, overlays, and
host scripts).

### 5. What is a compatibility period?

A compatibility period is a transitional window during a migration where both
the old and new layouts/interfaces remain supported at the same time.

* Old paths/commands (`mpsoc/pl/modules/<name>`, `mpsoc_ps/common/apps/<name>`,
  existing `mpsoc_<name>` commands, old doc paths) continue to work, usually via
  symlinks, path-resolver fallbacks in scripts, and alias commands.
* New paths (`mpsoc/modules/<name>/{pl,ps}`) are introduced and become the
  documented default.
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
* Also get rid of the tutorial .md, and example_vhdl_module,
since it's been functionally and philosophically replaced by my_module
---

## Implementation status

Implemented per the recommendations above:

* Boards stay split under `mpsoc/pl/<board>` and `mpsoc/ps/<board>`.
* Modules moved to unified `mpsoc/modules/<module>/{pl,ps}` layout; `my_module`
  is the sole reference module.
* Yocto recipes stay in `meta-mpsoc` as thin wrappers driven by
  `MPSOC_MODULES_DIR` (set in `meta-mpsoc/conf/layer.conf`).
* Directory convention is used (no manifest yet); targets explicitly enable
  modules via `MPSOC_MODULES=my_module` in `mpsoc/ps/kr260/profile.sh`, with
  `mpsoc/ps/common/scripts/modules.sh` providing discovery/helper loading.
* Removed `doc/tutorials/` (including `creating_pl_ps_module_app.md`) and
  `mpsoc/pl/modules/example_vhdl_module`; renamed the Python helper/test and
  CLI wrapper from `example_vhdl_module` to `my_module`/`test-my-module` and
  updated docs/scripts/recipes accordingly.

### Overview
* md docs in
/home/randy/projects/yocto_common/doc
have lots of useful information
* particularly useful are the script.md becuase they show all commands at a glance
and make it easy to see where to start
* also like the build.md, with its example code change, however that probably belongs
somewhere else
* the content is good but it is too disjoint, with too many md docs, and some extraneous
info that isn't clear who it's helping 
* we want to clean this up and make it look more smooth in appearance
* want to keep the top level README with links structure
### Tasks
* in the docs dir create 3 subdirs
each with a candidate approachs to restructuring the md docs




### Tasks
* in root README 
  * get rid of these docs and links
    * targets
    * apps
    * setup.md
    * userful_overrides.md
    * pxeboot_plan
    * more_documentation
    * modules.md
    * architecture.md

  * move script.md to commands.md
  * move hwtest.md to tests.md



### Tasks
* review
doc/commands.md
* update layering to be more consistent with concern and intent
for example
build_pl <target> -> main.sh:mpsoc_build_pl_run -> pl.sh:mpsoc_pl_build — build PL and emit XSA
pl.sh is in the ps directory which doesn't make immediate sense

### Implementation status

* Cleaned root `README.md` links to the retained docs; removed the obsolete
  docs (`targets`, `apps`, `setup`, `useful_overrides`, `pxeboot_plan`,
  `more_documentation`, `modules`, `architecture`) and fixed references.
* Renamed `doc/scripts.md` to `doc/commands.md` and `doc/hwtest.md` to
  `doc/tests.md`.
* Removed the exploratory `doc/restructure-proposal-*` candidate directories.
* Moved the PL build launcher from
  `mpsoc/ps/common/scripts/pl.sh` to `mpsoc/pl/common/scripts/pl.sh`, updated
  `setupProj.sh` to source it from there, and updated
  `doc/commands.md`/`doc/repository_layout.md`/`mpsoc/pl/common/README.md`.
* Made script-path layering explicit in `doc/commands.md` (paths relative to
  `mpsoc/`), including the PS/host helper scripts and PL launcher paths.
* Verified `source setupProj.sh` and `ci kr260` still pass.

### Overview
* there are layers of indirection such as with this command
build_pl <target> -> main.sh:mpsoc_build_pl_run -> pl.sh:mpsoc_pl_build — build PL and emit XSA
that don't have an obvious benefit to haveing that layering
  * it makes things more complex to have more layers
  * if there is only ever one use case for a given layering it may be more maintenance and cognitive loading than is worthwhile
  * it makes the commands.md doc look more intimidating, rather than welcoming which part of its intent
### Tasks
* analyzer pros and cons of keeping each of these and append to 
/home/randy/projects/yocto_common/doc/spec_26.md

### Analysis: command layering / indirection

The current command pattern has up to four layers:

1. Public command wrapper in `ps/common/scripts/main.sh` (e.g. `build_pl`).
2. Internal dispatch/orchestration function in `main.sh`
   (e.g. `mpsoc_build_pl_run`).
3. Concern implementation in a feature script
   (e.g. `pl/common/scripts/pl.sh:mpsoc_pl_build`).
4. External tool boundary (e.g. `build_targets.tcl` -> `syn_par.tcl` ->
   Vivado, or `source setupsdk` -> `bitbake` -> deploy).

Not every command has every layer. Many public commands are one-line aliases
directly to a `mpsoc_*` implementation function (e.g. `sd` ->
`sdcard.sh:mpsoc_sd_flash`, `ci` -> `quality.sh:mpsoc_ci_run`). A few have the
extra `mpsoc_*_run` middle layer (`build_pl`, `build_ps`, `build_all`, plus
`image_build`/`image_test` in `quality.sh`).

#### Layer 1: public command wrapper in `main.sh`

Examples: `build_pl`, `build_ps`, `ci`, `sd`, `hello`, `my_module`.

Pros:

- Stable, documented, memorable CLI names; avoids making every interactive
  command `mpsoc_*`.
- Keeps bash completion, `help`, and the command inventory in one place.
- Lets implementation function names/files change without breaking the user
  interface.
- Supports aliases and special cases (e.g. `kr260_provision` and
  `qspi_recover` both map to `mpsoc_stage_qspi_recovery`; `my_module` adds
  target selection and module-helper availability checks).

Cons:

- For simple one-to-one commands the wrapper body is pure forwarding
  boilerplate (`foo() { mpsoc_bar "$@"; }`).
- It creates a second name to maintain for every command and must stay in sync
  with `help`, completion lists, and `doc/commands.md`.
- In `doc/commands.md` it adds a visible hop for every command even when the
  implementation is in the same shell environment.

Assessment: keep the facade. It is the narrowest layer, its cost is a few lines
per command, and it centralizes discoverability/completion. It becomes
wasteful only if the wrapper code itself grows or if names drift from the
documented surface.

#### Layer 2: internal `mpsoc_*_run` / orchestration in `main.sh`

Examples: `mpsoc_build_all_run`, `mpsoc_build_ps_run`, `mpsoc_build_pl_run`,
plus `mpsoc_image_build_run` / `mpsoc_image_test_run` in `quality.sh`.

Pros:

- Gives multi-step workflows a composition point
  (`mpsoc_build_all_run` calls PL build then PS build;
  `mpsoc_build_ps_run` calls install, repo sync, configure, bitbake, bootbin,
  deploy).
- Allows internal callers to reuse orchestration without going through the
  public command name (`quality.sh:mpsoc_image_build_run` calls
  `mpsoc_build_all_run`; `mpsoc_build_all_run` calls `mpsoc_pl_build` and
  `mpsoc_build_ps_run`).
- Keeps argument handling/target validation/logging out of the thin command
  facade.

Cons:

- `mpsoc_build_pl_run` is a single-use pass-through: it selects the target and
  calls `mpsoc_pl_build`, which then selects the target again. That is one extra
  layer plus duplicate target loading with no added behavior.
- `mpsoc_build_ps_run` calls the public wrapper functions
  (`install_host_deps`, `sync_yocto_repo`, ...), so target loading can happen
  repeatedly through the chain; it also mixes orchestration with the public
  command layer.
- The `_run` naming is only used on some commands, making the hierarchy look
  deeper/less predictable than it is (`build_pl` has 3 hops, `install_host_deps`
  has 2, `hello` has 2, `ci` has 2).

Assessment: keep an orchestration function where a command truly composes
multiple steps (`mpsoc_build_all_run`, `mpsoc_build_ps_run`,
`mpsoc_image_build_run`). Collapse or remove the pass-through middle layer for
single-step commands such as `mpsoc_build_pl_run` (have `build_pl` call
`mpsoc_pl_build` directly), and avoid unnecessary repeated target selection if
the backend already selects it.

#### Layer 3: concern implementation `mpsoc_*` in feature scripts

Examples: `pl/common/scripts/pl.sh:mpsoc_pl_build`,
`ps/common/scripts/yocto.sh:mpsoc_build_image`,
`ps/common/scripts/quality.sh:mpsoc_ci_run`.

Pros:

- Keeps code organized by concern (`pl` vs `yocto` vs `deploy` vs `quality`)
  and namespaced so helper names do not collide in the interactive shell.
- Many functions are genuinely reused internally, where the layer is clearly
  valuable: `mpsoc_select_target` (called across scripts),
  `mpsoc_make_boot_scr`/`mpsoc_extract_bitstream` (shared deploy/qspi helpers),
  `mpsoc_build_bootbin` (called by public `build_bootbin` and `qspi`),
  `mpsoc_netboot_publish` (called by yocto build, deploy, boot),
  `mpsoc_build_boot_scr`, `mpsoc_module_test_run`/`mpsoc_validate_run` (used by
  public commands and `ci`).
- Backend functions can be overridden or called directly for debugging.

Cons:

- Several backend functions are single-use wrappers around a small fixed command
  sequence (`mpsoc_install_dependencies`, `mpsoc_repo_init_sync`,
  `mpsoc_configure_yocto`, `mpsoc_build_image`, `mpsoc_deploy_tftp`,
  `mpsoc_serial_console`, `mpsoc_webserver_test_run`, etc.). For those, the
  function boundary adds naming/maintenance overhead without reuse.
- Many duplicates in behavior (target selection, logging, input validation)
  accumulate because every layer is allowed to call `mpsoc_select_target`.
- The doc hierarchy becomes long because it documents every function hop and
  substitutes, making simple workflows feel heavier than they are.

Assessment: keep the file-level concern split and keep genuinely shared
helpers, but do not treat every implementation as a mandatory extra layer for
single-use commands. A small number of direct public-to-implementation aliases
is healthy; only multi-step/reused logic needs named intermediate functions.

#### Layer 4: external tool boundary (`build_targets.tcl`, `syn_par.tcl`, `setupsdk`, `bitbake`)

Pros:

- Isolates tool-specific details (`vivado -mode batch -source`, `tclsh`,
  `source ./setupsdk`, `bitbake`) from the shell command layer.
- Target wrapper scripts (`build_targets.tcl`, target `syn_par.tcl`,
  `block_diagram.tcl`) are target-specific and can be invoked standalone; this
  is the natural place for board/Vivado variation.
- External scripts are readable/regenerable artifacts (e.g. Vivado-generated
  top).

Cons:

- Each extra wrapper file is another hop to open when debugging.
- `build.sh` is a convenience wrapper over `build_targets.tcl` that is only
  useful when invoking the target build directly rather than through
  `build_pl`; `build_targets.tcl` then calls `syn_par.tcl`.
- For a single target this can look redundant until another target or direct
  script invocation is needed.

Assessment: keep this boundary. It is not the same kind of indirection as
shell function aliasing: it separates generated/board-specific tool scripts from
the portable command driver, and each target needs its own wrapper files.

#### Summary / candidates for simplification

- High-value layers to keep: public facade (`main.sh`), concern-grouped
  implementation scripts, external tool boundary.
- High-value intermediate orchestrators to keep: `mpsoc_build_all_run`,
  `mpsoc_build_ps_run`, `mpsoc_image_build_run` (multi-step composition).
- Low-value pass-throughs to consider collapsing:
  - `build_pl` -> `mpsoc_build_pl_run` -> `mpsoc_pl_build`: call
    `mpsoc_pl_build` directly from `build_pl` (and let `mpsoc_pl_build` perform
    target selection once).
  - One-off `mpsoc_*_run` wrappers with a single caller and no extra logic.
  - Duplicate `mpsoc_select_target` calls along a single command path.
- Keep public wrappers thin, but avoid documenting three different function
  names for one simple action; collapse public/implementation naming where
  there is no reuse or override requirement.


### Implementation status: collapsing command layering

* Removed `mpsoc_build_pl_run`; `build_pl` now calls `mpsoc_pl_build` directly.
* Moved `boot_scr` body to `deploy.sh` (removed `mpsoc_build_boot_scr` from
  `main.sh`).
* Collapsed single-use public/implementation names into the public function in
  the concern script (removed the `main.sh` forwarding wrappers):
  `netboot`, `pxe_server`, `boot_scr`, `boot`, `boot_status`, `sd`, `qspi`,
  `nfs`, `serial`, `board`, `hello`, `webserver`, `webserver_restart`,
  `webserver_test`, `ci`, and `image_test`.
* Kept multi-step orchestrators (`mpsoc_build_all_run`,
  `mpsoc_build_ps_run`, `mpsoc_image_build_run`) and implementations that are
  reused internally (`module_test`, `validate`, build primitives, etc.).
* Added an idempotent check in `mpsoc_select_target` so a target already loaded
  later in the same command path is not reloaded repeatedly.
* Updated `doc/commands.md` to show the collapsed dispatch paths.
* Verified `source setupProj.sh`, command availability, `boot_status kr260`,
  `boot_scr`, `validate kr260`, and `ci kr260`.


### Tasks
* get rid of all Hardware / board helpers in command.md and their associated scripts


* move build command descriptions from build.md, into command.md, and also add descriptions for all others in that file
* move build use cases from commands.md to build.md, and combine the c++ use case with the test to add helloworld


* there is a warning when building fresh
WARNING: XSCT has been deprecated. It will still be available for several releases. In the future, it's recommended to start new projects with SDT workflow.
* fix
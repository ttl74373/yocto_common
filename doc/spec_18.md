### Overview
* now that we have a solid build_all flow, want to simplify and clean up
### Tasks
* in 
/home/randy/projects/yocto_common/doc/build.md
illusgrate a text build command hierarchy with build_all at the top
* prepend all commands in the hierarchy with build_ so that they are consistent with one another
* update
/home/randy/projects/yocto_common/doc/test.md
with sim and hardware sections
* in sim list ghdl steps and expected result
* in hardware list all supported apps that can be run at linux prompt
* group them into system module and xilinx (e.g. for dma loopback)
* add webserver setction to test.md, with (instructions to paste url into browser)
and render
/home/randy/projects/yocto_common/doc/webserver.png

* Update
/home/randy/projects/yocto_common/doc/build.md
with build_ commands necessary to quickly iterate on changing e.g. my_module.cpp, loading into hw, and testing result

* there are 2 sources, why are both needed
/home/randy/projects/yocto_common/mpsoc/modules/my_module/sw/apps/my_module.cpp
/home/randy/projects/yocto_common/mpsoc/modules/my_module/sw/cpp/my_module.cpp

### Overview
* now that we've demonstrated we can change c++, build and update tftp, reboot target, and run my_module is just a few minutes
let'd add this sequence to the steps in build.md to change/build/test

### Overview
* Now that everything is working, let's clean it up.
* We have a hierarchy of build commands which we are very happy with upper layers of
  * build_all
  * build_pl
  * build_ps
  * build_yocto_image
* Let's do a critical review of the hierarchy with the following in mind
  * want to have build_ for all steps by the user
  * want to wrap yocto build steps to abstract them into "pushbutton" operation like we have now
  * however we also want the user to be able to get an understanding of the yocto build process
  including bitback layers, etc
### Tasks
* Review current build command hierarchy
* Update build.md hierarchy with brief descriptions of what each build command does under the hood
* Recommend any updates to clean up this hierarchy and append plan to 
/home/randy/projects/yocto_common/doc/spec_18.md


### Build hierarchy review and cleanup plan

#### Current hierarchy review

* Upper layers are clean and pushbutton-oriented:
  * `build_all [target]` -> `build_pl` + `build_ps`
  * `build_pl [target]` -> Vivado/Tcl PL build -> XSA
  * `build_ps [target]` -> deps -> repo -> configure + Yocto image -> BOOT.bin
    -> deploy
  * `build_yocto_image [target]` -> incremental `bitbake <image>` plus
    TFTP/NFS publication
* Standalone wrappers exist for every build step:
  `install_host_deps`, `sync_yocto_repo`, `configure_yocto_build`, `build_yocto_image`,
  `build_bootbin`, `publish_boot_artifacts`.
* The hierarchy is consistent with `build_` prefixes, but the implementation
  and docs have a few gaps:
  * `build_ps` calls internal `mpsoc_*` functions instead of the public
    `build_*` wrappers, so adding a wrapper does not automatically change
    `build_ps`.
  * `configure_yocto_build` and `build_yocto_image` are separate steps;
    `build_yocto_image` assumes configuration already happened.
  * `build_ps` publishes once inside `build_yocto_image` (TFTP + NFS refresh) and
    again at the end with `MPSOC_NFS_AUTO_REFRESH=0` after building `BOOT.bin`;
    this is needed to publish the new `boot.bin`, but the double publish
    should be made explicit and streamlined.
  * Yocto internals (`setupsdk`, `bitbake-layers`, `bitbake -e`, recipe
    targets) are hidden from the user; there are no `build_`-prefixed
    inspection/entry-point commands for understanding the layers.
  * Stale messages/docs exist (for example `repo ... Run 'deps' first` and
    `architecture.md` saying "canonical unprefixed top-level commands").
  * `configure_yocto_build` currently requires the XSA file to exist
    (`mpsoc_require_xsa`) even though it only renders `MPSOC_XSA_PATH` into
    `conf/mpsoc-local.conf`; the XSA requirement belongs at Yocto/bitbake time.

#### Recommended cleanup plan

1. **Single source of truth for the hierarchy**
   * Refactor `build_ps` to call the public `install_host_deps`, `sync_yocto_repo`,
     `configure_yocto_build`, `build_yocto_image`, `build_bootbin`, and
     `publish_boot_artifacts` wrappers (with a publish-only or
     `MPSOC_NFS_AUTO_REFRESH=0` variant as needed), so the command tree in
     `doc/build.md` exactly matches runtime behavior.
   * Keep `build_all`, `build_pl`, `build_ps`, and `build_yocto_image` as the
     pushbutton commands; document that `configure_yocto_build` must run before
     `build_yocto_image`.
   * Add a guard in `build_yocto_image` that detects missing
     `conf/mpsoc-local.conf`/`meta-mpsoc` configuration and tells the user to
     run `configure_yocto_build` (or auto-runs configure only when necessary).

2. **Expose the Yocto process without breaking pushbutton usage**
   * Add `build_`-prefixed introspection/entry-point commands:
     * `build_yocto_shell [target] [command...]` — source `setupsdk` and open a
       shell or run an arbitrary command in the Yocto environment.
     * `build_yocto_layers [target]` — run `bitbake-layers show-layers` and
       show the `MPSOC_*`/`meta-mpsoc` layer membership.
     * `build_yocto_recipes [target] [pattern]` — run
       `bitbake-layers show-recipes` filtered by pattern.
     * Optional `build_yocto_env [target]` — print the exported Yocto
       environment/paths (`MPSOC_YOCTO_DIR`, `setupsdk`, build dirs).
   * Document the exact equivalent manual commands in `doc/build.md`
     (`source setupsdk`, `bitbake-layers show-layers`,
     `bitbake <image>`, `bitbake xilinx-bootbin`) so users can step out of the
     wrappers when learning/debugging.

3. **Clarify publish/build boundary**
   * Keep automatic TFTP/NFS publication in `build_yocto_image` (no prompts;
     always wanted after a build).
   * Make `publish_boot_artifacts` a pure publish action and avoid refreshing the NFS
     root twice in `build_ps`; either publish all artifacts once after
     `build_bootbin`, or publish TFTP without NFS refresh at image time and
     refresh once at the end.
   * Document when a reboot is needed: SW-only changes refresh the live NFS
     root; PL/XSA changes require `build_pl` + reboot; QSPI/U-Boot changes
     require `build_bootbin` + `qspi`.

4. **Clean up names, help, and messages**
   * Fix stale command references such as `Run 'deps' first` ->
     `install_host_deps` and `architecture.md` "unprefixed" wording.
   * Update `help()` to show the same hierarchy as `doc/build.md`, including
     each command's one-line "under the hood" behavior and the
     `configure_yocto_build`/`build_yocto_image` distinction.
   * Add bash completion for the documented `build_*` commands (not only
     `build_all`) and a small validation check that every documented build
     command exists.

5. **Validation**
   * Run `bash -n` + `ci kr260`.
   * Test `build_yocto_image` on an already-configured tree (fast incremental
     path) and on a fresh tree (guard/message or configure path).
   * Test `build_pl`, `build_bootbin`, `publish_boot_artifacts`, and
     `build_all` in the standalone combinations listed in `doc/build.md`.

### Feedback
* let's do all of that


### Build hierarchy cleanup implementation status

Implemented:

* `mpsoc_build_ps_run` now calls the public `install_host_deps`, `sync_yocto_repo`,
  `configure_yocto_build`, `build_yocto_image`, `build_bootbin`, and
  `publish_boot_artifacts` wrappers.
* `build_yocto_image` now checks that the Yocto tree is configured
  (`conf/mpsoc-local.conf`, managed include, and `meta-mpsoc` layer) and
  reports `configure_yocto_build`/`build_yocto_image` if not.
* `configure_yocto_build` no longer requires the XSA file; XSA existence is checked
  in `build_yocto_image` and `build_bootbin`.
* Added `build_yocto_env`, `build_yocto_shell`, `build_yocto_layers`, and
  `build_yocto_recipes` introspection commands with help and bash completion.
* `build_ps` publishes `boot.bin` via `publish_boot_artifacts` with
  `MPSOC_NFS_AUTO_REFRESH=0` to avoid refreshing the NFS root twice.
* Updated `doc/build.md`, `doc/architecture.md`, help text, stale `deps`/`repo`
  references, and added a CI check that all documented `build_*` commands
  exist.


### Update
* current build hierarch is this
```text
build_all [target]
├── build_pl [target]            # run Vivado tclsh build_targets.tcl -> XSA
└── build_ps [target]
    ├── install_host_deps               # apt-get missing host packages; ensure repo tool
    ├── sync_yocto_repo               # repo init + repo sync into MPSOC_YOCTO_DIR
    ├── build_yocto
    │   ├── configure_yocto_build      # source setupsdk; render local.conf fragments; add meta-mpsoc layer
    │   └── build_yocto_image    # source setupsdk; bitbake IMAGE; publish TFTP + refresh NFS root
    ├── build_bootbin            # source setupsdk; bitbake xilinx-bootbin -> BOOT.bin
    └── publish_boot_artifacts             # render boot.scr/boot-sd.scr; publish TFTP artifacts
```
* change to this
```text
build_all [target]
├── build_pl [target]            # run Vivado tclsh build_targets.tcl -> XSA
└── build_ps [target]
    ├── install_host_deps            # apt-get missing host packages; ensure repo tool
    ├── sync_yocto_repo         # repo init + repo sync into MPSOC_YOCTO_DIR
    ├── configure_yocto_build     # source setupsdk; render local.conf fragments; add meta-mpsoc layer
    ├── build_yocto_image      # source setupsdk; bitbake IMAGE; publish TFTP + refresh NFS root
    ├── build_bootbin           # source setupsdk; bitbake xilinx-bootbin -> BOOT.bin
    └── publish_boot_artifacts    # render boot.scr/boot-sd.scr; publish TFTP artifacts
```
* also update the # comments to reflect reality
### Hierarchy rename implementation status

Implemented the renamed hierarchy:

* `install_host_deps` replaces `build_deps`.
* `sync_yocto_repo` replaces `build_repo`.
* `configure_yocto_build` replaces `build_configure`.
* `build_yocto_image` replaces `build_yocto_build`.
* `build_bootbin` replaces `build_bootbin`.
* `publish_boot_artifacts` replaces `build_deploy`.
* Removed the `build_yocto` convenience wrapper; run `configure_yocto_build`
  followed by `build_yocto_image`.
* `build_ps` now runs `install_host_deps` -> `sync_yocto_repo` ->
  `configure_yocto_build` -> `build_yocto_image` -> `build_bootbin` ->
  `publish_boot_artifacts`.
* Updated `doc/build.md`, help, completion, CI command validation, and all
  related docs/messages. Validated with `bash -n` and `ci kr260`.

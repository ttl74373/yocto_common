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
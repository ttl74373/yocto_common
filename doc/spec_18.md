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
// Thin command-line demo app for the my_module AXI-Lite register block.

#include "module_cli.hpp"
#include "my_module.hpp"

int main(int argc, char** argv)
{
    return mpsoc::module_cli::run(argc, argv, mpsoc::my_module::module_config(),
                                  "my_module");
}

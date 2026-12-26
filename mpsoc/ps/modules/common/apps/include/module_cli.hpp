#pragma once

#include "mpsoc_module.hpp"

namespace mpsoc::module_cli {

// Generic thin demo app: parse standard options, discover the block, check
// magic, load/read the counter, and print PASS/FAIL.
int run(int argc, char** argv, const ModuleConfig& config,
        const char* display_name);

} // namespace mpsoc::module_cli

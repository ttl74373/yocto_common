// Thin my_module adapter over the shared mpsoc C++ register runtime.

#include "my_module.hpp"

namespace mpsoc::my_module {
namespace {

constexpr const char* kNodeNamePrefixes[] = {
    "my_module",
    "mpsoc_axi_regs",
};
constexpr const char* kCompatiblePrefixes[] = {
    "xlnx,my-module",
    "xlnx,mpsoc-axi-regs",
};
constexpr const char* kUioNames[] = {
    "my_module",
    "mpsoc_axi_regs",
};

constexpr ModuleConfig kModuleConfig = {
    "my_module",
    kNodeNamePrefixes,
    sizeof(kNodeNamePrefixes) / sizeof(kNodeNamePrefixes[0]),
    kCompatiblePrefixes,
    sizeof(kCompatiblePrefixes) / sizeof(kCompatiblePrefixes[0]),
    kUioNames,
    sizeof(kUioNames) / sizeof(kUioNames[0]),
    kDefaultRegCount,
    kRegMagic,
    static_cast<int32_t>(kCounterIndex),
};

} // namespace

const ModuleConfig& module_config()
{
    return kModuleConfig;
}

bool parse_u64(const std::string& text, uint64_t& value)
{
    return mpsoc::parse_u64(text, value);
}

bool find_uio_device(std::string& dev_path, size_t& map_size)
{
    return mpsoc::find_uio_device(module_config(), dev_path, map_size);
}

bool discover_register_block(const std::string& dt_root, RegisterBlock& block,
                             std::string& error)
{
    return mpsoc::discover_register_block(module_config(), dt_root, block, error);
}

bool selftest_register_block(AxiLiteMap& map, uint32_t reg_count, bool& magic_ok,
                             std::string& error)
{
    return mpsoc::selftest_register_block(map.impl(), module_config(), reg_count,
                                          magic_ok, error);
}

} // namespace mpsoc::my_module

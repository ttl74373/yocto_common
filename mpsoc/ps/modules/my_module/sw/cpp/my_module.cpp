// Thin my_module adapter over the shared mpsoc C++ register runtime.

#include "my_module.hpp"

namespace mpsoc::my_module {
namespace {

constexpr ModuleConfig kModuleConfig = {
    kName,
    kNodeNamePrefixes,
    kNodeNamePrefixesCount,
    kCompatiblePrefixes,
    kCompatiblePrefixesCount,
    kUioNames,
    kUioNamesCount,
    kDefaultRegCount,
    kRegMagic,
    kHasCounter ? static_cast<int32_t>(kCounterIndex) : -1,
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

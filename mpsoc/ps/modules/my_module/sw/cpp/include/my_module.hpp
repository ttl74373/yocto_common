#pragma once

#include "mpsoc_module.hpp"

namespace mpsoc::my_module {

inline constexpr const char* kDefaultDtRoot = mpsoc::kDefaultDtRoot;
inline constexpr uint32_t kDefaultRegCount = 9;
inline constexpr uint32_t kRegMagic = 0x4D50534Fu;
inline constexpr uint32_t kCounterIndex = 8;

using RegisterBlock = mpsoc::RegisterBlock;

const ModuleConfig& module_config();

bool parse_u64(const std::string& text, uint64_t& value);
bool find_uio_device(std::string& dev_path, size_t& map_size);
bool discover_register_block(const std::string& dt_root, RegisterBlock& block,
                             std::string& error);

class AxiLiteMap {
public:
    bool open_uio(const std::string& dev_path, size_t size, std::string& error)
    {
        return impl_.open_uio(dev_path, size, error);
    }

    bool open_devmem(uint64_t base, size_t size, std::string& error)
    {
        return impl_.open_devmem(base, size, error);
    }

    bool open_for_block(const RegisterBlock& block, bool force_devmem,
                        std::string& error, std::string* backend = nullptr)
    {
        return impl_.open_for_block(module_config(), block, force_devmem, error,
                                    backend);
    }

    uint32_t read(uint32_t index) const { return impl_.read(index); }
    void write(uint32_t index, uint32_t value) { impl_.write(index, value); }

    mpsoc::AxiLiteMap& impl() { return impl_; }

private:
    mpsoc::AxiLiteMap impl_;
};

bool selftest_register_block(AxiLiteMap& map, uint32_t reg_count, bool& magic_ok,
                             std::string& error);

} // namespace mpsoc::my_module

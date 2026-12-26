#pragma once

#include <cstddef>
#include <cstdint>
#include <string>

namespace mpsoc {

inline constexpr const char* kDefaultDtRoot = "/proc/device-tree";

// Per-module constants used by the shared PL register runtime.
struct ModuleConfig {
    const char* name;
    const char* const* node_name_prefixes;
    size_t node_name_prefix_count;
    const char* const* compatible_prefixes;
    size_t compatible_prefix_count;
    const char* const* uio_names;
    size_t uio_name_count;
    uint32_t default_reg_count;
    uint32_t reg_magic;
    int32_t counter_index; // -1 when the module has no counter register
};

struct RegisterBlock {
    uint64_t base = 0;
    uint64_t size = 0x1000;
    uint32_t count = 0;
    std::string node_path;
};

bool parse_u64(const std::string& text, uint64_t& value);
bool find_uio_device(const ModuleConfig& config, std::string& dev_path,
                     size_t& map_size);
bool discover_register_block(const ModuleConfig& config,
                             const std::string& dt_root, RegisterBlock& block,
                             std::string& error);

class AxiLiteMap {
public:
    AxiLiteMap() = default;
    ~AxiLiteMap();
    AxiLiteMap(const AxiLiteMap&) = delete;
    AxiLiteMap& operator=(const AxiLiteMap&) = delete;

    bool open_uio(const std::string& dev_path, size_t size, std::string& error);
    bool open_devmem(uint64_t base, size_t size, std::string& error);
    bool open_for_block(const ModuleConfig& config, const RegisterBlock& block,
                        bool force_devmem, std::string& error,
                        std::string* backend = nullptr);

    uint32_t read(uint32_t index) const;
    void write(uint32_t index, uint32_t value);

private:
    int fd_ = -1;
    volatile uint32_t* regs_ = nullptr;
    size_t size_ = 0;
};

bool selftest_register_block(AxiLiteMap& map, const ModuleConfig& config,
                             uint32_t reg_count, bool& magic_ok,
                             std::string& error);

} // namespace mpsoc

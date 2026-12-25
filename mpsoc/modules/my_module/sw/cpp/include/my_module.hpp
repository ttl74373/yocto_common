#pragma once

#include <cstddef>
#include <cstdint>
#include <string>

namespace mpsoc::my_module {

inline constexpr const char* kDefaultDtRoot = "/proc/device-tree";
inline constexpr uint32_t kDefaultRegCount = 9;
inline constexpr uint32_t kRegMagic = 0x4D50534Fu;
inline constexpr uint32_t kCounterIndex = 8;

struct RegisterBlock {
    uint64_t base = 0;
    uint64_t size = 0x1000;
    uint32_t count = kDefaultRegCount;
    std::string node_path;
};

bool parse_u64(const std::string& text, uint64_t& value);
bool find_uio_device(std::string& dev_path, size_t& map_size);
bool discover_register_block(const std::string& dt_root, RegisterBlock& block,
                             std::string& error);

class AxiLiteMap {
public:
    AxiLiteMap() = default;
    ~AxiLiteMap();
    AxiLiteMap(const AxiLiteMap&) = delete;
    AxiLiteMap& operator=(const AxiLiteMap&) = delete;

    bool open_uio(const std::string& dev_path, size_t size, std::string& error);
    bool open_devmem(uint64_t base, size_t size, std::string& error);
    bool open_for_block(const RegisterBlock& block, bool force_devmem,
                        std::string& error, std::string* backend = nullptr);

    uint32_t read(uint32_t index) const;
    void write(uint32_t index, uint32_t value);

private:
    int fd_ = -1;
    volatile uint32_t* regs_ = nullptr;
    size_t size_ = 0;
};

// Verifies the register block: magic ID, scratch write/read patterns, and
// counter load/increment. Returns false and fills error on first failure.
bool selftest_register_block(AxiLiteMap& map, uint32_t reg_count, bool& magic_ok,
                             std::string& error);

} // namespace mpsoc::my_module

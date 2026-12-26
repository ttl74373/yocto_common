// Shared C++ runtime for MPSOC AXI4-Lite register modules.
//
// Module libraries pass a ModuleConfig describing their node/compatible
// prefixes, UIO names, register count, magic value, and counter index. This
// file provides device-tree discovery, UIO/devmem mapping, register access,
// and the generic register self-test.

#include "mpsoc_module.hpp"

#include <algorithm>
#include <atomic>
#include <cerrno>
#include <cstdlib>
#include <cstring>
#include <dirent.h>
#include <fcntl.h>
#include <sys/mman.h>
#include <sys/stat.h>
#include <unistd.h>
#include <vector>

// Shared runtime lives in namespace mpsoc so module adapters can wrap it.
namespace mpsoc {
// An anonymous namespace makes helpers private to this file (like "static" in C).
namespace {

// Return true if "value" begins with "prefix".
bool starts_with(const std::string& value, const char* prefix)
{
    return value.compare(0, std::strlen(prefix), prefix) == 0;
}

// Read an entire file into a vector of bytes. On failure, set "error" and
// return false. std::vector is a resizable array; uint8_t is one unsigned byte.
bool read_binary_file(const std::string& path, std::vector<uint8_t>& data,
                      std::string& error)
{
    int fd = ::open(path.c_str(), O_RDONLY);
    if (fd < 0) {
        error = "open " + path + " failed: " + std::strerror(errno);
        return false;
    }
    data.clear();
    uint8_t buffer[4096];
    for (;;) {
        ssize_t n = ::read(fd, buffer, sizeof(buffer));
        if (n < 0) {
            if (errno == EINTR) {
                continue;
            }
            error = "read " + path + " failed: " + std::strerror(errno);
            ::close(fd);
            return false;
        }
        if (n == 0) {
            break;
        }
        data.insert(data.end(), buffer, buffer + n);
    }
    ::close(fd);
    return true;
}

// Device-tree integers are stored big-endian (most significant byte first).
// Combine four bytes at "offset" into one 32-bit unsigned number.
uint32_t read_be32(const std::vector<uint8_t>& data, size_t offset)
{
    return (static_cast<uint32_t>(data[offset]) << 24) |
           (static_cast<uint32_t>(data[offset + 1]) << 16) |
           (static_cast<uint32_t>(data[offset + 2]) << 8) |
           static_cast<uint32_t>(data[offset + 3]);
}

// Read a single 32-bit device-tree property (a "cell"). "value" is an output
// reference: the caller's variable is modified directly.
bool read_cell_property(const std::string& path, uint32_t& value)
{
    std::vector<uint8_t> data;
    std::string error;
    if (!read_binary_file(path, data, error) || data.size() < 4) {
        return false;
    }
    value = read_be32(data, 0);
    return true;
}

// Remove leading/trailing spaces, tabs, and newlines from text read from sysfs.
std::string trim_text(std::string text)
{
    size_t start = 0;
    while (start < text.size() &&
           (text[start] == ' ' || text[start] == '\t' ||
            text[start] == '\r' || text[start] == '\n')) {
        ++start;
    }
    size_t end = text.size();
    while (end > start &&
           (text[end - 1] == ' ' || text[end - 1] == '\t' ||
            text[end - 1] == '\r' || text[end - 1] == '\n')) {
        --end;
    }
    return text.substr(start, end - start);
}

// Read a whole text file into a std::string.
bool read_text_file(const std::string& path, std::string& text)
{
    std::vector<uint8_t> data;
    std::string error;
    if (!read_binary_file(path, data, error)) {
        return false;
    }
    text.assign(reinterpret_cast<const char*>(data.data()), data.size());
    return true;
}

// Check whether a device-tree directory entry is our register block, either by
// node name (text before '@') or by its "compatible" property.
bool node_matches(const std::string& node_path, const std::string& name,
                  const ModuleConfig& config)
{
    std::string base = name.substr(0, name.find('@'));
    for (size_t i = 0; i < config.node_name_prefix_count; ++i) {
        if (base == config.node_name_prefixes[i]) {
            return true;
        }
    }
    std::vector<uint8_t> compatible;
    std::string error;
    if (!read_binary_file(node_path + "/compatible", compatible, error)) {
        return false;
    }
    size_t start = 0;
    while (start < compatible.size()) {
        size_t end = start;
        while (end < compatible.size() && compatible[end] != 0) {
            ++end;
        }
        std::string value(reinterpret_cast<const char*>(compatible.data() + start),
                          end - start);
        for (size_t i = 0; i < config.compatible_prefix_count; ++i) {
            if (starts_with(value, config.compatible_prefixes[i])) {
                return true;
            }
        }
        start = end + 1;
    }
    return false;
}

// Recursively search the device-tree directory for a matching node. On success,
// "found" receives the directory path; on failure, "error" explains why.
bool find_device_tree_node(const std::string& dir_path, std::string& found,
                           std::string& error, const ModuleConfig& config)
{
    DIR* dir = ::opendir(dir_path.c_str());
    if (dir == nullptr) {
        if (errno != ENOENT) {
            error = "open " + dir_path + " failed: " + std::strerror(errno);
        }
        return false;
    }
    std::vector<std::string> entries;
    while (struct dirent* entry = ::readdir(dir)) {
        std::string name = entry->d_name;
        if (name == "." || name == "..") {
            continue;
        }
        entries.push_back(name);
    }
    ::closedir(dir);
    std::sort(entries.begin(), entries.end());

    for (const std::string& name : entries) {
        std::string child = dir_path + "/" + name;
        struct stat st {};
        if (::lstat(child.c_str(), &st) != 0 || !S_ISDIR(st.st_mode)) {
            continue;
        }
        if (node_matches(child, name, config)) {
            found = child;
            return true;
        }
        if (find_device_tree_node(child, found, error, config)) {
            return true;
        }
        if (!error.empty()) {
            return false;
        }
    }
    return false;
}

// Decode the "reg" property into the block's physical base address and size.
// "#address-cells"/"#size-cells" say how many 32-bit cells each value uses.
bool parse_reg_property(const std::string& node_path, uint64_t& base,
                        uint64_t& size, std::string& error)
{
    std::vector<uint8_t> raw;
    if (!read_binary_file(node_path + "/reg", raw, error)) {
        return false;
    }
    if (raw.empty() || raw.size() % 4 != 0) {
        error = "malformed reg property on " + node_path;
        return false;
    }
    std::string parent_path = node_path;
    size_t slash = parent_path.find_last_of('/');
    parent_path = (slash == std::string::npos) ? "." : parent_path.substr(0, slash);

    uint32_t address_cells = 2;
    uint32_t size_cells = 2;
    read_cell_property(parent_path + "/#address-cells", address_cells);
    read_cell_property(parent_path + "/#size-cells", size_cells);
    if (address_cells == 0 || size_cells == 0 ||
        address_cells > 4 || size_cells > 4) {
        error = "unsupported #address-cells/#size-cells on " + parent_path;
        return false;
    }
    size_t cells = raw.size() / 4;
    if (cells < static_cast<size_t>(address_cells + size_cells)) {
        error = "malformed reg property on " + node_path;
        return false;
    }
    base = 0;
    for (uint32_t i = 0; i < address_cells; ++i) {
        base = (base << 32) | read_be32(raw, static_cast<size_t>(i) * 4);
    }
    size = 0;
    for (uint32_t i = 0; i < size_cells; ++i) {
        size = (size << 32) |
               read_be32(raw, static_cast<size_t>(address_cells + i) * 4);
    }
    if (size == 0) {
        size = 0x1000;
    }
    return true;
}

} // namespace (private helpers end here)

// Parse decimal or 0x-prefixed hexadecimal text into a 64-bit number.
bool parse_u64(const std::string& text, uint64_t& value)
{
    errno = 0;
    char* end = nullptr;
    unsigned long long parsed = std::strtoull(text.c_str(), &end, 0);
    if (errno != 0 || end == text.c_str() || *end != '\0') {
        return false;
    }
    value = static_cast<uint64_t>(parsed);
    return true;
}

// Look under /sys/class/uio for a UIO device whose name matches my_module.
// If found, return its /dev/uioN path and mapped size.
bool find_uio_device(const ModuleConfig& config, std::string& dev_path,
                     size_t& map_size)
{
    const char* kSysfsRoot = "/sys/class/uio";
    DIR* dir = ::opendir(kSysfsRoot);
    if (dir == nullptr) {
        return false;
    }
    std::vector<std::string> entries;
    while (struct dirent* entry = ::readdir(dir)) {
        std::string name = entry->d_name;
        if (name.rfind("uio", 0) == 0) {
            entries.push_back(name);
        }
    }
    ::closedir(dir);
    std::sort(entries.begin(), entries.end());

    for (const std::string& entry : entries) {
        std::string sysfs = std::string(kSysfsRoot) + "/" + entry;
        std::string name;
        if (!read_text_file(sysfs + "/name", name)) {
            continue;
        }
        name = trim_text(name);
        bool matches = false;
        for (size_t i = 0; i < config.uio_name_count; ++i) {
            const char* prefix = config.uio_names[i];
            if (name == prefix || name.compare(0, std::strlen(prefix), prefix) == 0) {
                matches = true;
                break;
            }
        }
        if (!matches) {
            continue;
        }
        std::string candidate = "/dev/" + entry;
        struct stat st {};
        if (::stat(candidate.c_str(), &st) != 0) {
            continue;
        }
        dev_path = candidate;
        map_size = 0;
        std::string size_text;
        if (read_text_file(sysfs + "/maps/map0/size", size_text)) {
            map_size = static_cast<size_t>(std::strtoull(size_text.c_str(), nullptr, 0));
        }
        return true;
    }
    return false;
}

// Fill "block" (base address, size, register count, and node path) by reading
// the Linux device tree. Returns false and sets "error" if discovery fails.
bool discover_register_block(const ModuleConfig& config,
                             const std::string& dt_root, RegisterBlock& block,
                             std::string& error)
{
    block.count = config.default_reg_count;
    std::string node_path;
    if (!find_device_tree_node(dt_root, node_path, error, config)) {
        if (error.empty()) {
            error = std::string(config.name) +
                    " not found in device tree under " + dt_root;
        }
        return false;
    }
    if (!parse_reg_property(node_path, block.base, block.size, error)) {
        return false;
    }
    uint32_t count = 0;
    if (read_cell_property(node_path + "/xlnx,num-regs", count) &&
        count >= 1 && count <= 1024) {
        block.count = count;
    }
    block.node_path = node_path;
    return true;
}

// Destructor: C++ calls this automatically when an AxiLiteMap object goes out
// of scope. Release the mapped memory and close the file descriptor.
AxiLiteMap::~AxiLiteMap()
{
    if (regs_ != nullptr) {
        munmap(const_cast<uint32_t*>(regs_), size_);
    }
    if (fd_ >= 0) {
        close(fd_);
    }
}

// Open a UIO device and map its registers into our process's memory.
// mmap() returns a pointer to the hardware registers; volatile tells the
// compiler not to cache these accesses.
bool AxiLiteMap::open_uio(const std::string& dev_path, size_t size,
                         std::string& error)
{
    size_ = size;
    fd_ = ::open(dev_path.c_str(), O_RDWR | O_SYNC);
    if (fd_ < 0) {
        error = "open " + dev_path + " failed: " + std::strerror(errno);
        return false;
    }
    void* mapped = mmap(nullptr, size_, PROT_READ | PROT_WRITE, MAP_SHARED,
                        fd_, 0);
    if (mapped == MAP_FAILED) {
        error = "mmap " + dev_path + " failed: " + std::strerror(errno);
        close(fd_);
        fd_ = -1;
        return false;
    }
    regs_ = reinterpret_cast<volatile uint32_t*>(mapped);
    return true;
}

// Fallback path: map physical registers directly through /dev/mem.
bool AxiLiteMap::open_devmem(uint64_t base, size_t size, std::string& error)
{
    long page_size = sysconf(_SC_PAGESIZE);
    if (page_size <= 0 || (base % static_cast<uint64_t>(page_size)) != 0) {
        error = "register base must be page aligned";
        return false;
    }
    size_ = size;
    fd_ = ::open("/dev/mem", O_RDWR | O_SYNC);
    if (fd_ < 0) {
        error = std::string("open /dev/mem failed: ") + std::strerror(errno);
        return false;
    }
    void* mapped = mmap(nullptr, size_, PROT_READ | PROT_WRITE, MAP_SHARED,
                        fd_, static_cast<off_t>(base));
    if (mapped == MAP_FAILED) {
        error = std::string("mmap failed: ") + std::strerror(errno);
        close(fd_);
        fd_ = -1;
        return false;
    }
    regs_ = reinterpret_cast<volatile uint32_t*>(mapped);
    return true;
}

// Prefer UIO; fall back to /dev/mem unless the caller forced /dev/mem.
// "backend" is an optional output string describing which method was used.
bool AxiLiteMap::open_for_block(const ModuleConfig& config,
                                const RegisterBlock& block, bool force_devmem,
                                std::string& error, std::string* backend)
{
    std::string uio_path;
    size_t uio_size = 0;
    if (!force_devmem && find_uio_device(config, uio_path, uio_size)) {
        if (backend) {
            *backend = "UIO " + uio_path;
        }
        return open_uio(uio_path,
                        static_cast<size_t>(std::max<uint64_t>(block.size, uio_size)),
                        error);
    }
    if (backend) {
        *backend = std::string("/dev/mem") +
                   (force_devmem ? " (forced)" : " (UIO device not found)");
    }
    return open_devmem(block.base,
                       static_cast<size_t>(std::max<uint64_t>(block.size, 0x1000)),
                       error);
}

// Read/write one 32-bit register by index (0 = magic register).
uint32_t AxiLiteMap::read(uint32_t index) const
{
    return regs_[index];
}

void AxiLiteMap::write(uint32_t index, uint32_t value)
{
    regs_[index] = value;
}

// Verify the block is alive and writable: check the magic value, write and
// read back patterns in the scratch registers, then check the counter register
// loads and increments. "map" is passed by reference so we can use the caller's
// object without copying it. Returns true when every check passes.
bool selftest_register_block(AxiLiteMap& map, const ModuleConfig& config,
                             uint32_t reg_count, bool& magic_ok,
                             std::string& error)
{
    magic_ok = false;
    uint32_t magic = map.read(0);
    if (magic != config.reg_magic) {
        error = "unexpected register block magic";
        return false;
    }
    magic_ok = true;

    const int32_t counter_index = config.counter_index;
    const uint32_t patterns[] = {0xA5A50000u, 0x5A5A0000u, 0x00FF00FFu};
    for (uint32_t index = 1; index < reg_count; ++index) {
        if (counter_index >= 0 &&
            index == static_cast<uint32_t>(counter_index)) {
            continue;
        }
        for (uint32_t base_pattern : patterns) {
            uint32_t expected = base_pattern | index;
            map.write(index, expected);
            std::atomic_thread_fence(std::memory_order_seq_cst);
            uint32_t got = map.read(index);
            std::atomic_thread_fence(std::memory_order_seq_cst);
            if (got != expected) {
                error = "register readback mismatch";
                return false;
            }
        }
    }

    if (counter_index >= 0 &&
        reg_count > static_cast<uint32_t>(counter_index)) {
        constexpr uint32_t kLoad = 0x10000000u;
        const uint32_t counter = static_cast<uint32_t>(counter_index);
        map.write(counter, kLoad);
        std::atomic_thread_fence(std::memory_order_seq_cst);
        uint32_t first = map.read(counter);
        uint32_t second = map.read(counter);
        std::atomic_thread_fence(std::memory_order_seq_cst);
        uint32_t delta = first - kLoad;
        uint32_t step = second - first;
        if (delta > 0x80000000u) {
            error = "counter load check failed";
            return false;
        }
        if (step == 0 || step > 0x80000000u) {
            error = "counter did not increment";
            return false;
        }
    }
    return true;
}

} // namespace mpsoc

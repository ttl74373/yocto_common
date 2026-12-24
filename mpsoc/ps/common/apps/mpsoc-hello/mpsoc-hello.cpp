#include <algorithm>
#include <atomic>
#include <cerrno>
#include <cstdint>
#include <cstdlib>
#include <cstring>
#include <dirent.h>
#include <fcntl.h>
#include <iostream>
#include <string>
#include <sys/ioctl.h>
#include <sys/mman.h>
#include <sys/stat.h>
#include <unistd.h>
#include <vector>

namespace {

constexpr const char* kDefaultDtRoot = "/proc/device-tree";
constexpr const char* kDefaultDmaDev = "/dev/mpsoc_dma";
constexpr uint32_t kDefaultRegCount = 9;
constexpr uint32_t kRegMagic = 0x4D50534Fu; // "MPSO"
constexpr uint32_t kCounterIndex = 8;
constexpr uint32_t kDefaultDmaBytes = 4096;
constexpr const char* kNodeNamePrefixes[] = {
    "my_module",
    "example_vhdl_module",
    "mpsoc_axi_regs",
};
constexpr const char* kCompatiblePrefixes[] = {
    "xlnx,my-module",
    "xlnx,example-vhdl-module",
    "xlnx,mpsoc-axi-regs",
};

struct mpsoc_dma_loopback_req {
    uint64_t buf;
    uint32_t len;
    uint32_t status;
};

#define MPSOC_DMA_IOC_LOOPBACK _IOWR('M', 1, struct mpsoc_dma_loopback_req)

static_assert(sizeof(mpsoc_dma_loopback_req) == 16, "ioctl struct must stay 16 bytes");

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

struct RegisterBlock {
    uint64_t base = 0;
    uint64_t size = 0;
    uint32_t count = kDefaultRegCount;
    std::string node_path;
};

bool starts_with(const std::string& value, const char* prefix)
{
    return value.compare(0, std::strlen(prefix), prefix) == 0;
}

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

uint32_t read_be32(const std::vector<uint8_t>& data, size_t offset)
{
    return (static_cast<uint32_t>(data[offset]) << 24) |
           (static_cast<uint32_t>(data[offset + 1]) << 16) |
           (static_cast<uint32_t>(data[offset + 2]) << 8) |
           static_cast<uint32_t>(data[offset + 3]);
}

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

bool find_uio_device(std::string& dev_path, size_t& map_size)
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
        for (const char* prefix : kNodeNamePrefixes) {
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

bool node_matches(const std::string& node_path, const std::string& name)
{
    std::string base = name.substr(0, name.find('@'));
    for (const char* prefix : kNodeNamePrefixes) {
        if (base == prefix) {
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
        for (const char* prefix : kCompatiblePrefixes) {
            if (starts_with(value, prefix)) {
                return true;
            }
        }
        start = end + 1;
    }
    return false;
}

bool find_device_tree_node(const std::string& dir_path, std::string& found,
                           std::string& error)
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
        if (node_matches(child, name)) {
            found = child;
            return true;
        }
        if (find_device_tree_node(child, found, error)) {
            return true;
        }
        if (!error.empty()) {
            return false;
        }
    }
    return false;
}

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

bool discover_register_block(const std::string& dt_root, RegisterBlock& block,
                             std::string& error)
{
    std::string node_path;
    if (!find_device_tree_node(dt_root, node_path, error)) {
        if (error.empty()) {
            error = "my_module/example_vhdl_module not found in device tree under " + dt_root;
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

class AxiLiteMap {
public:
    AxiLiteMap() = default;
    ~AxiLiteMap()
    {
        if (regs_ != nullptr) {
            munmap(const_cast<uint32_t*>(regs_), size_);
        }
        if (fd_ >= 0) {
            close(fd_);
        }
    }

    bool open_uio(const std::string& dev_path, size_t size, std::string& error)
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

    bool open_devmem(uint64_t base, size_t size, std::string& error)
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

    uint32_t read(uint32_t index) const
    {
        return regs_[index];
    }

    void write(uint32_t index, uint32_t value)
    {
        regs_[index] = value;
    }

private:
    int fd_ = -1;
    volatile uint32_t* regs_ = nullptr;
    size_t size_ = 0;
};

bool test_axi_lite(uint64_t reg_base, uint64_t reg_size, uint32_t reg_count,
                   bool use_devmem, bool& magic_ok)
{
    std::cout << ">>> AXI-Lite write/read/verify test\n";
    std::cout << "    base=0x" << std::hex << reg_base << std::dec
              << " count=" << reg_count << "\n";

    AxiLiteMap map;
    std::string error;
    std::string uio_path;
    size_t uio_size = 0;
    bool opened = false;
    if (!use_devmem && find_uio_device(uio_path, uio_size)) {
        std::cout << "    backend: UIO " << uio_path << "\n";
        opened = map.open_uio(
            uio_path,
            static_cast<size_t>(std::max<uint64_t>(reg_size, uio_size)), error);
    } else {
        std::cout << "    backend: /dev/mem"
                  << (use_devmem ? " (forced)" : " (UIO device not found)")
                  << "\n";
        opened = map.open_devmem(
            reg_base,
            static_cast<size_t>(std::max<uint64_t>(reg_size, 0x1000)), error);
    }
    if (!opened) {
        std::cerr << "FAIL: AXI-Lite map: " << error << "\n";
        return false;
    }

    magic_ok = false;
    uint32_t magic = map.read(0);
    if (magic == kRegMagic) {
        magic_ok = true;
        std::cout << "    register block magic: 0x4D50534F (OK)\n";
    } else {
        std::cout << "    register block magic: 0x" << std::hex << magic
                  << " (expected 0x4D50534F)\n" << std::dec;
    }

    const uint32_t first_patterns[] = {0xA5A50000u, 0x5A5A0000u, 0x00FF00FFu};
    for (uint32_t index = 1; index < reg_count; ++index) {
        if (index == kCounterIndex) {
            continue;
        }
        for (uint32_t base_pattern : first_patterns) {
            uint32_t expected = base_pattern | index;
            map.write(index, expected);
            std::atomic_thread_fence(std::memory_order_seq_cst);
            uint32_t got = map.read(index);
            std::atomic_thread_fence(std::memory_order_seq_cst);
            if (got != expected) {
                std::cerr << "FAIL: reg[" << index << "] wrote 0x" << std::hex
                          << expected << " read 0x" << got << std::dec << "\n";
                return false;
            }
        }
    }

    if (reg_count > kCounterIndex) {
        constexpr uint32_t kLoad = 0x10000000u;
        map.write(kCounterIndex, kLoad);
        std::atomic_thread_fence(std::memory_order_seq_cst);
        uint32_t first = map.read(kCounterIndex);
        uint32_t second = map.read(kCounterIndex);
        std::atomic_thread_fence(std::memory_order_seq_cst);
        uint32_t delta = first - kLoad;
        uint32_t step = second - first;
        if (delta > 0x80000000u) {
            std::cerr << "FAIL: counter load 0x" << std::hex << kLoad
                      << " read 0x" << first << std::dec << "\n";
            return false;
        }
        if (step == 0 || step > 0x80000000u) {
            std::cerr << "FAIL: counter not incrementing: 0x" << std::hex << first
                      << " -> 0x" << second << std::dec << "\n";
            return false;
        }
        std::cout << "    counter: loaded 0x" << std::hex << kLoad
                  << " read 0x" << first << " -> 0x" << second << std::dec << "\n";
    }

    if (!magic_ok) {
        std::cerr << "FAIL: unexpected register block magic (wrong bitstream/XSA?)\n";
        return false;
    }
    std::cout << "PASS: AXI-Lite write/read/verify\n";
    return true;
}

bool test_dma_loopback(const std::string& dma_dev, uint32_t bytes)
{
    std::cout << ">>> AXI-DMA stream loopback test\n";
    std::cout << "    device=" << dma_dev << " bytes=" << bytes << "\n";

    if (bytes == 0) {
        std::cerr << "FAIL: DMA size must be greater than zero\n";
        return false;
    }

    int fd = ::open(dma_dev.c_str(), O_RDWR);
    if (fd < 0) {
        std::cerr << "FAIL: open " << dma_dev << ": " << std::strerror(errno) << "\n";
        return false;
    }

    std::vector<uint8_t> buffer(bytes);
    for (uint32_t i = 0; i < bytes; ++i) {
        buffer[i] = static_cast<uint8_t>((i * 31u + 7u) & 0xFFu);
    }

    mpsoc_dma_loopback_req req{};
    req.buf = reinterpret_cast<uint64_t>(buffer.data());
    req.len = bytes;
    req.status = 0;

    if (::ioctl(fd, MPSOC_DMA_IOC_LOOPBACK, &req) < 0) {
        int saved_errno = errno;
        close(fd);
        std::cerr << "FAIL: ioctl " << dma_dev << ": " << std::strerror(saved_errno) << "\n";
        return false;
    }
    close(fd);

    if (req.status != 0) {
        std::cerr << "FAIL: DMA transfer reported status " << req.status << "\n";
        return false;
    }

    for (uint32_t i = 0; i < bytes; ++i) {
        uint8_t expected = static_cast<uint8_t>((i * 31u + 7u) & 0xFFu);
        if (buffer[i] != expected) {
            std::cerr << "FAIL: DMA mismatch at byte " << i << " expected 0x"
                      << std::hex << static_cast<unsigned>(expected) << " got 0x"
                      << static_cast<unsigned>(buffer[i]) << std::dec << "\n";
            return false;
        }
    }

    std::cout << "PASS: AXI-DMA stream loopback write/read/verify\n";
    return true;
}

void print_usage(const char* program)
{
    std::cout
        << "Usage: " << program << " [options]\n"
        << "Options:\n"
        << "  --device-tree <dir> Device tree root (default " << kDefaultDtRoot << ")\n"
        << "  --reg-base <addr>   AXI-Lite base override (default: from device tree)\n"
        << "  --reg-count <n>     AXI-Lite register count override (default: DT or 9)\n"
        << "  --dma-dev <path>    DMA helper device (default " << kDefaultDmaDev << ")\n"
        << "  --size <bytes>      DMA loopback size in bytes (default " << kDefaultDmaBytes << ")\n"
        << "  --axi-only          Run only the AXI-Lite test\n"
        << "  --dma-only          Run only the AXI-DMA loopback test\n"
        << "  --devmem            Force /dev/mem instead of the UIO device\n"
        << "  --help              Show this help\n";
}

} // namespace

int main(int argc, char** argv)
{
    std::string dt_root = kDefaultDtRoot;
    std::string reg_base_text;
    uint64_t reg_count_override = 0;
    std::string dma_dev = kDefaultDmaDev;
    uint64_t dma_bytes = kDefaultDmaBytes;
    bool run_axi = true;
    bool run_dma = true;
    bool force_devmem = false;

    for (int i = 1; i < argc; ++i) {
        std::string arg = argv[i];
        if (arg == "--help" || arg == "-h") {
            print_usage(argv[0]);
            return 0;
        } else if (arg == "--device-tree" && i + 1 < argc) {
            dt_root = argv[++i];
        } else if (arg == "--reg-base" && i + 1 < argc) {
            reg_base_text = argv[++i];
        } else if (arg == "--reg-count" && i + 1 < argc) {
            uint64_t parsed = 0;
            if (!parse_u64(argv[++i], parsed) || parsed < 1 || parsed > 1024) {
                std::cerr << "FAIL: invalid AXI-Lite register count\n";
                return 2;
            }
            reg_count_override = parsed;
        } else if (arg == "--dma-dev" && i + 1 < argc) {
            dma_dev = argv[++i];
        } else if (arg == "--size" && i + 1 < argc) {
            uint64_t parsed = 0;
            if (!parse_u64(argv[++i], parsed) || parsed > (1u << 20)) {
                std::cerr << "FAIL: invalid DMA size\n";
                return 2;
            }
            dma_bytes = parsed;
        } else if (arg == "--axi-only") {
            run_dma = false;
        } else if (arg == "--dma-only") {
            run_axi = false;
        } else if (arg == "--devmem") {
            force_devmem = true;
        } else if (arg == "selftest") {
            // Default behavior already runs the complete selftest.
        } else {
            std::cerr << "Unknown argument: " << arg << "\n";
            print_usage(argv[0]);
            return 2;
        }
    }

    bool ok = true;
    if (run_axi) {
        RegisterBlock dt_block;
        std::string dt_error;
        bool dt_found = discover_register_block(dt_root, dt_block, dt_error);

        uint64_t reg_base = 0;
        uint64_t reg_size = 0x1000;
        uint32_t reg_count = static_cast<uint32_t>(
            reg_count_override ? reg_count_override : kDefaultRegCount);
        bool have_base = false;

        if (!reg_base_text.empty()) {
            if (!parse_u64(reg_base_text, reg_base)) {
                std::cerr << "FAIL: invalid --reg-base value: " << reg_base_text << "\n";
                return 2;
            }
            have_base = true;
        } else if (dt_found) {
            reg_base = dt_block.base;
            have_base = true;
        }

        if (dt_found) {
            reg_size = dt_block.size;
            if (reg_count_override == 0) {
                reg_count = dt_block.count;
            }
            std::cout << "    device tree node: " << dt_block.node_path << "\n";
        } else if (!have_base) {
            std::cerr << "FAIL: " << dt_error << "\n";
            ok = false;
        }

        if (have_base) {
            bool magic_ok = false;
            ok = test_axi_lite(reg_base, reg_size, reg_count, force_devmem,
                               magic_ok) && ok;
        }
    }
    if (run_dma) {
        ok = test_dma_loopback(dma_dev, static_cast<uint32_t>(dma_bytes)) && ok;
    }

    if (!ok) {
        std::cerr << "RESULT: FAIL\n";
        return 1;
    }
    std::cout << "RESULT: PASS\n";
    return 0;
}

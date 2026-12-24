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
#include <sys/mman.h>
#include <sys/stat.h>
#include <unistd.h>
#include <vector>

namespace {

constexpr const char* kDefaultDtRoot = "/proc/device-tree";
constexpr uint32_t kDefaultRegCount = 9;
constexpr uint32_t kRegMagic = 0x4D50534Fu;
constexpr uint32_t kCounterIndex = 8;
constexpr uint32_t kDefaultLoad = 0x00001000u;
constexpr uint32_t kDefaultIterations = 10;
constexpr uint32_t kDefaultDelayMs = 100;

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

bool starts_with(const std::string& value, const char* prefix)
{
    return value.compare(0, std::strlen(prefix), prefix) == 0;
}

bool read_binary_file(const std::string& path, std::vector<uint8_t>& data)
{
    int fd = ::open(path.c_str(), O_RDONLY);
    if (fd < 0) {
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
    if (!read_binary_file(path, data) || data.size() < 4) {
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
    if (!read_binary_file(path, data)) {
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
    if (!read_binary_file(node_path + "/compatible", compatible)) {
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

bool find_device_tree_node(const std::string& dir_path, std::string& found)
{
    DIR* dir = ::opendir(dir_path.c_str());
    if (dir == nullptr) {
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
        if (find_device_tree_node(child, found)) {
            return true;
        }
    }
    return false;
}

bool parse_reg_property(const std::string& node_path, uint64_t& base,
                        uint64_t& size)
{
    std::vector<uint8_t> raw;
    if (!read_binary_file(node_path + "/reg", raw) || raw.empty() ||
        raw.size() % 4 != 0) {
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
        return false;
    }
    size_t cells = raw.size() / 4;
    if (cells < static_cast<size_t>(address_cells + size_cells)) {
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

struct RegisterBlock {
    uint64_t base = 0;
    uint64_t size = 0x1000;
    uint32_t count = kDefaultRegCount;
    std::string node_path;
};

bool discover_register_block(const std::string& dt_root, RegisterBlock& block)
{
    std::string node_path;
    if (!find_device_tree_node(dt_root, node_path)) {
        std::cerr << "FAIL: my_module node not found under " << dt_root << "\n";
        return false;
    }
    if (!parse_reg_property(node_path, block.base, block.size)) {
        std::cerr << "FAIL: could not parse reg property on " << node_path << "\n";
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
    ~AxiLiteMap()
    {
        if (regs_ != nullptr) {
            munmap(const_cast<uint32_t*>(regs_), size_);
        }
        if (fd_ >= 0) {
            close(fd_);
        }
    }

    bool open_uio(const std::string& dev_path, size_t size)
    {
        size_ = size;
        fd_ = ::open(dev_path.c_str(), O_RDWR | O_SYNC);
        if (fd_ < 0) {
            std::cerr << "FAIL: open " << dev_path << ": "
                      << std::strerror(errno) << "\n";
            return false;
        }
        void* mapped = mmap(nullptr, size_, PROT_READ | PROT_WRITE, MAP_SHARED,
                            fd_, 0);
        if (mapped == MAP_FAILED) {
            std::cerr << "FAIL: mmap " << dev_path << ": "
                      << std::strerror(errno) << "\n";
            close(fd_);
            fd_ = -1;
            return false;
        }
        regs_ = reinterpret_cast<volatile uint32_t*>(mapped);
        return true;
    }

    bool open_devmem(uint64_t base, size_t size)
    {
        long page_size = sysconf(_SC_PAGESIZE);
        if (page_size <= 0 || (base % static_cast<uint64_t>(page_size)) != 0) {
            std::cerr << "FAIL: register base must be page aligned\n";
            return false;
        }
        size_ = size;
        fd_ = ::open("/dev/mem", O_RDWR | O_SYNC);
        if (fd_ < 0) {
            std::cerr << "FAIL: open /dev/mem: " << std::strerror(errno) << "\n";
            return false;
        }
        void* mapped = mmap(nullptr, size_, PROT_READ | PROT_WRITE, MAP_SHARED,
                            fd_, static_cast<off_t>(base));
        if (mapped == MAP_FAILED) {
            std::cerr << "FAIL: mmap: " << std::strerror(errno) << "\n";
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

void print_usage(const char* program)
{
    std::cout
        << "Usage: " << program << " [options]\n"
        << "Options:\n"
        << "  --device-tree <dir> Device tree root (default " << kDefaultDtRoot << ")\n"
        << "  --base <addr>       AXI-Lite base override (default: from device tree)\n"
        << "  --load <value>      Value loaded into the counter (default 0x1000)\n"
        << "  --iterations <n>    Number of counter reads to print (default "
        << kDefaultIterations << ")\n"
        << "  --delay-ms <n>      Delay between reads in milliseconds (default "
        << kDefaultDelayMs << ")\n"
        << "  --devmem            Force /dev/mem instead of the UIO device\n"
        << "  --help              Show this help\n";
}

} // namespace

int main(int argc, char** argv)
{
    std::string dt_root = kDefaultDtRoot;
    std::string base_text;
    uint64_t load_value = kDefaultLoad;
    uint64_t iterations = kDefaultIterations;
    uint64_t delay_ms = kDefaultDelayMs;
    bool force_devmem = false;

    for (int i = 1; i < argc; ++i) {
        std::string arg = argv[i];
        if (arg == "--help" || arg == "-h") {
            print_usage(argv[0]);
            return 0;
        } else if (arg == "--device-tree" && i + 1 < argc) {
            dt_root = argv[++i];
        } else if (arg == "--base" && i + 1 < argc) {
            base_text = argv[++i];
        } else if (arg == "--load" && i + 1 < argc) {
            if (!parse_u64(argv[++i], load_value) || load_value > 0xFFFFFFFFULL) {
                std::cerr << "FAIL: invalid --load value\n";
                return 2;
            }
        } else if (arg == "--iterations" && i + 1 < argc) {
            if (!parse_u64(argv[++i], iterations) ||
                iterations < 1 || iterations > 1000000) {
                std::cerr << "FAIL: invalid --iterations value\n";
                return 2;
            }
        } else if (arg == "--delay-ms" && i + 1 < argc) {
            if (!parse_u64(argv[++i], delay_ms) || delay_ms > 60000) {
                std::cerr << "FAIL: invalid --delay-ms value\n";
                return 2;
            }
        } else if (arg == "--devmem") {
            force_devmem = true;
        } else {
            std::cerr << "Unknown argument: " << arg << "\n";
            print_usage(argv[0]);
            return 2;
        }
    }

    RegisterBlock block;
    bool have_block = discover_register_block(dt_root, block);
    if (!base_text.empty()) {
        if (!parse_u64(base_text, block.base)) {
            std::cerr << "FAIL: invalid --base value: " << base_text << "\n";
            return 2;
        }
        have_block = true;
    }
    if (!have_block) {
        std::cerr << "FAIL: could not discover the register block from the device tree\n";
        return 1;
    }
    if (block.count <= kCounterIndex) {
        std::cerr << "FAIL: device tree reports " << block.count
                  << " registers; counter register index is " << kCounterIndex
                  << " (expected xlnx,num-regs >= 9)\n";
        return 1;
    }

    std::cout << ">>> my_module\n";
    std::cout << "    base=0x" << std::hex << block.base << std::dec
              << " count=" << block.count << "\n";
    if (!block.node_path.empty()) {
        std::cout << "    device tree node: " << block.node_path << "\n";
    }

    AxiLiteMap map;
    std::string uio_path;
    size_t uio_size = 0;
    bool opened = false;
    if (!force_devmem && find_uio_device(uio_path, uio_size)) {
        std::cout << "    backend: UIO " << uio_path << "\n";
        opened = map.open_uio(
            uio_path,
            static_cast<size_t>(std::max<uint64_t>(block.size, uio_size)));
    } else {
        if (!force_devmem) {
            std::cout << "    backend: /dev/mem (UIO device not found)\n";
        } else {
            std::cout << "    backend: /dev/mem (forced)\n";
        }
        opened = map.open_devmem(
            block.base,
            static_cast<size_t>(std::max<uint64_t>(block.size, 0x1000)));
    }
    if (!opened) {
        return 1;
    }

    uint32_t magic = map.read(0);
    if (magic != kRegMagic) {
        std::cerr << "FAIL: register magic 0x" << std::hex << magic
                  << " (expected 0x" << kRegMagic << ")\n" << std::dec;
        return 1;
    }

    map.write(kCounterIndex, static_cast<uint32_t>(load_value));
    std::atomic_thread_fence(std::memory_order_seq_cst);
    std::cout << "    loaded counter with 0x" << std::hex
              << static_cast<uint32_t>(load_value) << std::dec << "\n";

    bool ok = true;
    uint32_t previous = 0;
    for (uint64_t i = 0; i < iterations; ++i) {
        std::atomic_thread_fence(std::memory_order_seq_cst);
        uint32_t value = map.read(kCounterIndex);
        std::atomic_thread_fence(std::memory_order_seq_cst);
        std::cout << "    read[" << i << "] = 0x" << std::hex << value
                  << std::dec << " (" << value << ")\n";
        if (i > 0 && value == previous) {
            std::cerr << "FAIL: counter did not change between reads\n";
            ok = false;
        }
        previous = value;
        if (delay_ms > 0 && i + 1 < iterations) {
            usleep(static_cast<useconds_t>(delay_ms * 1000));
        }
    }

    if (!ok) {
        std::cerr << "RESULT: FAIL\n";
        return 1;
    }
    std::cout << "RESULT: PASS\n";
    return 0;
}

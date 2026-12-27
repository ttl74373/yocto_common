#include "my_module.hpp"  // pull in my_module C++ library declarations (constants, types, functions)

#include <cerrno>
#include <cstdint>
#include <cstdlib>
#include <cstring>
#include <fcntl.h>
#include <iostream>
#include <string>
#include <sys/ioctl.h>
#include <unistd.h>
#include <vector>

namespace {

constexpr const char* kDefaultDmaDev = "/dev/mpsoc_dma";
constexpr uint32_t kDefaultDmaBytes = 4096;

struct mpsoc_dma_loopback_req {
    uint64_t buf;
    uint32_t len;
    uint32_t status;
};

#define MPSOC_DMA_IOC_LOOPBACK _IOWR('M', 1, struct mpsoc_dma_loopback_req)

static_assert(sizeof(mpsoc_dma_loopback_req) == 16, "ioctl struct must stay 16 bytes");

bool test_axi_lite(const std::string& dt_root, std::string& reg_base_text,
                   uint64_t reg_count_override, bool force_devmem, bool& ok)
{
    using namespace mpsoc::my_module;  // drop the mpsoc::my_module:: prefix for library names used below

    std::cout << ">>> AXI-Lite write/read/verify test\n";
    RegisterBlock block;  // local my_module descriptor object; fields start with library defaults
    std::string error;  // output parameter: library writes a human-readable failure reason here
    bool dt_found = discover_register_block(dt_root, block, error);  // library finds DT node/reg/count and fills block by reference

    if (!reg_base_text.empty()) {
        if (!parse_u64(reg_base_text, block.base)) {  // my_module helper converts text to number into block.base
            std::cerr << "FAIL: invalid --reg-base value: " << reg_base_text << "\n";
            return false;
        }
        if (reg_count_override) {
            block.count = static_cast<uint32_t>(reg_count_override);
        }
    } else if (!dt_found) {
        std::cerr << "FAIL: " << error << "\n";
        ok = false;
        return false;
    } else if (reg_count_override) {
        block.count = static_cast<uint32_t>(reg_count_override);
    }

    std::cout << "    base=0x" << std::hex << block.base << std::dec
              << " count=" << block.count << "\n";
    if (dt_found) {
        std::cout << "    device tree node: " << block.node_path << "\n";
    }

    AxiLiteMap map;  // C++ object that owns the mapped AXI window and unmaps it automatically when it goes out of scope
    std::string backend;  // filled by open_for_block with which backend was used (UIO or /dev/mem)
    if (!map.open_for_block(block, force_devmem, error, &backend)) {  // library opens UIO (or /dev/mem fallback) and maps registers
        std::cerr << "FAIL: AXI-Lite map: " << error << "\n";
        return false;
    }
    std::cout << "    backend: " << backend << "\n";

    bool magic_ok = false;
    if (!selftest_register_block(map, block.count, magic_ok, error)) {  // library checks magic, scratch registers, and counter via map
        std::cerr << "FAIL: AXI-Lite selftest: " << error << "\n";
        return false;
    }
    std::cout << "    register block magic: 0x" << std::hex << kRegMagic  // library constant; printed in hex
              << " (OK)" << std::dec << "\n";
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
        << "  --device-tree <dir> Device tree root (default "
        << mpsoc::my_module::kDefaultDtRoot << ")\n"  // qualified library constant: avoids a using-directive in this helper
        << "  --reg-base <addr>   AXI-Lite base override (default: from device tree)\n"
        << "  --reg-count <n>     AXI-Lite register count override (default: DT or "
        << mpsoc::my_module::kDefaultRegCount << ")\n"  // qualified library constant: default register count from module metadata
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
    using namespace mpsoc::my_module;  // enables unqualified my_module library names in main()

    std::string dt_root = kDefaultDtRoot;  // default device-tree path from the module library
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
            if (!parse_u64(argv[++i], parsed) || parsed < 1 || parsed > 1024) {  // my_module helper: text to number
                std::cerr << "FAIL: invalid AXI-Lite register count\n";
                return 2;
            }
            reg_count_override = parsed;
        } else if (arg == "--dma-dev" && i + 1 < argc) {
            dma_dev = argv[++i];
        } else if (arg == "--size" && i + 1 < argc) {
            uint64_t parsed = 0;
            if (!parse_u64(argv[++i], parsed) || parsed > (1u << 20)) {  // my_module helper: text to number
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
        ok = test_axi_lite(dt_root, reg_base_text, reg_count_override,  // helper below wraps my_module discovery/mapping/selftest
                           force_devmem, ok) && ok;  // pass ok by reference so failures still propagate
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

#include <atomic>
#include <cerrno>
#include <cstdint>
#include <cstdlib>
#include <cstring>
#include <fcntl.h>
#include <iostream>
#include <string>
#include <sys/ioctl.h>
#include <sys/mman.h>
#include <unistd.h>
#include <vector>

namespace {

constexpr const char* kDefaultRegBase = "0x80020000";
constexpr const char* kDefaultDmaDev = "/dev/mpsoc_dma";
constexpr uint32_t kRegCount = 8;
constexpr uint32_t kRegMagic = 0x4D50534Fu; // "MPSO"
constexpr uint32_t kDefaultDmaBytes = 4096;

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

    bool open(uint64_t base, size_t size, std::string& error)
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

bool test_axi_lite(uint64_t reg_base, bool& magic_ok)
{
    std::cout << ">>> AXI-Lite write/read/verify test\n";
    std::cout << "    base=0x" << std::hex << reg_base << std::dec << "\n";

    AxiLiteMap map;
    std::string error;
    if (!map.open(reg_base, 0x1000, error)) {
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
    for (uint32_t index = 1; index < kRegCount; ++index) {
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
        << "  --reg-base <addr>   AXI-Lite register block base (default " << kDefaultRegBase << ")\n"
        << "  --dma-dev <path>    DMA helper device (default " << kDefaultDmaDev << ")\n"
        << "  --size <bytes>      DMA loopback size in bytes (default " << kDefaultDmaBytes << ")\n"
        << "  --axi-only          Run only the AXI-Lite test\n"
        << "  --dma-only          Run only the AXI-DMA loopback test\n"
        << "  --help              Show this help\n";
}

} // namespace

int main(int argc, char** argv)
{
    std::string reg_base_text = kDefaultRegBase;
    std::string dma_dev = kDefaultDmaDev;
    uint64_t dma_bytes = kDefaultDmaBytes;
    bool run_axi = true;
    bool run_dma = true;

    for (int i = 1; i < argc; ++i) {
        std::string arg = argv[i];
        if (arg == "--help" || arg == "-h") {
            print_usage(argv[0]);
            return 0;
        } else if (arg == "--reg-base" && i + 1 < argc) {
            reg_base_text = argv[++i];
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
        } else if (arg == "selftest") {
            // Default behavior already runs the complete selftest.
        } else {
            std::cerr << "Unknown argument: " << arg << "\n";
            print_usage(argv[0]);
            return 2;
        }
    }

    uint64_t reg_base = 0;
    if (!parse_u64(reg_base_text, reg_base)) {
        std::cerr << "FAIL: invalid --reg-base value: " << reg_base_text << "\n";
        return 2;
    }

    bool ok = true;
    if (run_axi) {
        bool magic_ok = false;
        ok = test_axi_lite(reg_base, magic_ok) && ok;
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

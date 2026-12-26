// Shared thin CLI implementation for module demo apps.

#include "module_cli.hpp"

#include <atomic>
#include <cstdint>
#include <iostream>
#include <string>
#include <unistd.h>

namespace mpsoc::module_cli {
namespace {

constexpr uint64_t kDefaultLoad = 0x00001000u;
constexpr uint64_t kDefaultIterations = 10;
constexpr uint64_t kDefaultDelayMs = 100;

void print_usage(const char* program)
{
    std::cout
        << "Usage: " << program << " [options]\n"
        << "Options:\n"
        << "  --device-tree <dir> Device tree root (default "
        << kDefaultDtRoot << ")\n"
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

int run(int argc, char** argv, const ModuleConfig& config,
        const char* display_name)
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
    std::string error;
    bool have_block = discover_register_block(config, dt_root, block, error);
    if (!base_text.empty()) {
        if (!parse_u64(base_text, block.base)) {
            std::cerr << "FAIL: invalid --base value: " << base_text << "\n";
            return 2;
        }
        have_block = true;
    }
    if (!have_block) {
        std::cerr << "FAIL: " << error << "\n";
        return 1;
    }
    if (config.counter_index >= 0 &&
        block.count <= static_cast<uint32_t>(config.counter_index)) {
        std::cerr << "FAIL: device tree reports " << block.count
                  << " registers; counter register index is "
                  << config.counter_index << " (expected xlnx,num-regs >= "
                  << (config.counter_index + 1) << ")\n";
        return 1;
    }

    std::cout << ">>> " << display_name << "\n";
    std::cout << "    base=0x" << std::hex << block.base << std::dec
              << " count=" << block.count << "\n";
    if (!block.node_path.empty()) {
        std::cout << "    device tree node: " << block.node_path << "\n";
    }

    AxiLiteMap map;
    std::string backend;
    if (!map.open_for_block(config, block, force_devmem, error, &backend)) {
        std::cerr << "FAIL: " << error << "\n";
        return 1;
    }
    std::cout << "    backend: " << backend << "\n";

    uint32_t magic = map.read(0);
    if (magic != config.reg_magic) {
        std::cerr << "FAIL: register magic 0x" << std::hex << magic
                  << " (expected 0x" << config.reg_magic << ")\n" << std::dec;
        return 1;
    }

    if (config.counter_index < 0) {
        std::cout << "RESULT: PASS\n";
        return 0;
    }
    const uint32_t counter = static_cast<uint32_t>(config.counter_index);

    map.write(counter, static_cast<uint32_t>(load_value));
    std::atomic_thread_fence(std::memory_order_seq_cst);
    std::cout << "    loaded counter with 0x" << std::hex
              << static_cast<uint32_t>(load_value) << std::dec << "\n";

    bool ok = true;
    uint32_t previous = 0;
    for (uint64_t i = 0; i < iterations; ++i) {
        std::atomic_thread_fence(std::memory_order_seq_cst);
        uint32_t value = map.read(counter);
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

} // namespace mpsoc::module_cli

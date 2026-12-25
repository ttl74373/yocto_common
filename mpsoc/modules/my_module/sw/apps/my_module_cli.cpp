// Thin command-line demo app for the my_module AXI-Lite register block.
//
// This file handles only user-facing behavior: parsing command-line options,
// printing values, and deciding PASS/FAIL. The reusable hardware access code
// lives in sw/cpp/my_module.cpp; "my_module.hpp" declares its functions.
//
// Build: this app and the library are compiled/linked together into the
// /usr/bin/my_module executable.

#include "my_module.hpp"

#include <atomic>
#include <cstdint>
#include <iostream>
#include <string>
#include <unistd.h>

// Private helpers and defaults for this file.
namespace {

// constexpr means "compile-time constant"; these are the defaults shown by --help.
constexpr uint64_t kDefaultLoad = 0x00001000u;
constexpr uint64_t kDefaultIterations = 10;
constexpr uint64_t kDefaultDelayMs = 100;

void print_usage(const char* program)
{
    std::cout
        << "Usage: " << program << " [options]\n"
        << "Options:\n"
        << "  --device-tree <dir> Device tree root (default "
        << mpsoc::my_module::kDefaultDtRoot << ")\n"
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

// main() is the program entry point. argc is the number of command-line
// arguments and argv is an array of C strings: argv[0] is the program name,
// argv[1]..argv[argc-1] are the options passed by the user.
int main(int argc, char** argv)
{
    // Bring the library's names into scope so we can write RegisterBlock
    // instead of mpsoc::my_module::RegisterBlock.
    using namespace mpsoc::my_module;

    // Local variables holding option values; initialized to defaults.
    std::string dt_root = kDefaultDtRoot;
    std::string base_text;
    uint64_t load_value = kDefaultLoad;
    uint64_t iterations = kDefaultIterations;
    uint64_t delay_ms = kDefaultDelayMs;
    bool force_devmem = false;

    // Loop over each command-line argument. If an option takes a value,
    // ++i consumes the next argument too (for example --load 0x1000).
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

    // Ask the library to find the register block in the device tree.
    // "block" is filled in by discover_register_block().
    RegisterBlock block;
    std::string error;
    bool have_block = discover_register_block(dt_root, block, error);
    // Optional manual base-address override for debugging old device trees.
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

    // Create a mapper object and open the hardware registers through UIO or
    // /dev/mem. The "&backend" passes a pointer so the library can fill in the
    // human-readable backend description.
    AxiLiteMap map;
    std::string backend;
    if (!map.open_for_block(block, force_devmem, error, &backend)) {
        std::cerr << "FAIL: " << error << "\n";
        return 1;
    }
    std::cout << "    backend: " << backend << "\n";

    // Register 0 is read-only magic; if it does not match, the PL bitstream
    // and device tree are probably mismatched.
    uint32_t magic = map.read(0);
    if (magic != kRegMagic) {
        std::cerr << "FAIL: register magic 0x" << std::hex << magic
                  << " (expected 0x" << kRegMagic << ")\n" << std::dec;
        return 1;
    }

    // Load the counter, flush memory operations, then print counter reads.
    map.write(kCounterIndex, static_cast<uint32_t>(load_value));
    std::atomic_thread_fence(std::memory_order_seq_cst);
    for (int k=0;k<10;k++) {
        std::cout << "    Hello world!\n";
    }
    std::cout << "    loaded counter with 0x" << std::hex
              << static_cast<uint32_t>(load_value) << std::dec << "\n";

    // Read the counter "iterations" times. It must change between reads,
    // otherwise report failure. usleep() waits in microseconds.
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

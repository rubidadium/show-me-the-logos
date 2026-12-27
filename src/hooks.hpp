#pragma once
#include <windows.h>
#include <array>
#include <cstdint>
#include <cstddef>

namespace replay {
constexpr size_t kArenaSize = 0x3000; // RX code, RW counters/pointers, RO unwind tables
constexpr uint32_t kImageSize = 184995840;
// Tequila's native renderer runs a converted copy of the same build: the code
// is unchanged at the same RVAs, but appended sections make the image larger.
constexpr uint32_t kNativeImageSize = 185020416;
constexpr bool known_size(uint64_t size) noexcept { return size==kImageSize || size==kNativeImageSize; }
constexpr uint32_t kTimestamp = 0x6af783d4;
constexpr uint8_t kPrologue[] = {
    0x41,0x57,0x41,0x56,0x41,0x55,0x41,0x54,0x56,0x57,0x55,0x53,
    0x48,0x81,0xec,0xc8,0x05,0,0,0xc5,0xf8,0x29,0xb4,0x24,0xb0,0x05,0,0};
// The exact frame above: XMM6 at +5B0, local frame 5C8, then eight saved GPRs.
constexpr uint8_t kParentCodes[] = {
    0,0x68,0x5b,0, 0,0x01,0xb9,0,
    0,0x30,0,0x50,0,0x70,0,0x60,0,0xc0,0,0xd0,0,0xe0,0,0xf0};
struct Patch {
    uint32_t rva{}, stub{};
    uint8_t size{};
    std::array<uint8_t,10> original{}, replacement{};
};
using Patches = std::array<Patch,5>;
bool read(uintptr_t address, void* out, size_t size) noexcept;
bool rel32(uintptr_t next, uintptr_t target, int32_t& out) noexcept;
bool make_patches(uintptr_t image, uintptr_t arena, Patches& patches) noexcept;
bool validate(uintptr_t image, const Patches& patches) noexcept;
bool validate_image(uintptr_t image, uint64_t size, uint32_t timestamp) noexcept;
uint8_t* allocate_near(uintptr_t image) noexcept;
bool prepare_arena(uint8_t* arena, uintptr_t image) noexcept;
// No heap, logging, C++ callbacks or loader operations while threads are paused.
// injected_failure is used only by the synthetic rollback test.
enum class Install { ok, busy, mismatch, failed };
Install install(uintptr_t image, const Patches& patches, int injected_failure = -1) noexcept;
uint32_t counter(const uint8_t* arena, unsigned offset) noexcept;
}

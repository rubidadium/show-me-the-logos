#include "hooks.hpp"
#include "stubs_generated.hpp"
#include <cstdio>
#include <cstring>

extern "C" uint64_t run_site(void*, unsigned, int, unsigned);

int main() {
    // Reserve only the two pages that contain the decisions and destinations.
    auto* pages = static_cast<uint8_t*>(VirtualAlloc(nullptr, 0x5000,
        MEM_RESERVE | MEM_COMMIT, PAGE_READWRITE));
    if (!pages) return 2;
    const auto image = uintptr_t(pages) - 0x03cb9000;
    auto* arena = pages + 0x2000;
    replay::Patches patches{};
    if (!replay::make_patches(image, uintptr_t(arena), patches) ||
        !replay::prepare_arena(arena, image)) return 2;
    for (const auto& p : patches)
        std::memcpy(reinterpret_cast<void*>(image + p.rva), p.replacement.data(), p.size);

    enum Destination : uint8_t { Name = 1, Speed, Mark, Logo, Defer };
    auto target = [&](unsigned offset, Destination id) {
        const uint8_t result[] = {0xb8, id, 0, 0, 0, 0xc3}; // mov eax,id / ret
        std::memcpy(pages + offset, result, sizeof result);
    };
    target(0x10ce, Name);
    target(0x1114, Speed);
    target(0xf76, Mark);
    target(0xf9a, Logo);
    target(0x1185, Defer);
    DWORD old{};
    if (!VirtualProtect(pages, 0x2000, PAGE_EXECUTE_READ, &old) ||
        !FlushInstructionCache(GetCurrentProcess(), pages, 0x2000)) return 2;

    constexpr unsigned entry = 0x10bf, recheck = 0xf67, speed = 0x117c;
    constexpr unsigned a = 0x66a2e17c, b = 0xaffb0292, c = 0xcafe;
    int failures = 0;
    auto check = [&](unsigned site, unsigned hash, int known, unsigned velocity,
                     Destination expected, unsigned last) {
        const auto got = run_site(pages + site, hash, known, velocity);
        const auto finalHash = site == speed && velocity <= 40 ? 0x12345678u : hash;
        if (unsigned(got) != expected || (got >> 32) != finalHash ||
            replay::counter(arena, stub::last_district) != last) {
            std::printf("Failed at %x, hash %x, state %d, speed %u, result %llx\n",
                        site, hash, known, velocity, got);
            ++failures;
        }
    };
    check(entry, a, 1, 0, Speed, a);
    check(speed, a, 1, 40, Logo, a);
    for (int i = 0; i < 3; ++i) {
        check(entry, 99, -1, 0, Name, a);
        check(entry, 0, -1, 0, Name, a);
        check(entry, a, 1, 0, Name, a);
    }
    check(entry, b, 1, 0, Speed, b);
    check(speed, b, 1, 41, Name, b);
    check(entry, b, 1, 0, Name, b);
    check(entry, a, 1, 0, Speed, a);
    check(speed, a, 1, 20, Logo, a);
    check(entry, c, 0, 0, Speed, c);
    check(speed, c, 0, 50, Defer, c);
    check(recheck, c, 0, 0, Mark, c);
    check(entry, c, 1, 0, Name, c);
    check(recheck, 99, -1, 0, Name, c);
    check(recheck, b, 1, 0, Logo, b);
    check(recheck, b, 1, 0, Name, b);
    check(entry, b, 0, 0, Speed, b);
    check(speed, b, 0, 40, Mark, b);
    return failures ? 1 : 0;
}

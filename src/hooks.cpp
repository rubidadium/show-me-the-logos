#include "hooks.hpp"
#include "stubs_generated.hpp"
#include "hook_memory.hpp"
#include <algorithm>
#include <cstring>
#include <limits>

namespace replay {
namespace {
// Original 1.0.2.1 replay region: cleanup/exit, record lookup, discovery
// decisions, notification presentation and speed/defer paths. Includes all
// five patch sites and their in-function continuation targets. There are no
// PE base relocations in this range; appended sections do not affect it.
constexpr uint32_t kReplayBegin = 0x03cb9ece;
constexpr uint32_t kReplayEnd = 0x03cba196;
constexpr uint64_t kReplayFingerprint = 0xae96b16c43681e38ULL;

bool executable_range(uintptr_t address, size_t length) noexcept {
    if (address>UINTPTR_MAX-length) return false;
    const auto end=address+length;
    while (address<end) {
        MEMORY_BASIC_INFORMATION m{};
        if (!VirtualQuery(reinterpret_cast<void*>(address),&m,sizeof(m)) ||
            m.State!=MEM_COMMIT || (m.Protect&(PAGE_GUARD|PAGE_NOACCESS)) ||
            !(m.Protect&(PAGE_EXECUTE|PAGE_EXECUTE_READ|PAGE_EXECUTE_READWRITE|PAGE_EXECUTE_WRITECOPY))) return false;
        const auto region=uintptr_t(m.BaseAddress);
        if (region>address || region>UINTPTR_MAX-m.RegionSize) return false;
        const auto next=region+m.RegionSize;
        if (next<=address) return false;
        address=next;
    }
    return true;
}

bool validate_replay_region(uintptr_t image) noexcept {
    if (!image || image>UINTPTR_MAX-kReplayEnd) return false;
    std::array<uint8_t,kReplayEnd-kReplayBegin> code{};
    if (!executable_range(image+kReplayBegin,code.size()) ||
        !read(image+kReplayBegin,code.data(),code.size())) return false;
    // FNV-1a detects accidental changes in the original instructions, including
    // changes at nearby branches that the per-site checks would miss.
    uint64_t hash=0xcbf29ce484222325ULL;
    for (const auto byte:code) {
        hash^=byte;
        hash*=0x100000001b3ULL;
    }
    return hash==kReplayFingerprint;
}
}

bool read(uintptr_t address, void* out, size_t size) noexcept {
    SIZE_T done{};
    return ReadProcessMemory(GetCurrentProcess(), reinterpret_cast<void*>(address), out, size, &done) && done == size;
}
bool rel32(uintptr_t next, uintptr_t target, int32_t& out) noexcept {
    if (target >= next) {
        if (target - next > INT32_MAX) return false;
        out = static_cast<int32_t>(target-next);
    } else {
        if (next-target > uint64_t(INT32_MAX)+1) return false;
        out = static_cast<int32_t>(-static_cast<int64_t>(next-target));
    }
    return true;
}
bool make_patches(uintptr_t image, uintptr_t arena, Patches& p) noexcept {
    p = {{
        {0x03cb9f4c,stub::stub_a,8,{0x41,0x8a,0x6f,0x10,0x40,0x80,0xe5,1}},
        {0x03cb9f88,stub::stub_b,5,{0xe8,0x53,0x6c,0x75,0xfc}},
        {0x03cba0b9,stub::stub_c,6,{0x0f,0x84,0x0f,0xfe,0xff,0xff}},
        {0x03cba185,stub::stub_d,6,{0x8b,0x05,0xb5,0x4d,0xf0,6}},
        {0x03cba0ce,stub::stub_e,10,{0xc7,0x81,0xf8,0x13,0,0,0,0,0,0}}
    }};
    for (size_t i=0; i<p.size(); ++i) {
        auto& s=p[i]; int32_t displacement{};
        if (!rel32(image+s.rva+5, arena+s.stub, displacement)) return false;
        s.replacement.fill(0x90); s.replacement[0]=i==1 ? 0xe8 : 0xe9;
        std::memcpy(s.replacement.data()+1,&displacement,4);
    }
    int32_t original{}; std::memcpy(&original,p[1].original.data()+1,4);
    return int64_t(p[1].rva)+5+original == 0x00410be0;
}
bool validate(uintptr_t image, const Patches& patches) noexcept {
    if (!validate_replay_region(image)) return false;
    for (const auto& s:patches) {
        std::array<uint8_t,10> bytes{};
        if (!read(image+s.rva,bytes.data(),s.size) ||
            std::memcmp(bytes.data(),s.original.data(),s.size)) return false;
        MEMORY_BASIC_INFORMATION m{};
        if (!VirtualQuery(reinterpret_cast<void*>(image+s.rva),&m,sizeof(m)) ||
            m.State!=MEM_COMMIT || (m.Protect&(PAGE_GUARD|PAGE_NOACCESS)) ||
            !(m.Protect&(PAGE_EXECUTE|PAGE_EXECUTE_READ|PAGE_EXECUTE_READWRITE|PAGE_EXECUTE_WRITECOPY))) return false;
    }
    return true;
}
bool validate_image(uintptr_t image, uint64_t size, uint32_t timestamp) noexcept {
    // PE32+ SizeOfImage is a DWORD. Accept larger images of the same build,
    // provided the host and PE header agree and every other check passes.
    if (!image || size<kMinImageSize || size>UINT32_MAX ||
        timestamp!=kTimestamp || image>UINTPTR_MAX-size) return false;
    IMAGE_DOS_HEADER dos{}; IMAGE_NT_HEADERS64 nt{};
    if (!read(image,&dos,sizeof(dos)) || dos.e_magic!=IMAGE_DOS_SIGNATURE ||
        dos.e_lfanew<0 || dos.e_lfanew>0x100000 ||
        !read(image+dos.e_lfanew,&nt,sizeof(nt)) || nt.Signature!=IMAGE_NT_SIGNATURE ||
        nt.FileHeader.Machine!=IMAGE_FILE_MACHINE_AMD64 || nt.FileHeader.TimeDateStamp!=timestamp ||
        nt.OptionalHeader.Magic!=IMAGE_NT_OPTIONAL_HDR64_MAGIC || nt.OptionalHeader.SizeOfImage!=size) return false;
    uint8_t prologue[sizeof(kPrologue)]{};
    if (!read(image+0x03cb9800,prologue,sizeof(prologue)) || std::memcmp(prologue,kPrologue,sizeof(prologue))) return false;
    // Verify the real unwind recipe before using its equivalent in the stubs.
    // Reject EH handlers/chained frames rather than silently lose unwind behavior.
    const auto& dir=nt.OptionalHeader.DataDirectory[IMAGE_DIRECTORY_ENTRY_EXCEPTION];
    if (nt.OptionalHeader.NumberOfRvaAndSizes<=IMAGE_DIRECTORY_ENTRY_EXCEPTION ||
        dir.VirtualAddress>=size || dir.Size>size-dir.VirtualAddress || dir.Size%sizeof(RUNTIME_FUNCTION)) return false;
    for (uint32_t off=0; off<dir.Size; off+=sizeof(RUNTIME_FUNCTION)) {
        RUNTIME_FUNCTION f{};
        if (!read(image+dir.VirtualAddress+off,&f,sizeof(f))) return false;
        if (f.BeginAddress!=0x03cb9800) continue;
        if (f.EndAddress<0x03cba196 || f.UnwindData>size-64) return false;
        uint8_t u[64]{};
        if (!read(image+f.UnwindData,u,sizeof(u)) || u[0]!=1 || u[3]!=0 || u[2]!=12) return false;
        // Strip only CodeOffset fields; the operand slots are not instructions.
        for (unsigned i: {0u,2u,4u,5u,6u,7u,8u,9u,10u,11u}) u[4+i*2]=0;
        return !std::memcmp(u+4,kParentCodes,sizeof(kParentCodes));
    }
    return false;
}
uint8_t* allocate_near(uintptr_t image) noexcept {
    SYSTEM_INFO sys{}; GetSystemInfo(&sys);
    const auto gran=uintptr_t(sys.dwAllocationGranularity);
    const uintptr_t center=(image+0x03cb9f4c)&~(gran-1);
    // Walk free regions rather than making 32768 failed allocations.
    uintptr_t pos=center>0x7ffe0000 ? center-0x7ffe0000 : gran;
    const uintptr_t hi=std::min(center+0x7ffe0000,uintptr_t(sys.lpMaximumApplicationAddress)-kArenaSize);
    while (pos<hi) {
        MEMORY_BASIC_INFORMATION m{};
        if (!VirtualQuery(reinterpret_cast<void*>(pos),&m,sizeof(m))) break;
        uintptr_t next=uintptr_t(m.BaseAddress)+m.RegionSize;
        uintptr_t candidate=(pos+gran-1)&~(gran-1);
        if (m.State==MEM_FREE && candidate<hi && next>=candidate+kArenaSize) {
            Patches p{};
            if (make_patches(image,candidate,p)) {
                auto* ptr=static_cast<uint8_t*>(VirtualAlloc(reinterpret_cast<void*>(candidate),kArenaSize,MEM_RESERVE|MEM_COMMIT,PAGE_READWRITE));
                if (ptr) return ptr;
            }
        }
        if (next<=pos) break;
        pos=next;
    }
    return nullptr;
}
bool prepare_arena(uint8_t* arena, uintptr_t image) noexcept {
    std::memset(arena,0,kArenaSize);
    std::memcpy(arena,stub::code,sizeof(stub::code));
    const std::pair<unsigned,uint32_t> pointers[] = {
        {stub::a_resume,0x03cb9f54},{stub::setter,0x00410be0},
        {stub::c_exit,0x03cb9ece},{stub::c_resume,0x03cba0bf},
        {stub::timer_ptr,0x0abbef40},{stub::d_resume,0x03cba18b},{stub::e_resume,0x03cba0d8}};
    for (auto [off,rva]:pointers) { uintptr_t ptr=image+rva; std::memcpy(arena+off,&ptr,8); }
    *reinterpret_cast<uint32_t*>(arena+stub::enabled)=1;
    // Fixed full-frame unwind recipes per stack-depth interval. No stub calls C++.
    // Each recipe first discards the stub's transient pushes, then unwinds the
    // original geographical function (B unwinds only its own CALL frame).
    constexpr size_t count=std::size(stub::unwind_regions);
    auto* table=reinterpret_cast<RUNTIME_FUNCTION*>(arena+0x2000);
    unsigned cursor=0x2000+unsigned(count*sizeof(RUNTIME_FUNCTION));
    for (size_t i=0;i<count;++i) {
        const auto& r=stub::unwind_regions[i];
        cursor=(cursor+3)&~3u;
        table[i]={r.begin,r.end,cursor};
        auto* u=arena+cursor;
        u[0]=1; u[1]=0; u[2]=uint8_t((r.stack?1:0)+(r.parent?13:0)); u[3]=0;
        unsigned n=4;
        if (r.stack) { u[n++]=0; u[n++]=uint8_t(((r.stack/8-1)<<4)|2); }
        if (r.parent) {
            // SAVE_XMM offsets are relative to the establisher RSP, before
            // ALLOC unwind operations. A PUSHF can make this unaligned, so
            // use the FAR form with an unscaled byte offset.
            u[n++]=0; u[n++]=0x69;
            uint32_t save=0x5b0+r.stack; std::memcpy(u+n,&save,4); n+=4;
            std::memcpy(u+n,kParentCodes+4,sizeof(kParentCodes)-4); n+=sizeof(kParentCodes)-4;
        }
        cursor+=n;
    }
    if (cursor>kArenaSize) return false;
    DWORD old{};
    if (!VirtualProtect(arena,0x1000,PAGE_EXECUTE_READ,&old) ||
        !VirtualProtect(arena+0x2000,0x1000,PAGE_READONLY,&old) ||
        !FlushInstructionCache(GetCurrentProcess(),arena,0x1000)) return false;
    return RtlAddFunctionTable(table,DWORD(count),DWORD64(arena))!=FALSE;
}
Install install(uintptr_t image,const Patches& patches,int injected_failure) noexcept {
    // Stack walking may consult OS/loader metadata, so do this before suspension.
    void* frames[64]{};
    const auto frameCount=CaptureStackBackTrace(0,64,frames,nullptr);
    for (USHORT i=0;i<frameCount;++i) {
        const auto pc=uintptr_t(frames[i]);
        if (pc>=image+0x03cb9800 && pc<image+0x03cba196) return Install::busy;
    }
    vise::core::hook_memory::OtherThreadsSuspended suspended;
    if (!suspended.suspend()) return Install::busy;
    // Also avoid starting between A and B with a stale local BPL. Retry later.
    if (suspended.any_inside(image+0x03cb9800,image+0x03cba196)) return Install::busy;
    if (!validate(image,patches)) return Install::mismatch;
    struct Page { void* address{}; DWORD protection{}; bool writable{}; };
    std::array<Page,5> pages{}; unsigned pageCount=0;
    SYSTEM_INFO sys{}; GetSystemInfo(&sys);
    for (const auto& p:patches) {
        void* address=reinterpret_cast<void*>((image+p.rva)&~(uintptr_t(sys.dwPageSize)-1));
        bool known=false; for (unsigned i=0;i<pageCount;++i) if (pages[i].address==address) known=true;
        if (!known) pages[pageCount++].address=address;
    }
    bool ok=true, protectionFailure=false; unsigned written=0;
    for (unsigned i=0;i<pageCount;++i) {
        auto& p=pages[i];
        if (!VirtualProtect(p.address,sys.dwPageSize,PAGE_EXECUTE_READWRITE,&p.protection)) { ok=false; break; }
        p.writable=true;
    }
    if (ok) for (const auto& p:patches) {
        if (int(written)==injected_failure) { ok=false; break; }
        std::memcpy(reinterpret_cast<void*>(image+p.rva),p.replacement.data(),p.size); ++written;
    }
    if (ok) ok=FlushInstructionCache(GetCurrentProcess(),reinterpret_cast<void*>(image+0x03cb9f4c),0x240)!=FALSE;
    // Restore protections before releasing a single thread. On a restoration
    // failure reacquire writable pages and roll back the entire transaction.
    for (unsigned i=0;i<pageCount;++i) if (pages[i].writable) {
        DWORD ignored{};
        if (!VirtualProtect(pages[i].address,sys.dwPageSize,pages[i].protection,&ignored)) { ok=false; protectionFailure=true; }
    }
    if (!ok && written) {
        bool recovered=true;
        for (unsigned i=0;i<pageCount;++i) if (pages[i].writable) {
            DWORD ignored{};
            if (!VirtualProtect(pages[i].address,sys.dwPageSize,PAGE_EXECUTE_READWRITE,&ignored)) recovered=false;
        }
        if (recovered) {
            for (unsigned i=0;i<written;++i) {
                const auto& p=patches[i]; std::memcpy(reinterpret_cast<void*>(image+p.rva),p.original.data(),p.size);
            }
            recovered=FlushInstructionCache(GetCurrentProcess(),reinterpret_cast<void*>(image+0x03cb9f4c),0x240)!=FALSE;
        }
        for (unsigned i=0;i<pageCount;++i) if (pages[i].writable) {
            DWORD ignored{};
            if (!VirtualProtect(pages[i].address,sys.dwPageSize,pages[i].protection,&ignored)) recovered=false;
        }
        // Never resume the game with an indeterminate half-installed patch.
        if (!recovered) RaiseFailFastException(nullptr,nullptr,0);
    }
    if (!written && protectionFailure) {
        // A protection acquisition failed before publication. No bytes changed,
        // but every page we did acquire must still recover its original mode.
        bool recovered=true;
        for (unsigned i=0;i<pageCount;++i) if (pages[i].writable) {
            DWORD ignored{};
            if (!VirtualProtect(pages[i].address,sys.dwPageSize,pages[i].protection,&ignored)) recovered=false;
        }
        if (!recovered) RaiseFailFastException(nullptr,nullptr,0);
    }
    return ok?Install::ok:Install::failed;
}
uint32_t counter(const uint8_t* arena,unsigned offset) noexcept {
    // Aligned x64 32-bit loads; counters are approximate concurrent snapshots.
    return *reinterpret_cast<const volatile uint32_t*>(arena+offset);
}
}

#include "hooks.hpp"
#include "stubs_generated.hpp"
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <fstream>
#include <string>
#include <vector>

#define CHECK(x) do { if (!(x)) { std::fprintf(stderr,"FAIL line %d: %s\n",__LINE__,#x); std::exit(1); } } while(0)
struct Context {
    void* entry{}; void* record{}; uint32_t hash{},padding{};
    uint64_t flags=0x246,rax{},rbp{},out_flags{},stack_delta{},rcx{},rdx{},r8{},r9{},rbx{},r15{},input_rcx{};
};
extern "C" void run_stub(Context*);
extern "C" void stub_return(),setter_return(),branch_taken(),branch_pass();
void pointer(uint8_t* arena,unsigned off,void* value) { std::memcpy(arena+off,&value,8); }
void unwind_tests(uint8_t* arena) {
    alignas(16) uint64_t stack[512]{};
    for (const auto& r:stub::unwind_regions) {
        std::memset(stack,0,sizeof(stack));
        auto frame=uintptr_t(stack+32);
        const uintptr_t returnAddress=0x123456789abcdef0;
        if (r.parent) {
            // Low-to-high save order at RSP+5C8: RBX RBP RDI RSI R12 R13 R14 R15.
            for (unsigned j=0;j<8;++j) *reinterpret_cast<uint64_t*>(frame+0x5c8+j*8)=0x100+j;
            *reinterpret_cast<uint64_t*>(frame+0x5c8+64)=returnAddress;
            *reinterpret_cast<uint64_t*>(frame+0x5b0)=0x1234;
            *reinterpret_cast<uint64_t*>(frame+0x5b8)=0x5678;
        } else *reinterpret_cast<uint64_t*>(frame)=returnAddress;
        // Test every instruction boundary, including pushes, pops and tails.
        for (unsigned ip:stub::instructions) {
            if(ip<r.begin || ip>=r.end) continue;
            CONTEXT c{}; c.ContextFlags=CONTEXT_ALL;
            c.Rsp=frame-r.stack; c.Rip=uintptr_t(arena)+ip;
            DWORD64 base{}; auto* function=RtlLookupFunctionEntry(c.Rip,&base,nullptr);
            CHECK(function && base==uintptr_t(arena));
            void* handlerData{}; DWORD64 establisher{};
            RtlVirtualUnwind(UNW_FLAG_NHANDLER,base,c.Rip,function,&c,&handlerData,&establisher,nullptr);
            if(c.Rip!=returnAddress) std::fprintf(stderr,"RIP unwind ip=%X depth=%u got=%llX RSP=%llX expected=%llX\n",ip,r.stack,c.Rip,c.Rsp,frame);
            CHECK(c.Rip==returnAddress);
            CHECK(c.Rsp==frame+(r.parent?0x610:8));
            if (r.parent) {
                CHECK(c.Rbx==0x100 && c.Rbp==0x101 && c.Rdi==0x102 && c.Rsi==0x103);
                CHECK(c.R12==0x104 && c.R13==0x105 && c.R14==0x106 && c.R15==0x107);
                if(c.Xmm6.Low!=0x1234 || c.Xmm6.High!=0x5678) std::fprintf(stderr,"XMM unwind ip=%X depth=%u got=%llX/%llX\n",ip,r.stack,c.Xmm6.Low,c.Xmm6.High);
                CHECK(c.Xmm6.Low==0x1234 && c.Xmm6.High==0x5678);
            }
        }
    }
}
int main() {
    std::setvbuf(stdout,nullptr,_IONBF,0);
    SetUnhandledExceptionFilter([](EXCEPTION_POINTERS* e)->LONG {
        std::fprintf(stderr,"Exception %08lX at %p RSP=%llX info=%llX/%llX\n",e->ExceptionRecord->ExceptionCode,
            e->ExceptionRecord->ExceptionAddress,e->ContextRecord->Rsp,
            e->ExceptionRecord->ExceptionInformation[0],e->ExceptionRecord->ExceptionInformation[1]);
        return EXCEPTION_EXECUTE_HANDLER;
    });
    std::puts("rel32 and arena");
    int32_t displacement{};
    CHECK(replay::rel32(0x100000000,0x17fffffff,displacement) && displacement==INT32_MAX);
    CHECK(replay::rel32(0x100000000,0x80000000,displacement) && displacement==INT32_MIN);
    CHECK(!replay::rel32(0x100000000,0x180000000,displacement));
    CHECK(!replay::rel32(0x100000000,0x7fffffff,displacement));
    auto* arena=static_cast<uint8_t*>(VirtualAlloc(nullptr,replay::kArenaSize,MEM_RESERVE|MEM_COMMIT,PAGE_READWRITE));
    CHECK(arena && replay::prepare_arena(arena,0));
    std::printf("arena %p\n",arena);
    pointer(arena,stub::a_resume,reinterpret_cast<void*>(&stub_return));
    pointer(arena,stub::setter,reinterpret_cast<void*>(&setter_return));
    pointer(arena,stub::c_exit,reinterpret_cast<void*>(&branch_taken));
    pointer(arena,stub::c_resume,reinterpret_cast<void*>(&branch_pass));
    pointer(arena,stub::d_resume,reinterpret_cast<void*>(&stub_return));
    pointer(arena,stub::e_resume,reinterpret_cast<void*>(&stub_return));
    uint32_t timer=0xabcdef12; pointer(arena,stub::timer_ptr,&timer);
    std::ifstream input(PROJECT_ROOT "/src/district_hashes.txt");
    std::vector<uint32_t> hashes; std::string line;
    while (std::getline(input,line)) if (!line.empty()) hashes.push_back(uint32_t(std::stoul(line,nullptr,16)));
    CHECK(hashes.size()==48);
    hashes.push_back(0x98d3a2e8); hashes.push_back(0); hashes.push_back(UINT32_MAX);
    alignas(16) uint8_t record[0x1410]{};
    std::puts("execution matrix");
    for (unsigned enabled: {0u,1u}) for (auto hash:hashes) for (unsigned bit: {0u,1u}) {
        *reinterpret_cast<uint32_t*>(arena+stub::enabled)=enabled;
        record[0x10]=uint8_t(0xa0|bit);
        bool replay=enabled && bit && hash!=0x98d3a2e8 && hash!=0 && hash!=UINT32_MAX;
        for (unsigned entry: {stub::stub_a,stub::stub_b}) {
            Context c{}; c.entry=arena+entry; c.record=record; c.hash=hash;
            run_stub(&c);
            CHECK(record[0x10]==(0xa0|bit)); CHECK(c.stack_delta==0);
            CHECK(c.rbx==hash && c.r15==uintptr_t(record));
            CHECK(c.rcx==hash && c.rdx==0x11112222 && c.r8==0x33334444 && c.r9==0x55556666);
            if (entry==stub::stub_a) {
                CHECK(c.rbp==(0x1122334455667700ull|(replay?0:bit)));
                CHECK((c.out_flags&0x8c5)==(bit?0:0x44)); // displaced AND's defined flags
            }
            else {
                CHECK(c.rbp==0x1122334455667788ull);
                CHECK(c.rax==(replay?1:0x6badf00d)); // fifth stack argument survived tail jump
                CHECK((c.out_flags&0x8d5)==(c.flags&0x8d5));
            }
        }
    }
    Context c{}; c.entry=arena+stub::stub_b; c.hash=hashes[0]; // B's null-record fallback
    run_stub(&c); CHECK(c.rax==0x6badf00d);
    for (uint64_t flags: {0x202ull,0x246ull}) {
        c={}; c.record=record; c.entry=arena+stub::stub_c; c.flags=flags;
        run_stub(&c); CHECK(c.rax==((flags&0x40)?1:2)); CHECK((c.out_flags&0x8d5)==(flags&0x8d5));
    }
    c={}; c.record=record; c.entry=arena+stub::stub_d;
    run_stub(&c); CHECK(c.rax==timer && (c.out_flags&0x8d5)==(c.flags&0x8d5));
    c={}; c.record=record; c.entry=arena+stub::stub_e; c.input_rcx=uintptr_t(record);
    std::memset(record+0x13f8,0xff,4); run_stub(&c);
    CHECK(*reinterpret_cast<uint32_t*>(record+0x13f8)==0 && (c.out_flags&0x8d5)==(c.flags&0x8d5));
    std::puts("unwind"); unwind_tests(arena);
    // A sparse synthetic image exercises real instruction validation and the
    // actual five-site transaction, including rollback after two writes.
    auto* synthetic=static_cast<uint8_t*>(VirtualAlloc(nullptr,replay::kImageSize,MEM_RESERVE,PAGE_NOACCESS));
    std::puts("transaction");
    CHECK(synthetic);
    CHECK(VirtualAlloc(synthetic,0x3000,MEM_COMMIT,PAGE_READWRITE));
    auto* dos=reinterpret_cast<IMAGE_DOS_HEADER*>(synthetic);
    dos->e_magic=IMAGE_DOS_SIGNATURE; dos->e_lfanew=0x100;
    auto* nt=reinterpret_cast<IMAGE_NT_HEADERS64*>(synthetic+0x100);
    nt->Signature=IMAGE_NT_SIGNATURE; nt->FileHeader.Machine=IMAGE_FILE_MACHINE_AMD64;
    nt->FileHeader.TimeDateStamp=replay::kTimestamp;
    nt->OptionalHeader.Magic=IMAGE_NT_OPTIONAL_HDR64_MAGIC;
    nt->OptionalHeader.SizeOfImage=replay::kImageSize;
    nt->OptionalHeader.NumberOfRvaAndSizes=IMAGE_NUMBEROF_DIRECTORY_ENTRIES;
    nt->OptionalHeader.DataDirectory[IMAGE_DIRECTORY_ENTRY_EXCEPTION]={0x1000,sizeof(RUNTIME_FUNCTION)};
    *reinterpret_cast<RUNTIME_FUNCTION*>(synthetic+0x1000)={0x03cb9800,0x03cba196,0x2000};
    synthetic[0x2000]=1; synthetic[0x2001]=sizeof(replay::kPrologue); synthetic[0x2002]=12;
    std::memcpy(synthetic+0x2004,replay::kParentCodes,sizeof(replay::kParentCodes));
    CHECK(VirtualAlloc(synthetic+0x03cb9000,0x3000,MEM_COMMIT,PAGE_READWRITE));
    std::memcpy(synthetic+0x03cb9800,replay::kPrologue,sizeof(replay::kPrologue));
    CHECK(replay::validate_image(uintptr_t(synthetic),replay::kImageSize,replay::kTimestamp));
    CHECK(!replay::validate_image(uintptr_t(synthetic),replay::kImageSize,replay::kTimestamp+1));
    synthetic[0x2000]=9; // EH handler is unsupported and must fail closed
    CHECK(!replay::validate_image(uintptr_t(synthetic),replay::kImageSize,replay::kTimestamp));
    synthetic[0x2000]=1;
    replay::Patches patches{};
    auto* reachable=replay::allocate_near(uintptr_t(synthetic)); CHECK(reachable);
    CHECK(replay::make_patches(uintptr_t(synthetic),uintptr_t(reachable),patches));
    CHECK(VirtualFree(reachable,0,MEM_RELEASE));
    CHECK(replay::make_patches(uintptr_t(synthetic),uintptr_t(synthetic),patches));
    for (const auto& p:patches) std::memcpy(synthetic+p.rva,p.original.data(),p.size);
    // A live worker in the geographical body must prevent publication.
    const uint8_t loop[]={0xc6,0x41,1,1,0x80,0x39,0,0x74,0xfb,0x31,0xc0,0xc3};
    std::memcpy(synthetic+0x03cb9900,loop,sizeof(loop));
    DWORD old{}; CHECK(VirtualProtect(synthetic+0x03cb9000,0x3000,PAGE_EXECUTE_READ,&old));
    CHECK(FlushInstructionCache(GetCurrentProcess(),synthetic+0x03cb9000,0x3000));
    volatile char control[2]{};
    HANDLE worker=CreateThread(nullptr,0,reinterpret_cast<LPTHREAD_START_ROUTINE>(synthetic+0x03cb9900),
        const_cast<char*>(control),0,nullptr);
    CHECK(worker);
    for(unsigned retry=0;retry<1000 && !control[1];++retry) Sleep(1);
    CHECK(control[1]);
    CHECK(replay::install(uintptr_t(synthetic),patches)==replay::Install::busy);
    CHECK(replay::validate(uintptr_t(synthetic),patches));
    control[0]=1;
    CHECK(WaitForSingleObject(worker,1000)==WAIT_OBJECT_0); CHECK(CloseHandle(worker));
    auto wrong=patches; wrong[2].original[0]^=1;
    CHECK(replay::install(uintptr_t(synthetic),wrong)==replay::Install::mismatch);
    CHECK(replay::validate(uintptr_t(synthetic),patches));
    CHECK(replay::install(uintptr_t(synthetic),patches,2)==replay::Install::failed);
    CHECK(replay::validate(uintptr_t(synthetic),patches));
    CHECK(replay::install(uintptr_t(synthetic),patches)==replay::Install::ok);
    CHECK(!replay::validate(uintptr_t(synthetic),patches));
    CHECK(replay::install(uintptr_t(synthetic),patches)==replay::Install::mismatch);
    for (const auto& p:patches) CHECK(!std::memcmp(synthetic+p.rva,p.replacement.data(),p.size));
    MEMORY_BASIC_INFORMATION memory{}; CHECK(VirtualQuery(synthetic+patches[0].rva,&memory,sizeof(memory)));
    CHECK(memory.Protect==PAGE_EXECUTE_READ);
    std::puts("PASS: 48 hashes + unmatched/undiscovered/disabled/null cases; ABI, flags, fifth argument, C/D/E, unwind, rel32, validation, rollback, duplicate rejection, RX protection.");
    return 0;
}

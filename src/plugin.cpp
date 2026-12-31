#include "hooks.hpp"
#include "stubs_generated.hpp"
#include <vise.hpp>
#include <cstdio>
#include <cstring>

namespace {
vise::Host host;
vise_handle_t tick{};
uint8_t* arena{};
uintptr_t image{};
bool initialized{}, installed{}, stopped{};
unsigned attempts{};
double elapsed{};
void log(vise_log_level_t level,const char* message) noexcept { host.log(level,message); }
void report() noexcept {
    if (!arena) return;
    char text[768];
    auto c=[](unsigned off) { return replay::counter(arena,off); };
    std::snprintf(text,sizeof(text),
        "SMTL: A reads=%u already=%u overrides=%u last=%08X matched=%08X; "
        "B attempts=%u skips=%u original=%u last=%08X skipped=%08X; "
        "C rejects=%u last=%08X; D defers=%u last=%08X; E fallback=%u last=%08X",
        c(stub::a_hits),c(stub::a_already),c(stub::a_override),c(stub::a_hash),c(stub::a_matched),
        c(stub::b_hits),c(stub::b_skip),c(stub::b_original),c(stub::b_hash),c(stub::b_skipped),
        c(stub::c_reject),c(stub::c_hash),c(stub::d_defer),c(stub::d_hash),c(stub::e_fallback),c(stub::e_hash));
    log(VISE_LOG_INFO,text);
}
void VISE_CALL on_tick(void*,double dt) noexcept {
    if (stopped) return;
    if (installed) {
        if (dt>0 && dt<60) elapsed+=dt;
        if (elapsed>=5) { elapsed=0; report(); }
        return;
    }
    if (++attempts>600) { stopped=true; log(VISE_LOG_ERROR,"SMTL: timed out waiting for safe installation; no hooks installed. Restart required."); return; }
    if (!arena) {
        vise_target_image_info_v1 target{sizeof(target)};
        const auto status=host.target_image(&target);
        if (status==VISE_ERR_UNAVAILABLE) return;
        if (status!=VISE_OK || vise::view(target.build)!="1.0.2.1" ||
            !replay::validate_image(uintptr_t(target.base_address),target.image_size,target.coff_timestamp)) {
            stopped=true; log(VISE_LOG_ERROR,"SMTL: unsupported image, PE identity, prologue or unwind recipe; no patches applied."); return;
        }
        image=uintptr_t(target.base_address);
        replay::Patches initial{};
        if (!replay::make_patches(image,image,initial) || !replay::validate(image,initial)) {
            stopped=true; log(VISE_LOG_ERROR,"SMTL: replay region or original A/B/C/D/E bytes mismatch (CE patch, another mod or wrong build); no patches applied."); return;
        }
        arena=replay::allocate_near(image);
        if (!arena || !replay::prepare_arena(arena,image)) {
            stopped=true; log(VISE_LOG_ERROR,"SMTL: reachable arena or RX/RW/unwind preparation failed; no patches applied."); return;
        }
        // Process-lifetime hooks. Pin before publishing any branch into the arena.
        HMODULE pinned{};
        if (!GetModuleHandleExW(GET_MODULE_HANDLE_EX_FLAG_FROM_ADDRESS|GET_MODULE_HANDLE_EX_FLAG_PIN,
                               reinterpret_cast<LPCWSTR>(&on_tick),&pinned)) {
            stopped=true; log(VISE_LOG_ERROR,"SMTL: could not pin module; no patches applied."); return;
        }
    }
    replay::Patches patches{};
    if (!replay::make_patches(image,uintptr_t(arena),patches)) {
        stopped=true; log(VISE_LOG_ERROR,"SMTL: rel32 range failure; no patches applied."); return;
    }
    const auto status=replay::install(image,patches);
    if (status==replay::Install::busy) return;
    if (status!=replay::Install::ok) {
        stopped=true; log(VISE_LOG_ERROR,"SMTL: transaction refused or rolled back; no hooks installed."); return;
    }
    installed=true;
    char line[200];
    std::snprintf(line,sizeof(line),"SMTL: installed v0.1.1-dev A/B/C/D/E; game=%p arena=%p; 48 districts; restart required to remove.",reinterpret_cast<void*>(image),arena);
    log(VISE_LOG_INFO,line); report();
}
}
VISE_PLUGIN_ENTRY(const vise_host_api_v1* api,vise_plugin_info_v1* info) {
    // Only the ABI 1.2 prefix is needed, even when built against a newer SDK.
    // Never read optional host slots beyond the advertised table size.
    constexpr auto required=offsetof(vise_host_api_v1,target_image)+sizeof(api->target_image);
    if (!api || !info) return VISE_ERR_INVALID_ARG;
    if (api->size<required || api->abi_major!=1 || api->abi_minor<2) return VISE_ERR_ABI_MISMATCH;
    if (!api->log || !api->register_tick || !api->unregister_tick || !api->target_image) return VISE_ERR_NOT_SUPPORTED;
    if (initialized) return VISE_ERR_ALREADY_REGISTERED;
    vise::fill_info(info,"Show Me The Logos","0.1.1-dev","Show Me The Logos");
    info->abi_minor=2;
    host=vise::Host(api);
    const auto status=host.register_tick(&on_tick,nullptr,&tick);
    if (status!=VISE_OK) { host=vise::Host(nullptr); return status; }
    initialized=true;
    log(VISE_LOG_INFO,"SMTL: Show Me The Logos v0.1.1-dev loaded; waiting for matched target and safe thread rendezvous; diagnostics every 5 seconds.");
    return VISE_OK;
}
VISE_PLUGIN_SHUTDOWN(const vise_host_api_v1* api) {
    if (host.get()!=api) return;
    stopped=true;
    if (installed) report();
    (void)host.unregister_tick(tick);
    log(VISE_LOG_INFO,"SMTL: callbacks stopped; process-lifetime hooks and arena retained. Restart to remove.");
    host=vise::Host(nullptr);
}

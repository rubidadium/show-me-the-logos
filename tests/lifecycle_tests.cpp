#include <vise.h>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <windows.h>
#define CHECK(x) do { if (!(x)) { std::fprintf(stderr,"FAIL %d: %s\n",__LINE__,#x); std::exit(1); } } while(0)
extern "C" vise_status_t VISE_CALL vise_plugin_init(const vise_host_api_v1*,vise_plugin_info_v1*);
extern "C" void VISE_CALL vise_plugin_shutdown(const vise_host_api_v1*);
vise_tick_fn callback{};
bool unregistered{},waitingLogged{},rejectedLogged{};
vise_status_t targetStatus=VISE_ERR_UNAVAILABLE;
void VISE_CALL logger(void*,vise_log_level_t,vise_str_view_t text) {
    std::printf("%.*s\n",int(text.len),text.data);
    if (std::strstr(text.data,"waiting")) waitingLogged=true;
    if (std::strstr(text.data,"unsupported")) rejectedLogged=true;
}
vise_status_t VISE_CALL register_tick(void*,vise_tick_fn fn,void*,vise_handle_t* out) { callback=fn; *out={1,1}; return VISE_OK; }
vise_status_t VISE_CALL unregister_tick(void*,vise_handle_t h) { CHECK(h.id==1); unregistered=true; return VISE_OK; }
vise_status_t VISE_CALL target(void*,vise_target_image_info_v1* out) {
    CHECK(out && out->size==sizeof(*out));
    if (targetStatus==VISE_OK) out->build={"unsupported",11};
    return targetStatus;
}
int main() {
    vise_host_api_v1 api{};
    api.size=uint32_t(offsetof(vise_host_api_v1,target_image)+sizeof(api.target_image));
    api.abi_major=1; api.abi_minor=2;
    api.log=logger; api.register_tick=register_tick; api.unregister_tick=unregister_tick; api.target_image=target;
    vise_plugin_info_v1 info{}; // VISE supplies an empty output structure
    CHECK(vise_plugin_init(nullptr,&info)==VISE_ERR_INVALID_ARG);
    CHECK(vise_plugin_init(&api,nullptr)==VISE_ERR_INVALID_ARG);
    api.abi_minor=1; CHECK(vise_plugin_init(&api,&info)==VISE_ERR_ABI_MISMATCH);
    api.abi_minor=2; --api.size; CHECK(vise_plugin_init(&api,&info)==VISE_ERR_ABI_MISMATCH); ++api.size;
    CHECK(vise_plugin_init(&api,&info)==VISE_OK);
    CHECK(info.size==sizeof(info) && info.abi_minor==2 && callback && waitingLogged);
    CHECK(vise_plugin_init(&api,&info)==VISE_ERR_ALREADY_REGISTERED);
    callback(nullptr,1.0/60); CHECK(!rejectedLogged);
    targetStatus=VISE_OK; callback(nullptr,1.0/60); CHECK(rejectedLogged);
    vise_plugin_shutdown(&api); CHECK(unregistered);
    CHECK(vise_plugin_init(&api,&info)==VISE_ERR_ALREADY_REGISTERED);
    std::puts("PASS: VISE ABI 1.2 size-prefix negotiation, zeroed info output, delayed readiness, unsupported target, duplicate init and shutdown.");
}

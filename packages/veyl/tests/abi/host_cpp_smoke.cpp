#include <cassert>
#include <cstdint>
#include <cstring>
#include <stdexcept>
#include <string>
#include <type_traits>
#include <utility>

#include "ptah/ptah.h"
#include "ptah/ptah_framework.h"
#include "ptah.hpp"
#include "demo_counter.ptah.hpp"

namespace {

template <typename T, typename = void>
struct has_set_label : std::false_type {};

template <typename T>
struct has_set_label<T, std::void_t<decltype(std::declval<T&>().set_label(std::declval<std::string_view>()))>>
    : std::true_type {};

template <typename T, typename = void>
struct has_set_count : std::false_type {};

template <typename T>
struct has_set_count<T, std::void_t<decltype(std::declval<T&>().set_count(int64_t{0}))>>
    : std::true_type {};

template <typename T, typename = void>
struct has_get_label : std::false_type {};

template <typename T>
struct has_get_label<T, std::void_t<decltype(std::declval<const T&>().get_label())>>
    : std::true_type {};

static_assert(!has_set_label<demo::Counter>::value, "derived slot MUST NOT have set_label");
static_assert(has_set_count<demo::Counter>::value, "state slot MUST have set_count");
static_assert(has_get_label<demo::Counter>::value, "derived slot MUST have get_label");

struct MockState {
    int live_handles = 0;
    int64_t count = 0;
    uint8_t enabled = 1;
    double ratio = 1.5;
    std::string label = "Count: 0";
    uint64_t last_hash = 0;
    PtahCallback sub_cb{};
    bool sub_active = false;
    int sub_drops = 0;
    PtahStatus last_cb_status = PTAH_OK;
    int batch_commits = 0;
    int batch_aborts = 0;
    PtahHandle next_h = 100;
};

MockState g_mock;

const char* mock_status_name(PtahStatus s) {
    return s == PTAH_OK ? "OK" : "ERR";
}

PtahStatus mock_handle_release(PtahHandle h) {
    if (h == 0) return PTAH_STALE_HANDLE;
    g_mock.live_handles -= 1;
    return PTAH_OK;
}

PtahStatus mock_handle_clone(PtahHandle h, PtahHandle* out_c) {
    if (h == 0 || out_c == nullptr) return PTAH_INVALID_ARGUMENT;
    *out_c = ++g_mock.next_h;
    g_mock.live_handles += 1;
    return PTAH_OK;
}

PtahStatus mock_diag_get(uint64_t, PtahDiag*, char*, size_t, size_t*) {
    return PTAH_NOT_FOUND;
}

PtahStatus mock_app_create(const PtahAppDesc*, PtahApp* out_app) {
    *out_app = ++g_mock.next_h;
    g_mock.live_handles += 1;
    return PTAH_OK;
}

PtahStatus mock_app_pump(PtahApp, uint32_t, uint32_t* out_flags) {
    if (out_flags) *out_flags = 0;
    if (g_mock.sub_active && g_mock.sub_cb.fn != nullptr) {
        PtahEvent ev{};
        ev.struct_size = sizeof(PtahEvent);
        ev.event_id = 0;
        ev.slot = 0;
        g_mock.last_cb_status = g_mock.sub_cb.fn(g_mock.sub_cb.ud1, g_mock.sub_cb.ud2, &ev);
    }
    return PTAH_OK;
}

PtahStatus mock_app_quit(PtahApp) { return PTAH_OK; }
PtahStatus mock_app_wait_source(PtahApp, PtahWaitSource* out_s) {
    out_s->struct_size = sizeof(PtahWaitSource);
    out_s->deadline_ms = 0xFFFFFFFFu;
    return PTAH_OK;
}

PtahStatus mock_window_create(PtahApp, const PtahWindowDesc*, PtahWindow* out_win) {
    *out_win = ++g_mock.next_h;
    g_mock.live_handles += 1;
    return PTAH_OK;
}

PtahStatus mock_window_close(PtahWindow h) { return mock_handle_release(h); }
PtahStatus mock_poster_create(PtahApp, PtahPoster* out_p) { *out_p = ++g_mock.next_h; return PTAH_OK; }
PtahStatus mock_post(PtahPoster, PtahPostFn fn, void* ud1, void* ud2, PtahDropFn drop) {
    if (fn) fn(ud1, ud2);
    if (drop) drop(ud1, ud2);
    return PTAH_OK;
}
PtahStatus mock_poster_release(PtahPoster) { return PTAH_OK; }
PtahStatus mock_debug_a11y_dump(PtahWindow, uint32_t, char*, size_t, size_t*) { return PTAH_OK; }

PtahStatus mock_bundle_load(PtahApp, PtahBytes, PtahBundle* out_b) {
    *out_b = ++g_mock.next_h;
    g_mock.live_handles += 1;
    return PTAH_OK;
}

PtahStatus mock_bundle_reload(PtahApp, PtahBundle, PtahBytes, uint32_t, PtahReloadReport*) { return PTAH_OK; }

PtahStatus mock_component_find(PtahBundle, PtahStr, uint64_t hash, PtahComponent* out_c) {
    g_mock.last_hash = hash;
    *out_c = ++g_mock.next_h;
    g_mock.live_handles += 1;
    return PTAH_OK;
}

PtahStatus mock_mount(PtahWindow, PtahComponent, const PtahMountDesc*, PtahInstance* out_i) {
    *out_i = ++g_mock.next_h;
    g_mock.live_handles += 1;
    return PTAH_OK;
}

PtahStatus mock_unmount(PtahInstance h) { return mock_handle_release(h); }
PtahStatus mock_batch_begin(PtahApp) { return PTAH_OK; }
PtahStatus mock_batch_commit(PtahApp) { g_mock.batch_commits += 1; return PTAH_OK; }
PtahStatus mock_batch_abort(PtahApp) { g_mock.batch_aborts += 1; return PTAH_OK; }

PtahStatus mock_set_bool(PtahInstance, uint32_t, uint8_t v, uint64_t*) { g_mock.enabled = v; return PTAH_OK; }
PtahStatus mock_get_bool(PtahInstance, uint32_t, uint8_t* out_v, uint64_t*) { *out_v = g_mock.enabled; return PTAH_OK; }
PtahStatus mock_set_i64(PtahInstance, uint32_t, int64_t v, uint64_t*) {
    g_mock.count = v;
    g_mock.label = "Count: " + std::to_string(v) + " (long resized buffer payload test)";
    return PTAH_OK;
}
PtahStatus mock_get_i64(PtahInstance, uint32_t, int64_t* out_v, uint64_t*) { *out_v = g_mock.count; return PTAH_OK; }
PtahStatus mock_set_f64(PtahInstance, uint32_t, double v, uint64_t*) { g_mock.ratio = v; return PTAH_OK; }
PtahStatus mock_get_f64(PtahInstance, uint32_t, double* out_v, uint64_t*) { *out_v = g_mock.ratio; return PTAH_OK; }
PtahStatus mock_set_string(PtahInstance, uint32_t, PtahStr, uint64_t*) { return PTAH_READ_ONLY; }

PtahStatus mock_get_string(PtahInstance, uint32_t, char* buf, size_t cap, size_t* out_len, uint64_t*) {
    const size_t n = g_mock.label.size();
    if (out_len) *out_len = n;
    if (cap < n) return PTAH_BUFFER_TOO_SMALL;
    if (n > 0 && buf != nullptr) {
        std::memcpy(buf, g_mock.label.data(), n);
    }
    return PTAH_OK;
}

PtahStatus mock_on(PtahInstance, uint32_t, const PtahCallback* cb, PtahSub* out_s) {
    if (cb == nullptr) return PTAH_INVALID_ARGUMENT;
    g_mock.sub_cb = *cb;
    g_mock.sub_active = true;
    *out_s = ++g_mock.next_h;
    return PTAH_OK;
}

PtahStatus mock_on_change(PtahInstance inst, uint32_t slot, const PtahCallback* cb, PtahSub* out_s) {
    return mock_on(inst, slot, cb, out_s);
}

PtahStatus mock_off(PtahSub) {
    if (g_mock.sub_active) {
        g_mock.sub_active = false;
        if (g_mock.sub_cb.drop) {
            g_mock.sub_cb.drop(g_mock.sub_cb.ud1, g_mock.sub_cb.ud2);
            g_mock.sub_drops += 1;
        }
    }
    return PTAH_OK;
}

PtahStatus mock_set_theme(PtahInstance, uint32_t, uint8_t) { return PTAH_OK; }
PtahStatus mock_plugin_register(PtahApp, PtahStr, const PtahPluginDesc*, PtahPlugin* out_p) {
    if (out_p) { *out_p = ++g_mock.next_h; g_mock.live_handles += 1; }
    return PTAH_OK;
}

const PtahEngineApi kMockEng{
    { sizeof(PtahEngineApi), PTAH_ENGINE_ABI_MAJOR, PTAH_ENGINE_ABI_MINOR, 0, PTAH_CAP_PREVIEW },
    mock_status_name,
    mock_handle_release,
    mock_handle_clone,
    mock_diag_get,
    mock_app_create,
    mock_app_pump,
    mock_app_quit,
    mock_app_wait_source,
    mock_window_create,
    mock_window_close,
    mock_poster_create,
    mock_post,
    mock_poster_release,
    mock_debug_a11y_dump
};

const PtahFrameworkApi kMockFw{
    { sizeof(PtahFrameworkApi), PTAH_FRAMEWORK_ABI_MAJOR, PTAH_FRAMEWORK_ABI_MINOR, 0, PTAH_CAP_PREVIEW },
    mock_bundle_load,
    mock_bundle_reload,
    mock_component_find,
    mock_mount,
    mock_unmount,
    mock_batch_begin,
    mock_batch_commit,
    mock_batch_abort,
    mock_set_bool,
    mock_get_bool,
    mock_set_i64,
    mock_get_i64,
    mock_set_f64,
    mock_get_f64,
    mock_set_string,
    mock_get_string,
    mock_on,
    mock_on_change,
    mock_off,
    mock_set_theme,
    mock_plugin_register
};

PtahStatus mock_ptah_get_api(uint32_t api, uint32_t major, uint32_t caller_size, const void** out) {
    (void)major;
    (void)caller_size;
    if (out == nullptr) return PTAH_INVALID_ARGUMENT;
    if (api == PTAH_API_ENGINE) { *out = &kMockEng; return PTAH_OK; }
    if (api == PTAH_API_FRAMEWORK) { *out = &kMockFw; return PTAH_OK; }
    return PTAH_NOT_FOUND;
}

} // namespace

int main() {
    {
        auto api_res = ptah::Api::discover(&mock_ptah_get_api);
        assert(api_res.is_ok());
        const auto api = api_res.value();

        auto app = ptah::App::create(api).take();
        auto win = ptah::Window::create(app).take();
        const uint8_t dummy[4] = { 1, 2, 3, 4 };
        auto bun = ptah::Bundle::load(app, dummy, sizeof(dummy)).take();
        auto comp = demo::Counter::find(bun).take();
        assert(g_mock.last_hash == demo::Counter::kInterfaceHash);

        auto c1 = demo::Counter::mount(win, comp).take();
        demo::Counter c2 = std::move(c1); // Move-only ownership transfer

        assert(c2.set_count(42).is_ok());
        assert(c2.get_count().value() == 42);
        auto lbl = c2.get_label();
        assert(lbl.is_ok() && lbl.value().find("Count: 42") == 0);

        // Exception-catching callback trampoline -> PTAH_CALLBACK_FAILED
        auto sub = c2.on_count_change([](const PtahEvent&) {
            throw std::runtime_error("host exception must not cross C ABI");
        }).take();
        assert(app.pump().is_ok());
        assert(g_mock.last_cb_status == PTAH_CALLBACK_FAILED);

        // Batch auto-abort when uncommitted, then explicit commit
        {
            auto b1 = app.begin_batch().take();
            (void)b1;
        }
        assert(g_mock.batch_aborts == 1);
        {
            auto b2 = app.begin_batch().take();
            assert(b2.commit().is_ok());
        }
        assert(g_mock.batch_commits == 1);
        (void)sub;
    }

    // All RAII handles released + callback dropped cleanly
    assert(g_mock.live_handles == 0);
    assert(g_mock.sub_drops == 1);
    return 0;
}

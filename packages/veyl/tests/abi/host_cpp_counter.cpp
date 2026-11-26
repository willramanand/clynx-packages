#include <cassert>
#include <cstdint>
#include <cstdlib>
#include <fstream>
#include <stdexcept>
#include <string>
#include <vector>

#include "ptah/ptah.h"
#include "ptah/ptah_framework.h"
#include "ptah.hpp"
#include "demo_counter.ptah.hpp"

static std::vector<uint8_t> read_file_bytes(const char* path) {
    std::ifstream ifs(path, std::ios::binary | std::ios::ate);
    assert(ifs.good());
    const std::streamsize sz = ifs.tellg();
    assert(sz > 0);
    ifs.seekg(0, std::ios::beg);
    std::vector<uint8_t> out(static_cast<size_t>(sz));
    ifs.read(reinterpret_cast<char*>(out.data()), sz);
    assert(ifs.good());
    return out;
}

extern "C" int ptah_host_entry(void) {
    const char* uib_path = std::getenv("PTAH_TEST_UIB");
    assert(uib_path != nullptr);
    const std::vector<uint8_t> uib_bytes = read_file_bytes(uib_path);

    const void* raw_dbg = nullptr;
    assert(ptah_get_api(PTAH_API_DEBUG, 1u, static_cast<uint32_t>(sizeof(PtahDebugApi)), &raw_dbg) == PTAH_OK);
    const auto* dbg = static_cast<const PtahDebugApi*>(raw_dbg);
    assert(dbg != nullptr);

    {
        auto api_res = ptah::Api::discover(&ptah_get_api);
        assert(api_res.is_ok());
        const auto api = api_res.value();

        auto app_r = ptah::App::create(api);
        assert(app_r.is_ok());
        auto app = std::move(app_r).take();
        auto win_r = ptah::Window::create(app);
        assert(win_r.is_ok());
        auto win = std::move(win_r).take();
        auto bun_r = ptah::Bundle::load(app, uib_bytes.data(), uib_bytes.size());
        assert(bun_r.is_ok());
        auto bun = std::move(bun_r).take();
        auto comp_r = demo::Counter::find(bun);
        assert(comp_r.is_ok());
        auto comp = std::move(comp_r).take();
        auto counter_r = demo::Counter::mount(win, comp);
        assert(counter_r.is_ok());
        auto counter = std::move(counter_r).take();

        assert(counter.set_count(100).is_ok());
        auto lbl = counter.get_label();
        assert(lbl.is_ok() && lbl.value() == "Count: 100");

        auto sub = counter.on_count_change([](const PtahEvent&) {
            throw std::runtime_error("host exception trapped before C ABI boundary");
        }).take();

        assert(counter.set_count(101).is_ok());
        assert(app.pump().is_ok());

        auto diag_res = app.diagnostic(0);
        assert(diag_res.is_ok());
        assert(diag_res.value().first.status == PTAH_CALLBACK_FAILED);

        assert(counter.set_theme(1).is_ok());
        (void)sub;

        auto one_step = demo::Counter::mount(win, bun);
        assert(one_step.is_ok());
    }

    uint64_t live = 999;
    assert(dbg->live_handle_count(&live) == PTAH_OK && live == 0);
    return 0;
}

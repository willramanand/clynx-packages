#include <assert.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#include "veyl/veyl.h"
#include "veyl/veyl_framework.h"
#include "demo_counter.veyl.h"

static uint8_t* read_file_bytes(const char* path, size_t* out_len) {
    FILE* f = fopen(path, "rb");
    if (!f) return NULL;
    if (fseek(f, 0, SEEK_END) != 0) { fclose(f); return NULL; }
    long sz = ftell(f);
    if (sz <= 0) { fclose(f); return NULL; }
    rewind(f);
    uint8_t* buf = (uint8_t*)malloc((size_t)sz);
    if (!buf) { fclose(f); return NULL; }
    size_t got = fread(buf, 1, (size_t)sz, f);
    fclose(f);
    if (got != (size_t)sz) { free(buf); return NULL; }
    *out_len = (size_t)sz;
    return buf;
}

int veyl_host_entry(void) {
    const char* uib_path = getenv("VEYL_TEST_UIB");
    assert(uib_path != NULL);
    size_t uib_len = 0;
    uint8_t* uib_bytes = read_file_bytes(uib_path, &uib_len);
    assert(uib_bytes != NULL && uib_len > 0);

    const void* raw_eng = NULL;
    const void* raw_fw = NULL;
    const void* raw_dbg = NULL;
    assert(veyl_get_api(VEYL_API_ENGINE, VEYL_ENGINE_ABI_MAJOR, (uint32_t)sizeof(VeylEngineApi), &raw_eng) == VEYL_OK);
    assert(veyl_get_api(VEYL_API_FRAMEWORK, VEYL_FRAMEWORK_ABI_MAJOR, (uint32_t)sizeof(VeylFrameworkApi), &raw_fw) == VEYL_OK);
    assert(veyl_get_api(VEYL_API_DEBUG, 1u, (uint32_t)sizeof(VeylDebugApi), &raw_dbg) == VEYL_OK);

    const VeylEngineApi* eng = (const VeylEngineApi*)raw_eng;
    const VeylFrameworkApi* fw = (const VeylFrameworkApi*)raw_fw;
    const VeylDebugApi* dbg = (const VeylDebugApi*)raw_dbg;
    assert(eng != NULL && fw != NULL && dbg != NULL);

    VeylApp app = 0;
    assert(eng->app_create(NULL, &app) == VEYL_OK && app != 0);

    VeylWindow win = 0;
    assert(eng->window_create(app, NULL, &win) == VEYL_OK && win != 0);

    VeylBundle bun = 0;
    VeylBytes bytes = { uib_bytes, uib_len };
    assert(fw->bundle_load(app, bytes, &bun) == VEYL_OK && bun != 0);
    free(uib_bytes);

    VeylComponent comp = 0;
    assert(VEYL_COMP_DEMO_COUNTER_HASH != 0ULL);
    assert(veyl_demo_counter_find(fw, bun, &comp) == VEYL_OK && comp != 0);

    VeylInstance inst = 0;
    assert(veyl_demo_counter_mount(fw, win, comp, NULL, &inst) == VEYL_OK && inst != 0);

    uint64_t rev = 0;
    assert(veyl_demo_counter_set_count(fw, inst, 42, &rev) == VEYL_OK);
    int64_t got_count = 0;
    assert(veyl_demo_counter_get_count(fw, inst, &got_count, &rev) == VEYL_OK && got_count == 42);

    size_t needed = 0;
    assert(veyl_demo_counter_get_label(fw, inst, NULL, 0, &needed, NULL) == VEYL_BUFFER_TOO_SMALL);
    assert(needed == 9);
    char label_buf[32];
    memset(label_buf, 0, sizeof(label_buf));
    assert(veyl_demo_counter_get_label(fw, inst, label_buf, sizeof(label_buf), &needed, NULL) == VEYL_OK);
    assert(needed == 9);
    assert(memcmp(label_buf, "Count: 42", 9) == 0);

    VeylStr ro = { "ro", 2 };
    assert(fw->set_string(inst, VEYL_DEMO_COUNTER_SLOT_LABEL, ro, NULL) == VEYL_READ_ONLY);

    assert(eng->handle_release(inst) == VEYL_OK);
    assert(eng->handle_release(comp) == VEYL_OK);
    assert(eng->handle_release(bun) == VEYL_OK);
    assert(eng->handle_release(win) == VEYL_OK);
    assert(eng->handle_release(app) == VEYL_OK);

    uint64_t live = 999;
    assert(dbg->live_handle_count(&live) == VEYL_OK && live == 0);
    return 0;
}

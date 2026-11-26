#include <assert.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#include "ptah/ptah.h"
#include "ptah/ptah_framework.h"
#include "demo_counter.ptah.h"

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

int ptah_host_entry(void) {
    const char* uib_path = getenv("PTAH_TEST_UIB");
    assert(uib_path != NULL);
    size_t uib_len = 0;
    uint8_t* uib_bytes = read_file_bytes(uib_path, &uib_len);
    assert(uib_bytes != NULL && uib_len > 0);

    const void* raw_eng = NULL;
    const void* raw_fw = NULL;
    const void* raw_dbg = NULL;
    assert(ptah_get_api(PTAH_API_ENGINE, PTAH_ENGINE_ABI_MAJOR, (uint32_t)sizeof(PtahEngineApi), &raw_eng) == PTAH_OK);
    assert(ptah_get_api(PTAH_API_FRAMEWORK, PTAH_FRAMEWORK_ABI_MAJOR, (uint32_t)sizeof(PtahFrameworkApi), &raw_fw) == PTAH_OK);
    assert(ptah_get_api(PTAH_API_DEBUG, 1u, (uint32_t)sizeof(PtahDebugApi), &raw_dbg) == PTAH_OK);

    const PtahEngineApi* eng = (const PtahEngineApi*)raw_eng;
    const PtahFrameworkApi* fw = (const PtahFrameworkApi*)raw_fw;
    const PtahDebugApi* dbg = (const PtahDebugApi*)raw_dbg;
    assert(eng != NULL && fw != NULL && dbg != NULL);

    PtahApp app = 0;
    assert(eng->app_create(NULL, &app) == PTAH_OK && app != 0);

    PtahWindow win = 0;
    assert(eng->window_create(app, NULL, &win) == PTAH_OK && win != 0);

    PtahBundle bun = 0;
    PtahBytes bytes = { uib_bytes, uib_len };
    assert(fw->bundle_load(app, bytes, &bun) == PTAH_OK && bun != 0);
    free(uib_bytes);

    PtahComponent comp = 0;
    assert(PTAH_COMP_DEMO_COUNTER_HASH != 0ULL);
    assert(ptah_demo_counter_find(fw, bun, &comp) == PTAH_OK && comp != 0);

    PtahInstance inst = 0;
    assert(ptah_demo_counter_mount(fw, win, comp, NULL, &inst) == PTAH_OK && inst != 0);

    uint64_t rev = 0;
    assert(ptah_demo_counter_set_count(fw, inst, 42, &rev) == PTAH_OK);
    int64_t got_count = 0;
    assert(ptah_demo_counter_get_count(fw, inst, &got_count, &rev) == PTAH_OK && got_count == 42);

    size_t needed = 0;
    assert(ptah_demo_counter_get_label(fw, inst, NULL, 0, &needed, NULL) == PTAH_BUFFER_TOO_SMALL);
    assert(needed == 9);
    char label_buf[32];
    memset(label_buf, 0, sizeof(label_buf));
    assert(ptah_demo_counter_get_label(fw, inst, label_buf, sizeof(label_buf), &needed, NULL) == PTAH_OK);
    assert(needed == 9);
    assert(memcmp(label_buf, "Count: 42", 9) == 0);

    PtahStr ro = { "ro", 2 };
    assert(fw->set_string(inst, PTAH_DEMO_COUNTER_SLOT_LABEL, ro, NULL) == PTAH_READ_ONLY);

    assert(eng->handle_release(inst) == PTAH_OK);
    assert(eng->handle_release(comp) == PTAH_OK);
    assert(eng->handle_release(bun) == PTAH_OK);
    assert(eng->handle_release(win) == PTAH_OK);
    assert(eng->handle_release(app) == PTAH_OK);

    uint64_t live = 999;
    assert(dbg->live_handle_count(&live) == PTAH_OK && live == 0);
    return 0;
}

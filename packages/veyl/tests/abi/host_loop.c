#define WIN32_LEAN_AND_MEAN
#include <windows.h>

#include <assert.h>
#include <stdint.h>
#include <stdlib.h>

#include "veyl/veyl.h"

typedef struct WorkerCtx {
    const VeylEngineApi* eng;
    VeylApp app;
    VeylPoster poster;
    DWORD main_tid;
    volatile LONG run_count;
    volatile LONG drop_count;
    volatile LONG same_tid_count;
    volatile LONG worker_wrong_thread_ok;
} WorkerCtx;

static void post_fn(void* ud1, void* ud2) {
    (void)ud2;
    WorkerCtx* ctx = (WorkerCtx*)ud1;
    InterlockedIncrement(&ctx->run_count);
    if (GetCurrentThreadId() == ctx->main_tid) {
        InterlockedIncrement(&ctx->same_tid_count);
    }
}

static void drop_fn(void* ud1, void* ud2) {
    (void)ud2;
    WorkerCtx* ctx = (WorkerCtx*)ud1;
    InterlockedIncrement(&ctx->drop_count);
}

static DWORD WINAPI worker_proc(LPVOID param) {
    WorkerCtx* ctx = (WorkerCtx*)param;
    VeylWindow bad_win = 0;
    VeylStatus wt = ctx->eng->window_create(ctx->app, NULL, &bad_win);
    if (wt == VEYL_WRONG_THREAD && bad_win == 0) {
        InterlockedExchange(&ctx->worker_wrong_thread_ok, 1);
    }
    for (int i = 0; i < 16; i++) {
        VeylStatus pst = ctx->eng->post(ctx->poster, post_fn, ctx, NULL, drop_fn);
        assert(pst == VEYL_OK);
    }
    return 0;
}

int veyl_host_entry(void) {
    const void* raw_eng = NULL;
    const void* raw_dbg = NULL;
    assert(veyl_get_api(VEYL_API_ENGINE, VEYL_ENGINE_ABI_MAJOR, (uint32_t)sizeof(VeylEngineApi), &raw_eng) == VEYL_OK);
    assert(veyl_get_api(VEYL_API_DEBUG, 1u, (uint32_t)sizeof(VeylDebugApi), &raw_dbg) == VEYL_OK);

    const VeylEngineApi* eng = (const VeylEngineApi*)raw_eng;
    const VeylDebugApi* dbg = (const VeylDebugApi*)raw_dbg;

    VeylAppDesc app_desc;
    app_desc.struct_size = (uint32_t)sizeof(VeylAppDesc);
    app_desc.backend = 0;
    app_desc.flags = VEYL_APP_FLAG_HOST_DRIVEN;
    app_desc.max_nodes_per_window = 0;
    app_desc.max_windows = 0;
    app_desc.max_timers = 0;

    VeylApp app = 0;
    assert(eng->app_create(&app_desc, &app) == VEYL_OK && app != 0);

    VeylWaitSource ws;
    ws.struct_size = (uint32_t)sizeof(VeylWaitSource);
    ws.kind = 0;
    ws.value = 0;
    ws.deadline_ms = 0;
    ws.flags = 0;
    assert(eng->app_wait_source(app, &ws) == VEYL_OK);
    assert(ws.deadline_ms == 0xFFFFFFFFu);

    VeylPoster poster = 0;
    assert(eng->poster_create(app, &poster) == VEYL_OK && poster != 0);

    WorkerCtx ctx;
    ctx.eng = eng;
    ctx.app = app;
    ctx.poster = poster;
    ctx.main_tid = GetCurrentThreadId();
    ctx.run_count = 0;
    ctx.drop_count = 0;
    ctx.same_tid_count = 0;
    ctx.worker_wrong_thread_ok = 0;

    HANDLE th = CreateThread(NULL, 0, worker_proc, &ctx, 0, NULL);
    assert(th != NULL);
    assert(WaitForSingleObject(th, 10000) == WAIT_OBJECT_0);
    CloseHandle(th);
    assert(ctx.worker_wrong_thread_ok == 1);

    uint32_t flags = 0;
    assert(eng->app_pump(app, 0, &flags) == VEYL_OK);
    assert((flags & 1u) != 0);
    assert(ctx.run_count == 16);
    assert(ctx.same_tid_count == 16);
    assert(ctx.drop_count == 16);

    assert(eng->handle_release(app) == VEYL_OK);
    uint64_t live = 999;
    assert(dbg->live_handle_count(&live) == VEYL_OK && live == 0);
    return 0;
}

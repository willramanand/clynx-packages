#define WIN32_LEAN_AND_MEAN
#include <windows.h>

#include <assert.h>
#include <stdint.h>
#include <stdlib.h>

#include "ptah/ptah.h"

typedef struct WorkerCtx {
    const PtahEngineApi* eng;
    PtahApp app;
    PtahPoster poster;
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
    PtahWindow bad_win = 0;
    PtahStatus wt = ctx->eng->window_create(ctx->app, NULL, &bad_win);
    if (wt == PTAH_WRONG_THREAD && bad_win == 0) {
        InterlockedExchange(&ctx->worker_wrong_thread_ok, 1);
    }
    for (int i = 0; i < 16; i++) {
        PtahStatus pst = ctx->eng->post(ctx->poster, post_fn, ctx, NULL, drop_fn);
        assert(pst == PTAH_OK);
    }
    return 0;
}

int ptah_host_entry(void) {
    const void* raw_eng = NULL;
    const void* raw_dbg = NULL;
    assert(ptah_get_api(PTAH_API_ENGINE, PTAH_ENGINE_ABI_MAJOR, (uint32_t)sizeof(PtahEngineApi), &raw_eng) == PTAH_OK);
    assert(ptah_get_api(PTAH_API_DEBUG, 1u, (uint32_t)sizeof(PtahDebugApi), &raw_dbg) == PTAH_OK);

    const PtahEngineApi* eng = (const PtahEngineApi*)raw_eng;
    const PtahDebugApi* dbg = (const PtahDebugApi*)raw_dbg;

    PtahAppDesc app_desc;
    app_desc.struct_size = (uint32_t)sizeof(PtahAppDesc);
    app_desc.backend = 0;
    app_desc.flags = PTAH_APP_FLAG_HOST_DRIVEN;
    app_desc.max_nodes_per_window = 0;
    app_desc.max_windows = 0;
    app_desc.max_timers = 0;

    PtahApp app = 0;
    assert(eng->app_create(&app_desc, &app) == PTAH_OK && app != 0);

    PtahWaitSource ws;
    ws.struct_size = (uint32_t)sizeof(PtahWaitSource);
    ws.kind = 0;
    ws.value = 0;
    ws.deadline_ms = 0;
    ws.flags = 0;
    assert(eng->app_wait_source(app, &ws) == PTAH_OK);
    assert(ws.deadline_ms == 0xFFFFFFFFu);

    PtahPoster poster = 0;
    assert(eng->poster_create(app, &poster) == PTAH_OK && poster != 0);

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
    assert(eng->app_pump(app, 0, &flags) == PTAH_OK);
    assert((flags & 1u) != 0);
    assert(ctx.run_count == 16);
    assert(ctx.same_tid_count == 16);
    assert(ctx.drop_count == 16);

    assert(eng->handle_release(app) == PTAH_OK);
    uint64_t live = 999;
    assert(dbg->live_handle_count(&live) == PTAH_OK && live == 0);
    return 0;
}

/* M0 step 0.3 C ABI test: a C11 host (cl /std:c11 /W4 /WX /MT; Linux: gcc -std=c11 -Wall -Wextra -Werror) drives
   Rhift only through include/rhift.h and the rhift_get_api table, linked against the static lib or (RHIFT_DLL) the
   DLL import lib / the shared object. Covers the version table,
   size-first descs (smaller / larger / oversize / nonzero tail), checked handles (zero, wrong type, stale, forged,
   foreign device), thread check, allocator hook and table exhaustion. Exit code = failed-check count (capped). */
#ifdef _WIN32
#define WIN32_LEAN_AND_MEAN
#include <windows.h>
#include <malloc.h>
#else
#define _POSIX_C_SOURCE 200809L
#include <pthread.h>
#include <stdlib.h>
#endif
#include <stdio.h>
#include <string.h>

#include "rhift.h"

static int g_run, g_failed;

static void check_status(RhiftStatus got, RhiftStatus want, const char *what, int line)
{
    g_run++;
    if (got == want) return;
    g_failed++;
    fprintf(stderr, "abi_test FAIL line %d: %s -> %d, want %d\n", line, what, got, want);
}
#define EXPECT(expr, want) check_status((expr), (want), #expr, __LINE__)
#define EXPECT_TRUE(cond) check_status((cond) ? 0 : 1, 0, #cond, __LINE__)

static const RhiftApiV1 *api;

/* Counting host allocator (aligned via _aligned_malloc / posix_memalign). */
static int g_allocs, g_frees;
static void *count_alloc(void *user, size_t size, size_t alignment)
{
    (void)user;
    g_allocs++;
#ifdef _WIN32
    return _aligned_malloc(size, alignment);
#else
    void *p = NULL;
    return posix_memalign(&p, alignment < sizeof(void *) ? sizeof(void *) : alignment, size) ? NULL : p;
#endif
}
static void count_free(void *user, void *ptr)
{
    (void)user;
    g_frees++;
#ifdef _WIN32
    _aligned_free(ptr);
#else
    free(ptr);
#endif
}

static RhiftInstanceDesc instance_desc(void)
{
    RhiftInstanceDesc d;
    memset(&d, 0, sizeof d);
    d.size = sizeof d;
    d.backend = RHIFT_BACKEND_NONE;
    return d;
}

static void test_version_table(void)
{
    const RhiftApiV1 *t = (const RhiftApiV1 *)&t;
    EXPECT(rhift_get_api(0, &t), RHIFT_UNSUPPORTED); /* older than any shipped table */
    EXPECT_TRUE(t == NULL);
    t = (const RhiftApiV1 *)&t;
    EXPECT(rhift_get_api(2, &t), RHIFT_UNSUPPORTED); /* newer major than this library */
    EXPECT_TRUE(t == NULL);
    t = (const RhiftApiV1 *)&t;
    EXPECT(rhift_get_api(UINT32_MAX, &t), RHIFT_UNSUPPORTED);
    EXPECT_TRUE(t == NULL);
    EXPECT(rhift_get_api(RHIFT_API_VERSION_1, NULL), RHIFT_INVALID_ARG);
    EXPECT(rhift_get_api(RHIFT_API_VERSION_1, &api), RHIFT_OK);
    EXPECT_TRUE(api != NULL);
    if (!api) return;
    /* Append-only growth: the library's table is at least what this host compiled against. */
    EXPECT_TRUE(api->size >= sizeof(RhiftApiV1));
    EXPECT_TRUE(api->version == RHIFT_API_VERSION_1);
    const RhiftApiV1 *again = NULL;
    EXPECT(rhift_get_api(RHIFT_API_VERSION_1, &again), RHIFT_OK);
    EXPECT_TRUE(again == api);

    const char *name = NULL;
    EXPECT(api->status_name(RHIFT_OK, &name), RHIFT_OK);
    EXPECT_TRUE(name && strcmp(name, "OK") == 0);
    EXPECT(api->status_name(RHIFT_INTERNAL, &name), RHIFT_OK);
    EXPECT_TRUE(name && strcmp(name, "INTERNAL") == 0);
    EXPECT(api->status_name(12, &name), RHIFT_INVALID_ARG);
    EXPECT_TRUE(name && strcmp(name, "?") == 0);
    EXPECT(api->status_name(-1, &name), RHIFT_INVALID_ARG);
    EXPECT(api->status_name(RHIFT_OK, NULL), RHIFT_INVALID_ARG);
}

static void test_instance_desc(void)
{
    RhiftInstance inst = (RhiftInstance)&inst;
    RhiftInstanceDesc d = instance_desc();
    EXPECT(api->instance_create(NULL, &inst), RHIFT_INVALID_ARG);
    EXPECT_TRUE(inst == NULL);
    EXPECT(api->instance_create(&d, NULL), RHIFT_INVALID_ARG);
    /* Smaller than v1 (an older / broken host) and oversize. */
    d.size = 0;
    EXPECT(api->instance_create(&d, &inst), RHIFT_INVALID_ARG);
    d.size = sizeof d - 8;
    EXPECT(api->instance_create(&d, &inst), RHIFT_INVALID_ARG);
    d.size = RHIFT_MAX_DESC_SIZE + 1;
    EXPECT(api->instance_create(&d, &inst), RHIFT_INVALID_ARG);
    /* Larger (a newer host): zero tail accepted, nonzero tail refused. */
    struct { RhiftInstanceDesc d; uint64_t tail[4]; } big;
    memset(&big, 0, sizeof big);
    big.d = instance_desc();
    big.d.size = sizeof big;
    EXPECT(api->instance_create(&big.d, &inst), RHIFT_OK);
    EXPECT(api->instance_destroy(inst), RHIFT_OK);
    big.tail[3] = 1;
    EXPECT(api->instance_create(&big.d, &inst), RHIFT_UNSUPPORTED);
    EXPECT_TRUE(inst == NULL);
    /* Fields. */
    d = instance_desc(); d.flags = 1;
    EXPECT(api->instance_create(&d, &inst), RHIFT_UNSUPPORTED);
    d = instance_desc(); d.backend = 0;
    EXPECT(api->instance_create(&d, &inst), RHIFT_INVALID_ARG);
    d = instance_desc(); d.backend = 99;
    EXPECT(api->instance_create(&d, &inst), RHIFT_UNSUPPORTED);
    d = instance_desc(); d.max_objects = (1u << 20) + 1;
    EXPECT(api->instance_create(&d, &inst), RHIFT_INVALID_ARG);
    d = instance_desc(); d.alloc_fn = count_alloc;
    EXPECT(api->instance_create(&d, &inst), RHIFT_INVALID_ARG);
    d = instance_desc(); d.alloc_user = &d;
    EXPECT(api->instance_create(&d, &inst), RHIFT_INVALID_ARG);
    /* Host allocator: every allocation freed by destroy. */
    d = instance_desc(); d.alloc_fn = count_alloc; d.free_fn = count_free;
    g_allocs = g_frees = 0;
    EXPECT(api->instance_create(&d, &inst), RHIFT_OK);
    EXPECT_TRUE(g_allocs >= 2);
    EXPECT(api->instance_destroy(inst), RHIFT_OK);
    EXPECT_TRUE(g_allocs == g_frees);
    /* Null / garbage instance. */
    EXPECT(api->instance_destroy(NULL), RHIFT_INVALID_ARG);
    uint64_t junk[64];
    memset(junk, 0x5a, sizeof junk);
    RhiftDevice dev;
    RhiftDeviceDesc dd = { sizeof dd, 0, 0, 0, 0 };
    EXPECT(api->device_create((RhiftInstance)junk, &dd, &dev), RHIFT_INVALID_ARG);
    EXPECT(api->instance_destroy((RhiftInstance)junk), RHIFT_INVALID_ARG);
}

static void test_handles(RhiftInstance inst)
{
    RhiftDeviceDesc dd = { sizeof dd, 0, 0, 0, 0 };
    RhiftDevice a = { 1 }, b, zero_dev = { 0 };
    EXPECT(api->device_create(inst, NULL, &a), RHIFT_INVALID_ARG);
    EXPECT_TRUE(a.v == 0);
    dd.features = 1;
    EXPECT(api->device_create(inst, &dd, &a), RHIFT_UNSUPPORTED);
    dd.features = 0; dd.frames_in_flight = 9;
    EXPECT(api->device_create(inst, &dd, &a), RHIFT_INVALID_ARG);
    dd.frames_in_flight = 0; dd.reserved0 = 1;
    EXPECT(api->device_create(inst, &dd, &a), RHIFT_UNSUPPORTED);
    dd.reserved0 = 0;
    EXPECT(api->device_create(inst, &dd, &a), RHIFT_OK);
    EXPECT(api->device_create(inst, &dd, &b), RHIFT_OK);
    EXPECT_TRUE(a.v != 0 && b.v != 0 && a.v != b.v);

    RhiftBufferDesc bd = { sizeof bd, RHIFT_BUFFER_USAGE_VERTEX | RHIFT_BUFFER_USAGE_COPY_DST, 256 };
    RhiftBuffer buf = { 1 }, buf_b;
    uint64_t size = 1;
    EXPECT(api->buffer_create(inst, a, &bd, &buf), RHIFT_OK);
    EXPECT(api->buffer_create(inst, b, &bd, &buf_b), RHIFT_OK);
    EXPECT(api->buffer_byte_size(inst, a, buf, &size), RHIFT_OK);
    EXPECT_TRUE(size == 256);
    EXPECT(api->buffer_byte_size(inst, a, buf, NULL), RHIFT_INVALID_ARG);

    /* Desc: smaller (8 = older layout) / larger with tail. */
    RhiftBuffer tmp;
    bd.size = 8;
    EXPECT(api->buffer_create(inst, a, &bd, &tmp), RHIFT_INVALID_ARG);
    struct { RhiftBufferDesc d; uint32_t tail[2]; } big = { { sizeof big, RHIFT_BUFFER_USAGE_INDEX, 64 }, { 0, 0 } };
    EXPECT(api->buffer_create(inst, a, &big.d, &tmp), RHIFT_OK);
    EXPECT(api->buffer_destroy(inst, a, tmp), RHIFT_OK);
    big.tail[1] = 7;
    EXPECT(api->buffer_create(inst, a, &big.d, &tmp), RHIFT_UNSUPPORTED);
    EXPECT_TRUE(tmp.v == 0);
    bd.size = sizeof bd;
    bd.usage = 0;
    EXPECT(api->buffer_create(inst, a, &bd, &tmp), RHIFT_INVALID_ARG);
    bd.usage = 0x80;
    EXPECT(api->buffer_create(inst, a, &bd, &tmp), RHIFT_UNSUPPORTED);
    bd.usage = RHIFT_BUFFER_USAGE_STORAGE; bd.byte_size = 0;
    EXPECT(api->buffer_create(inst, a, &bd, &tmp), RHIFT_INVALID_ARG);
    bd.byte_size = RHIFT_MAX_BUFFER_SIZE + 1;
    EXPECT(api->buffer_create(inst, a, &bd, &tmp), RHIFT_INVALID_ARG);
    bd.byte_size = 16;

    /* Zero, wrong type, forged, foreign device. */
    RhiftBuffer zero_buf = { 0 };
    EXPECT(api->buffer_byte_size(inst, a, zero_buf, &size), RHIFT_INVALID_ARG);
    EXPECT_TRUE(size == 0);
    EXPECT(api->buffer_byte_size(inst, zero_dev, buf, &size), RHIFT_INVALID_ARG);
    RhiftBuffer dev_as_buf = { a.v };
    EXPECT(api->buffer_byte_size(inst, a, dev_as_buf, &size), RHIFT_INVALID_ARG);
    RhiftDevice buf_as_dev = { buf.v };
    EXPECT(api->buffer_byte_size(inst, buf_as_dev, buf, &size), RHIFT_INVALID_ARG);
    EXPECT(api->buffer_create(inst, buf_as_dev, &bd, &tmp), RHIFT_INVALID_ARG);
    RhiftBuffer forged = { (buf.v & ~0xFFFFFFull) | 0xFFFFFFull }; /* index past the table */
    EXPECT(api->buffer_byte_size(inst, a, forged, &size), RHIFT_STALE_HANDLE);
    RhiftBuffer wrong_gen = { buf.v + (1ull << 24) };
    EXPECT(api->buffer_byte_size(inst, a, wrong_gen, &size), RHIFT_STALE_HANDLE);
    RhiftBuffer all_ones = { UINT64_MAX };
    EXPECT(api->buffer_destroy(inst, a, all_ones), RHIFT_INVALID_ARG);
    EXPECT(api->buffer_byte_size(inst, a, buf_b, &size), RHIFT_WRONG_DEVICE);
    EXPECT(api->buffer_destroy(inst, a, buf_b), RHIFT_WRONG_DEVICE);

    /* Stale: double destroy, reuse of a released slot keeps old handles stale. */
    EXPECT(api->buffer_destroy(inst, a, buf), RHIFT_OK);
    EXPECT(api->buffer_destroy(inst, a, buf), RHIFT_STALE_HANDLE);
    EXPECT(api->buffer_byte_size(inst, a, buf, &size), RHIFT_STALE_HANDLE);
    EXPECT(api->buffer_create(inst, a, &bd, &tmp), RHIFT_OK);
    EXPECT_TRUE((tmp.v & 0xFFFFFF) == (buf.v & 0xFFFFFF) && tmp.v != buf.v); /* same slot, new generation */
    EXPECT(api->buffer_byte_size(inst, a, buf, &size), RHIFT_STALE_HANDLE);

    /* Device destroy takes its children; b's buffer survives. */
    EXPECT(api->device_destroy(inst, a), RHIFT_OK);
    EXPECT(api->device_destroy(inst, a), RHIFT_STALE_HANDLE);
    EXPECT(api->buffer_byte_size(inst, a, tmp, &size), RHIFT_STALE_HANDLE);
    EXPECT(api->buffer_create(inst, a, &bd, &tmp), RHIFT_STALE_HANDLE);
    EXPECT(api->buffer_byte_size(inst, b, buf_b, &size), RHIFT_OK);
    EXPECT(api->device_destroy(inst, zero_dev), RHIFT_INVALID_ARG);
    EXPECT(api->device_destroy(NULL, b), RHIFT_INVALID_ARG);
    EXPECT(api->device_destroy(inst, b), RHIFT_OK);
}

static void test_exhaustion(void)
{
    RhiftInstanceDesc d = instance_desc();
    d.max_objects = 2;
    RhiftInstance inst;
    EXPECT(api->instance_create(&d, &inst), RHIFT_OK);
    RhiftDeviceDesc dd = { sizeof dd, 0, 0, 0, 0 };
    RhiftDevice dev;
    RhiftBufferDesc bd = { sizeof bd, RHIFT_BUFFER_USAGE_UNIFORM, 64 };
    RhiftBuffer b1, b2;
    EXPECT(api->device_create(inst, &dd, &dev), RHIFT_OK);
    EXPECT(api->buffer_create(inst, dev, &bd, &b1), RHIFT_OK);
    EXPECT(api->buffer_create(inst, dev, &bd, &b2), RHIFT_OUT_OF_MEMORY);
    EXPECT_TRUE(b2.v == 0);
    EXPECT(api->buffer_destroy(inst, dev, b1), RHIFT_OK);
    EXPECT(api->buffer_create(inst, dev, &bd, &b2), RHIFT_OK);
    EXPECT(api->instance_destroy(inst), RHIFT_OK); /* with live objects */
}

struct EndArgs { RhiftInstance inst; RhiftCommandList list; RhiftStatus status; };
#ifdef _WIN32
static DWORD WINAPI end_on_other_thread(LPVOID p)
#else
static void *end_on_other_thread(void *p)
#endif
{
    struct EndArgs *a = p;
    a->status = api->command_list_end(a->inst, a->list);
    return 0;
}

static void test_threads(RhiftInstance inst)
{
    RhiftDeviceDesc dd = { sizeof dd, 0, 0, 0, 0 };
    RhiftDevice dev, other;
    EXPECT(api->device_create(inst, &dd, &dev), RHIFT_OK);
    EXPECT(api->device_create(inst, &dd, &other), RHIFT_OK);
    RhiftCommandListDesc cd = { sizeof cd, 0 };
    RhiftCommandList list = { 1 };
    EXPECT(api->command_list_begin(inst, dev, NULL, &list), RHIFT_INVALID_ARG);
    cd.flags = 1;
    EXPECT(api->command_list_begin(inst, dev, &cd, &list), RHIFT_UNSUPPORTED);
    cd.flags = 0;
    EXPECT(api->command_list_begin(inst, dev, &cd, &list), RHIFT_OK);
    struct EndArgs args = { inst, list, -1 };
#ifdef _WIN32
    HANDLE t = CreateThread(NULL, 0, end_on_other_thread, &args, 0, NULL);
    EXPECT_TRUE(t != NULL);
    if (t) { WaitForSingleObject(t, INFINITE); CloseHandle(t); }
#else
    pthread_t t;
    int started = pthread_create(&t, NULL, end_on_other_thread, &args) == 0;
    EXPECT_TRUE(started);
    if (started) pthread_join(t, NULL);
#endif
    EXPECT(args.status, RHIFT_WRONG_THREAD);
    RhiftBuffer list_as_buf = { list.v };
    uint64_t size;
    EXPECT(api->buffer_byte_size(inst, dev, list_as_buf, &size), RHIFT_INVALID_ARG);
    RhiftCommandList zero_list = { 0 };
    EXPECT(api->command_list_end(inst, zero_list), RHIFT_INVALID_ARG);
    EXPECT(api->command_list_end(inst, list), RHIFT_OK);
    EXPECT(api->command_list_end(inst, list), RHIFT_INVALID_ARG); /* already ended */
    EXPECT(api->command_list_destroy(inst, other, list), RHIFT_WRONG_DEVICE);
    EXPECT(api->command_list_destroy(inst, dev, list), RHIFT_OK);
    EXPECT(api->command_list_end(inst, list), RHIFT_STALE_HANDLE);
    EXPECT(api->command_list_destroy(inst, dev, list), RHIFT_STALE_HANDLE);
    EXPECT(api->device_destroy(inst, dev), RHIFT_OK);
    EXPECT(api->device_destroy(inst, other), RHIFT_OK);
}

int main(void)
{
    test_version_table();
    if (!api) { fprintf(stderr, "abi_test: no table\n"); return 100; }
    test_instance_desc();
    RhiftInstanceDesc d = instance_desc();
    RhiftInstance inst = NULL;
    EXPECT(api->instance_create(&d, &inst), RHIFT_OK);
    if (inst) {
        test_handles(inst);
        test_threads(inst);
        EXPECT(api->instance_destroy(inst), RHIFT_OK);
    }
    test_exhaustion();
    printf("abi_test: %d checks, %d failed\n", g_run, g_failed);
    return g_failed > 99 ? 99 : g_failed;
}

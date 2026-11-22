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

/* RhiftColorTarget fields after blend, in order: src_color, dst_color, color_op, src_alpha, dst_alpha, alpha_op,
   write_disable (2.4f blend-rule loops). */
static uint32_t *ct_field(RhiftColorTarget *c, int i)
{
    static const size_t off[7] = { offsetof(RhiftColorTarget, src_color), offsetof(RhiftColorTarget, dst_color),
                                   offsetof(RhiftColorTarget, color_op), offsetof(RhiftColorTarget, src_alpha),
                                   offsetof(RhiftColorTarget, dst_alpha), offsetof(RhiftColorTarget, alpha_op),
                                   offsetof(RhiftColorTarget, write_disable) };
    return (uint32_t *)((char *)c + off[i]);
}

static int g_run, g_failed;

/* H.2e allocator-failure sweep (RHIFT_TEST_ALLOC_SWEEP=1): count_alloc returns NULL on call g_fail_at (1-based,
   counted across threads; 0 = never). While sweeping, checks only record the first deviation from the clean run;
   sweep() then requires it to be OUT_OF_MEMORY (the injected failure, reported as such) and allocs == frees. */
static int g_sweep;
static volatile long g_fail_at, g_alloc_calls;
static int g_fail_sticky; /* 1: every call from g_fail_at on fails (host heap stays exhausted) */
static int g_dev_line, g_dev_got, g_dev_want;
static long g_dev_calls; /* alloc calls made when the first deviation was seen */

static void check_status(RhiftStatus got, RhiftStatus want, const char *what, int line)
{
    if (g_sweep) {
        if (got != want && !g_dev_line) {
            g_dev_line = line;
            g_dev_got = got;
            g_dev_want = want;
            g_dev_calls = g_alloc_calls;
        }
        return;
    }
    g_run++;
    if (got == want) return;
    g_failed++;
    fprintf(stderr, "abi_test FAIL line %d: %s -> %d, want %d\n", line, what, got, want);
}
#define EXPECT(expr, want) check_status((expr), (want), #expr, __LINE__)
#define EXPECT_TRUE(cond) check_status((cond) ? 0 : 1, 0, #cond, __LINE__)

static const RhiftApiV1 *api;
static const RhiftCommandPoolDesc g_pool_desc = { sizeof(RhiftCommandPoolDesc), 0, RHIFT_QUEUE_GRAPHICS, 0, 0 };

/* Counting host allocator (aligned via _aligned_malloc / posix_memalign); thread-safe counters (scenarios start
   threads). Sweep: the g_fail_at-th call returns NULL and is not counted as an allocation. */
static volatile long g_allocs, g_frees;
#ifdef _WIN32
#define ATOMIC_INC(p) InterlockedIncrement(p)
#else
#define ATOMIC_INC(p) __atomic_add_fetch(p, 1, __ATOMIC_SEQ_CST)
#endif
static void *count_alloc(void *user, size_t size, size_t alignment)
{
    (void)user;
    long call = ATOMIC_INC(&g_alloc_calls);
    if (g_fail_at && (call == g_fail_at || (g_fail_sticky && call > g_fail_at))) return NULL;
#ifdef _WIN32
    void *p = _aligned_malloc(size, alignment);
#else
    void *p = NULL;
    if (posix_memalign(&p, alignment < sizeof(void *) ? sizeof(void *) : alignment, size)) p = NULL;
#endif
    if (p) ATOMIC_INC(&g_allocs);
    return p;
}
static void count_free(void *user, void *ptr)
{
    (void)user;
    ATOMIC_INC(&g_frees);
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
    if (g_sweep) { /* every instance of a swept scenario allocates through the failing allocator */
        d.alloc_fn = count_alloc;
        d.free_fn = count_free;
    }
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
    d.size = 40 - 8; /* below the M0 (v1 minimum) size */
    EXPECT(api->instance_create(&d, &inst), RHIFT_INVALID_ARG);
    d.size = 40 - 1;
    EXPECT(api->instance_create(&d, &inst), RHIFT_INVALID_ARG);
    /* An M0 host (40-byte desc, no log tail) still works; log_fn reads as NULL. */
    d.size = 40;
    EXPECT(api->instance_create(&d, &inst), RHIFT_OK);
    EXPECT(api->instance_destroy(inst), RHIFT_OK);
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
    d = instance_desc(); d.flags = 0x40000000u; /* unknown bit */
    EXPECT(api->instance_create(&d, &inst), RHIFT_UNSUPPORTED);
    /* H.2b OC7: TEST_HOOKS is bit 31 like every test-only bit; its old value 0x8 is now unassigned. */
    EXPECT_TRUE(RHIFT_INSTANCE_FLAG_TEST_HOOKS == 0x80000000u);
    d = instance_desc(); d.flags = 0x8u;
    EXPECT(api->instance_create(&d, &inst), RHIFT_UNSUPPORTED);
    EXPECT_TRUE(inst == NULL);
    d = instance_desc(); d.flags = 0x20u; /* first unassigned bit (0x10 = SYNC_VALIDATION since H0e) */
    EXPECT(api->instance_create(&d, &inst), RHIFT_UNSUPPORTED);
    EXPECT_TRUE(inst == NULL);
    d = instance_desc(); d.flags = 0x20u | RHIFT_INSTANCE_FLAG_SYNC_VALIDATION; /* unknown bit first: UNSUPPORTED */
    EXPECT(api->instance_create(&d, &inst), RHIFT_UNSUPPORTED);
    /* H0e: GPU_VALIDATION / SYNC_VALIDATION need DEBUG (INVALID_ARG on every backend; was: UNSUPPORTED, unbuilt). */
    {
        static const uint32_t need_debug[] = { RHIFT_INSTANCE_FLAG_GPU_VALIDATION, RHIFT_INSTANCE_FLAG_SYNC_VALIDATION,
            RHIFT_INSTANCE_FLAG_GPU_VALIDATION | RHIFT_INSTANCE_FLAG_SYNC_VALIDATION,
            RHIFT_INSTANCE_FLAG_SYNC_VALIDATION | RHIFT_INSTANCE_FLAG_GPU_CRASH_INFO | RHIFT_INSTANCE_FLAG_TEST_HOOKS };
        static const uint32_t backends[] = { RHIFT_BACKEND_NONE, RHIFT_BACKEND_D3D12, RHIFT_BACKEND_VULKAN };
        for (int i = 0; i < 4; i++) {
            for (int b = 0; b < 3; b++) {
                d = instance_desc(); d.flags = need_debug[i]; d.backend = backends[b];
                inst = (RhiftInstance)&d;
                EXPECT(api->instance_create(&d, &inst), RHIFT_INVALID_ARG);
                EXPECT_TRUE(inst == NULL);
            }
        }
        /* NONE: every known flag accepted (no effect), alone and all together. */
        static const uint32_t ok[] = { RHIFT_INSTANCE_FLAG_GPU_CRASH_INFO,
            RHIFT_INSTANCE_FLAG_DEBUG | RHIFT_INSTANCE_FLAG_GPU_VALIDATION,
            RHIFT_INSTANCE_FLAG_DEBUG | RHIFT_INSTANCE_FLAG_SYNC_VALIDATION,
            RHIFT_INSTANCE_FLAG_DEBUG | RHIFT_INSTANCE_FLAG_GPU_VALIDATION | RHIFT_INSTANCE_FLAG_GPU_CRASH_INFO |
                RHIFT_INSTANCE_FLAG_TEST_HOOKS | RHIFT_INSTANCE_FLAG_SYNC_VALIDATION };
        for (int i = 0; i < 4; i++) {
            d = instance_desc(); d.flags = ok[i];
            EXPECT(api->instance_create(&d, &inst), RHIFT_OK);
            EXPECT(api->instance_destroy(inst), RHIFT_OK);
        }
    }
    d = instance_desc(); d.flags = RHIFT_INSTANCE_FLAG_DEBUG | RHIFT_INSTANCE_FLAG_TEST_HOOKS; /* NONE: accepted */
    EXPECT(api->instance_create(&d, &inst), RHIFT_OK);
    EXPECT(api->instance_destroy(inst), RHIFT_OK);
    d = instance_desc(); d.log_user = &d; /* log_user without log_fn */
    EXPECT(api->instance_create(&d, &inst), RHIFT_INVALID_ARG);
    d = instance_desc(); d.backend = RHIFT_BACKEND_VULKAN + 1; /* next unassigned id (Vulkan is real since VK-1.1) */
    EXPECT(api->instance_create(&d, &inst), RHIFT_UNSUPPORTED);
    EXPECT_TRUE(inst == NULL);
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
    RhiftDeviceDesc dd = { .size = sizeof dd };
    EXPECT(api->device_create((RhiftInstance)junk, &dd, &dev), RHIFT_INVALID_ARG);
    EXPECT(api->instance_destroy((RhiftInstance)junk), RHIFT_INVALID_ARG);
    /* H.2e: a misaligned pointer into readable memory is refused before any typed load (was a trap / UB). */
    volatile uintptr_t skew = 1;
    RhiftInstance odd = (RhiftInstance)((char *)junk + skew);
    EXPECT(api->instance_destroy(odd), RHIFT_INVALID_ARG);
    EXPECT(api->device_create(odd, &dd, &dev), RHIFT_INVALID_ARG);
}

static void test_handles(RhiftInstance inst)
{
    RhiftDeviceDesc dd = { .size = sizeof dd };
    RhiftDevice a = { 1 }, b, zero_dev = { 0 };
    EXPECT(api->device_create(inst, NULL, &a), RHIFT_INVALID_ARG);
    EXPECT_TRUE(a.v == 0);
    /* F8: no feature bit defined yet: every tier range (T1 0-15 incl. ROBUST 15, T2 16-31, T3, T4, reserved 63). */
    static const uint32_t feature_bits[] = { 0, 15, 16, 21, 31, 32, 47, 48, 62, 63 };
    for (size_t i = 0; i < sizeof feature_bits / sizeof feature_bits[0]; i++) {
        dd.features = 1ull << feature_bits[i];
        EXPECT(api->device_create(inst, &dd, &a), RHIFT_UNSUPPORTED);
        EXPECT_TRUE(a.v == 0);
    }
    dd.features = 0;
    /* F17: NO_ROBUST reserved; every other flag bit unknown. */
    EXPECT_TRUE(RHIFT_DEVICE_FLAG_NO_ROBUST == 0x1u);
    dd.flags = RHIFT_DEVICE_FLAG_NO_ROBUST;
    EXPECT(api->device_create(inst, &dd, &a), RHIFT_UNSUPPORTED);
    dd.flags = 0x80000000u;
    EXPECT(api->device_create(inst, &dd, &a), RHIFT_UNSUPPORTED);
    dd.flags = 0; dd.frames_in_flight = 9;
    EXPECT(api->device_create(inst, &dd, &a), RHIFT_INVALID_ARG);
    dd.frames_in_flight = 0; dd.reserved0 = 1;
    EXPECT(api->device_create(inst, &dd, &a), RHIFT_UNSUPPORTED);
    dd.reserved0 = 0;
    /* H0b device flags: 0x1 (NO_ROBUST, reserved) and unknown bits UNSUPPORTED; LEGACY_BARRIERS accepted (NONE: no
       effect, caps bit 0). */
    static const uint32_t bad_flags[] = { 0x1u, 0x4u, 0x80000000u, RHIFT_DEVICE_FLAG_LEGACY_BARRIERS | 0x1u };
    for (size_t i = 0; i < sizeof bad_flags / sizeof bad_flags[0]; i++) {
        dd.flags = bad_flags[i];
        EXPECT(api->device_create(inst, &dd, &a), RHIFT_UNSUPPORTED);
        EXPECT_TRUE(a.v == 0);
    }
    dd.flags = RHIFT_DEVICE_FLAG_LEGACY_BARRIERS;
    EXPECT(api->device_create(inst, &dd, &a), RHIFT_OK);
    RhiftDeviceCaps lc;
    memset(&lc, 0xcc, sizeof lc);
    lc.size = sizeof lc;
    EXPECT(api->device_caps(inst, a, &lc), RHIFT_OK);
    EXPECT_TRUE((lc.flags & RHIFT_CAPS_FLAG_ENHANCED_BARRIERS) == 0);
    EXPECT(api->device_destroy(inst, a), RHIFT_OK);
    dd.flags = 0;
    EXPECT(api->device_create(inst, &dd, &a), RHIFT_OK);
    EXPECT(api->device_create(inst, &dd, &b), RHIFT_OK);
    EXPECT_TRUE(a.v != 0 && b.v != 0 && a.v != b.v);

    RhiftBufferDesc bd = { sizeof bd, RHIFT_BUFFER_USAGE_VERTEX | RHIFT_BUFFER_USAGE_COPY_DST, 256, RHIFT_MEMORY_DEVICE, 0 };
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
    struct { RhiftBufferDesc d; uint32_t tail[2]; } big = { { sizeof big, RHIFT_BUFFER_USAGE_INDEX, 64, RHIFT_MEMORY_DEVICE, 0 }, { 0, 0 } };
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

/* Sized out structs + device desc tail on NONE (one virtual adapter). */
static void test_adapters_caps(RhiftInstance inst)
{
    uint32_t n = 7;
    EXPECT(api->adapter_count(inst, NULL), RHIFT_INVALID_ARG);
    EXPECT(api->adapter_count(NULL, &n), RHIFT_INVALID_ARG);
    EXPECT_TRUE(n == 0);
    EXPECT(api->adapter_count(inst, &n), RHIFT_OK);
    EXPECT_TRUE(n == 1);

    RhiftAdapterInfo info;
    memset(&info, 0xcc, sizeof info);
    info.size = sizeof info;
    EXPECT(api->adapter_info(inst, 0, &info), RHIFT_OK);
    EXPECT_TRUE(info.size == sizeof info && info.type == RHIFT_ADAPTER_TYPE_SOFTWARE && info.luid_valid == 0);
    EXPECT_TRUE(info.flags == RHIFT_ADAPTER_FLAG_T0 && info.name[0] != 0 && memchr(info.name, 0, sizeof info.name) != NULL);
    EXPECT_TRUE(info.uuid_valid == 0 && info.uuid[0] == 0 && info.uuid[15] == 0 && info.reserved1 == 0);
    EXPECT(api->adapter_info(inst, 1, &info), RHIFT_INVALID_ARG);
    EXPECT_TRUE(info.size == sizeof info && info.type == 0 && info.name[0] == 0); /* zeroed before the index check */
    EXPECT(api->adapter_info(inst, 0, NULL), RHIFT_INVALID_ARG);
    EXPECT(api->adapter_info(NULL, 0, &info), RHIFT_INVALID_ARG);
    /* size < 4 or > max: nothing written. */
    memset(&info, 0xcc, sizeof info);
    info.size = 3;
    EXPECT(api->adapter_info(inst, 0, &info), RHIFT_INVALID_ARG);
    EXPECT_TRUE(info.size == 3 && info.type == 0xccccccccu);
    info.size = RHIFT_MAX_DESC_SIZE + 1;
    EXPECT(api->adapter_info(inst, 0, &info), RHIFT_INVALID_ARG);
    EXPECT_TRUE(info.type == 0xccccccccu);
    /* Short (older host): prefix only, the byte after it untouched. */
    memset(&info, 0xcc, sizeof info);
    info.size = 8;
    EXPECT(api->adapter_info(inst, 0, &info), RHIFT_OK);
    EXPECT_TRUE(info.size == 8 && info.type == RHIFT_ADAPTER_TYPE_SOFTWARE && info.vendor_id == 0xccccccccu);
    /* Larger (newer host): known part written, tail zeroed. */
    struct { RhiftAdapterInfo i; uint32_t tail[3]; } big;
    memset(&big, 0xcc, sizeof big);
    big.i.size = sizeof big;
    EXPECT(api->adapter_info(inst, 0, &big.i), RHIFT_OK);
    EXPECT_TRUE(big.i.size == sizeof big && big.tail[0] == 0 && big.tail[2] == 0 && big.i.name[0] != 0);

    RhiftDeviceDesc dd;
    memset(&dd, 0, sizeof dd);
    dd.size = sizeof dd;
    RhiftDevice dev = { 1 };
    dd.adapter_index = 1;
    EXPECT(api->device_create(inst, &dd, &dev), RHIFT_INVALID_ARG);
    EXPECT_TRUE(dev.v == 0);
    dd.adapter_index = 0; dd.mode = RHIFT_DEVICE_MODE_ADOPT;
    EXPECT(api->device_create(inst, &dd, &dev), RHIFT_UNSUPPORTED);
    dd.mode = 7;
    EXPECT(api->device_create(inst, &dd, &dev), RHIFT_INVALID_ARG);
    dd.mode = RHIFT_DEVICE_MODE_OWN;
    dd.size = 24 - 4; /* below the M0 size */
    EXPECT(api->device_create(inst, &dd, &dev), RHIFT_INVALID_ARG);
    dd.size = 24; /* M0 host: adapter 0, mode OWN */
    dd.adapter_index = 5; /* past the M0 size: never read */
    EXPECT(api->device_create(inst, &dd, &dev), RHIFT_OK);

    RhiftDeviceCaps caps;
    memset(&caps, 0xcc, sizeof caps);
    caps.size = sizeof caps;
    EXPECT(api->device_caps(inst, dev, &caps), RHIFT_OK);
    EXPECT_TRUE(caps.max_texture_2d >= 16384 && caps.max_push_bytes == 128 && caps.uniform_offset_align == 256);
    EXPECT_TRUE(caps.copy_row_pitch_align == 256 && caps.copy_offset_align == 512 && caps.max_color_attachments == 8);
    EXPECT_TRUE(caps.storage_offset_align == 16);
    /* 2.4a tail (NONE values). */
    EXPECT_TRUE(sizeof caps == 64);
    EXPECT_TRUE(caps.flags == (RHIFT_CAPS_FLAG_WIREFRAME | RHIFT_CAPS_FLAG_INDEPENDENT_BLEND | RHIFT_CAPS_FLAG_POINT_LIST |
                               RHIFT_CAPS_FLAG_READBACK_CACHED));
    EXPECT_TRUE(caps.max_dynamic_uniform_buffers == RHIFT_MAX_DYNAMIC_OFFSETS && caps.max_memory_allocations == 0xffffffffu);
    EXPECT_TRUE(caps.descriptor_capacity == RHIFT_DEFAULT_DESCRIPTOR_CAPACITY &&
                caps.sampler_capacity == RHIFT_DEFAULT_SAMPLER_CAPACITY);
    EXPECT_TRUE(caps.max_pool_lists == 1024 && caps.max_list_objects == 65536); /* 2.4c bounds, all backends */
    EXPECT_TRUE(caps.max_pool_lists >= RHIFT_MAX_POOL_LISTS && caps.max_list_objects >= RHIFT_MAX_LIST_OBJECTS);
    EXPECT_TRUE(caps.reserved0 == 0 && caps.size == 64);
    /* Pre-2.4a host (32 B): the first 8 fields written, the tail untouched. */
    memset(&caps, 0xcc, sizeof caps);
    caps.size = 32;
    EXPECT(api->device_caps(inst, dev, &caps), RHIFT_OK);
    EXPECT_TRUE(caps.size == 32 && caps.storage_offset_align == 16 && caps.max_texture_2d >= 16384);
    EXPECT_TRUE(caps.flags == 0xccccccccu && caps.reserved0 == 0xccccccccu);
    /* Newer host (96 B): known 64 B written, unknown tail zeroed, size kept. */
    struct {
        RhiftDeviceCaps c;
        uint32_t extra[8];
    } wide;
    memset(&wide, 0xcc, sizeof wide);
    wide.c.size = sizeof wide;
    EXPECT(api->device_caps(inst, dev, &wide.c), RHIFT_OK);
    EXPECT_TRUE(wide.c.size == 96 && wide.c.max_list_objects == 65536 && wide.c.reserved0 == 0);
    EXPECT_TRUE(wide.extra[0] == 0 && wide.extra[7] == 0);
    memset(&caps, 0xcc, sizeof caps);
    caps.size = 12;
    EXPECT(api->device_caps(inst, dev, &caps), RHIFT_OK);
    EXPECT_TRUE(caps.max_push_bytes == 128 && caps.uniform_offset_align == 0xccccccccu);
    caps.size = sizeof caps;
    RhiftDevice zero_dev = { 0 };
    EXPECT(api->device_caps(inst, zero_dev, &caps), RHIFT_INVALID_ARG);
    EXPECT_TRUE(caps.max_texture_2d == 0); /* zeroed first */
    EXPECT(api->device_caps(inst, dev, NULL), RHIFT_INVALID_ARG);
    EXPECT(api->device_destroy(inst, dev), RHIFT_OK);
    EXPECT(api->device_caps(inst, dev, &caps), RHIFT_STALE_HANDLE);
}

static void test_exhaustion(void)
{
    RhiftInstanceDesc d = instance_desc();
    d.max_objects = 2;
    RhiftInstance inst;
    EXPECT(api->instance_create(&d, &inst), RHIFT_OK);
    RhiftDeviceDesc dd = { .size = sizeof dd };
    RhiftDevice dev;
    RhiftBufferDesc bd = { sizeof bd, RHIFT_BUFFER_USAGE_UNIFORM, 64, RHIFT_MEMORY_DEVICE, 0 };
    RhiftBuffer b1, b2;
    EXPECT(api->device_create(inst, &dd, &dev), RHIFT_OK);
    EXPECT(api->buffer_create(inst, dev, &bd, &b1), RHIFT_OK);
    EXPECT(api->buffer_create(inst, dev, &bd, &b2), RHIFT_OUT_OF_MEMORY);
    EXPECT_TRUE(b2.v == 0);
    EXPECT(api->buffer_destroy(inst, dev, b1), RHIFT_OK);
    EXPECT(api->buffer_create(inst, dev, &bd, &b2), RHIFT_OK);
    EXPECT(api->instance_destroy(inst), RHIFT_OK); /* with live objects */
}

/* Queues + submission serials on NONE (M1 1.2): device_queue, submit / completed / wait / wait_idle validation, the
   TEST_HOLD pending path, per-device scope, teardown with a pending submit, allocator balance. */
static RhiftSubmitDesc submit_desc(void)
{
    RhiftSubmitDesc d;
    memset(&d, 0, sizeof d);
    d.size = sizeof d;
    return d;
}

static void test_queues(RhiftInstance inst)
{
    RhiftDeviceDesc dd = { .size = sizeof dd };
    RhiftDevice a, b, zero_dev = { 0 };
    EXPECT(api->device_create(inst, &dd, &a), RHIFT_OK);
    EXPECT(api->device_create(inst, &dd, &b), RHIFT_OK);

    /* device_queue: lazy singleton per (type, index); T0 = GRAPHICS 0. */
    RhiftQueue q = { 1 }, again, qb, zero_q = { 0 };
    EXPECT(api->device_queue(inst, a, RHIFT_QUEUE_GRAPHICS, 0, NULL), RHIFT_INVALID_ARG);
    EXPECT(api->device_queue(NULL, a, RHIFT_QUEUE_GRAPHICS, 0, &q), RHIFT_INVALID_ARG);
    EXPECT_TRUE(q.v == 0);
    EXPECT(api->device_queue(inst, zero_dev, RHIFT_QUEUE_GRAPHICS, 0, &q), RHIFT_INVALID_ARG);
    EXPECT(api->device_queue(inst, a, 3, 0, &q), RHIFT_INVALID_ARG); /* unknown type */
    EXPECT(api->device_queue(inst, a, UINT32_MAX, 0, &q), RHIFT_INVALID_ARG);
    EXPECT(api->device_queue(inst, a, RHIFT_QUEUE_COMPUTE, 0, &q), RHIFT_UNSUPPORTED);
    EXPECT(api->device_queue(inst, a, RHIFT_QUEUE_COPY, 0, &q), RHIFT_UNSUPPORTED);
    EXPECT(api->device_queue(inst, a, RHIFT_QUEUE_GRAPHICS, 1, &q), RHIFT_UNSUPPORTED);
    EXPECT(api->device_queue(inst, a, RHIFT_QUEUE_GRAPHICS, UINT32_MAX, &q), RHIFT_UNSUPPORTED);
    EXPECT_TRUE(q.v == 0);
    EXPECT(api->device_queue(inst, a, RHIFT_QUEUE_GRAPHICS, 0, &q), RHIFT_OK);
    EXPECT_TRUE(q.v != 0);
    EXPECT(api->device_queue(inst, a, RHIFT_QUEUE_GRAPHICS, 0, &again), RHIFT_OK);
    EXPECT_TRUE(again.v == q.v);
    EXPECT(api->device_queue(inst, b, RHIFT_QUEUE_GRAPHICS, 0, &qb), RHIFT_OK);
    EXPECT_TRUE(qb.v != 0 && qb.v != q.v);

    /* Empty submits: serials 1, 2, 3 per queue, independent between queues. */
    RhiftSubmitDesc sd = submit_desc();
    uint64_t s1 = 99, s2 = 99, s3 = 99, sb = 99;
    EXPECT(api->queue_submit(inst, q, &sd, &s1), RHIFT_OK);
    EXPECT(api->queue_submit(inst, q, &sd, &s2), RHIFT_OK);
    EXPECT(api->queue_submit(inst, q, &sd, &s3), RHIFT_OK);
    EXPECT_TRUE(s1 == 1 && s2 == 2 && s3 == 3);
    EXPECT(api->queue_submit(inst, qb, &sd, &sb), RHIFT_OK);
    EXPECT_TRUE(sb == 1);

    /* completed / wait. */
    uint64_t done = 99;
    EXPECT(api->queue_serial_completed(inst, a, q, &done), RHIFT_OK);
    EXPECT_TRUE(done >= 3);
    EXPECT(api->queue_serial_completed(inst, a, q, NULL), RHIFT_INVALID_ARG);
    EXPECT(api->queue_wait(inst, a, q, 1, 0), RHIFT_OK);
    EXPECT(api->queue_wait(inst, a, q, 3, 0), RHIFT_OK);
    EXPECT(api->queue_wait(inst, a, q, 3, RHIFT_TIMEOUT_INFINITE), RHIFT_OK);
    EXPECT(api->queue_wait(inst, a, q, 4, 0), RHIFT_INVALID_ARG); /* never issued */
    EXPECT(api->queue_wait(inst, a, q, 0, 0), RHIFT_INVALID_ARG);
    EXPECT(api->queue_wait(inst, a, q, UINT64_MAX, 0), RHIFT_INVALID_ARG);
    EXPECT(api->queue_wait(inst, b, qb, 2, 0), RHIFT_INVALID_ARG); /* qb issued only 1 */

    /* Wrong device / handle kinds. */
    EXPECT(api->queue_wait(inst, b, q, 1, 0), RHIFT_WRONG_DEVICE);
    EXPECT(api->queue_serial_completed(inst, b, q, &done), RHIFT_WRONG_DEVICE);
    EXPECT_TRUE(done == 0);
    EXPECT(api->queue_wait(inst, a, qb, 1, 0), RHIFT_WRONG_DEVICE);
    EXPECT(api->queue_wait(inst, a, zero_q, 1, 0), RHIFT_INVALID_ARG);
    EXPECT(api->queue_wait(inst, zero_dev, q, 1, 0), RHIFT_INVALID_ARG);
    RhiftQueue dev_as_queue = { a.v };
    EXPECT(api->queue_wait(inst, a, dev_as_queue, 1, 0), RHIFT_INVALID_ARG);
    EXPECT(api->queue_submit(inst, dev_as_queue, &sd, &sb), RHIFT_INVALID_ARG);
    EXPECT(api->queue_submit(inst, zero_q, &sd, &sb), RHIFT_INVALID_ARG);
    RhiftQueue forged = { (q.v & ~0xFFFFFFull) | 0xFFFFFFull }; /* index past the table */
    EXPECT(api->queue_submit(inst, forged, &sd, &sb), RHIFT_STALE_HANDLE);
    EXPECT(api->queue_submit(inst, q, &sd, NULL), RHIFT_INVALID_ARG);
    EXPECT(api->queue_submit(NULL, q, &sd, &sb), RHIFT_INVALID_ARG);
    EXPECT_TRUE(sb == 0);

    /* Submit desc: size-first, flags, counts at the trust boundary, non-empty arrays refused. */
    uint64_t out = 99;
    EXPECT(api->queue_submit(inst, q, NULL, &out), RHIFT_INVALID_ARG);
    EXPECT_TRUE(out == 0);
    sd = submit_desc(); sd.size = 8;
    EXPECT(api->queue_submit(inst, q, &sd, &out), RHIFT_INVALID_ARG);
    sd = submit_desc(); sd.size = RHIFT_MAX_DESC_SIZE + 1;
    EXPECT(api->queue_submit(inst, q, &sd, &out), RHIFT_INVALID_ARG);
    struct { RhiftSubmitDesc d; uint64_t tail[2]; } big;
    memset(&big, 0, sizeof big);
    big.d = submit_desc();
    big.d.size = sizeof big;
    EXPECT(api->queue_submit(inst, q, &big.d, &out), RHIFT_OK); /* zero tail: a newer host */
    EXPECT_TRUE(out == 4);
    big.tail[1] = 1;
    EXPECT(api->queue_submit(inst, q, &big.d, &out), RHIFT_UNSUPPORTED);
    EXPECT_TRUE(out == 0);
    sd = submit_desc(); sd.flags = 0x80;
    EXPECT(api->queue_submit(inst, q, &sd, &out), RHIFT_UNSUPPORTED);
    sd = submit_desc(); sd.flags = RHIFT_SUBMIT_FLAG_TEST_HOLD; /* this instance has no TEST_HOOKS */
    EXPECT(api->queue_submit(inst, q, &sd, &out), RHIFT_UNSUPPORTED);
    RhiftCommandList lists[2] = { { 1 }, { 2 } };
    RhiftFenceOp ops[2];
    memset(ops, 0, sizeof ops);
    RhiftSwapchain chains[1] = { { 1 } };
    sd = submit_desc(); sd.lists = lists; sd.list_count = 1;
    EXPECT(api->queue_submit(inst, q, &sd, &out), RHIFT_INVALID_ARG); /* 1.8: lists run; { 1 } is no list handle */
    sd = submit_desc(); sd.waits = ops; sd.wait_count = 1;
    EXPECT(api->queue_submit(inst, q, &sd, &out), RHIFT_UNSUPPORTED);
    /* F2: stages (+ u32 reserved0) in the old u64 reserved0; nonzero stages refused (any fence op is, until 4.3). */
    EXPECT_TRUE(sizeof(RhiftFenceOp) == 24 && offsetof(RhiftFenceOp, stages) == 16 && offsetof(RhiftFenceOp, reserved0) == 20);
    ops[0].stages = 1;
    EXPECT(api->queue_submit(inst, q, &sd, &out), RHIFT_UNSUPPORTED);
    ops[0].stages = 0;
    sd = submit_desc(); sd.signals = ops; sd.signal_count = 2;
    EXPECT(api->queue_submit(inst, q, &sd, &out), RHIFT_UNSUPPORTED);
    sd = submit_desc(); sd.swapchains = chains; sd.swapchain_count = 1;
    EXPECT(api->queue_submit(inst, q, &sd, &out), RHIFT_INVALID_ARG); /* 1.10: checked; { 1 } is no swapchain */
    sd = submit_desc(); sd.list_count = 1; /* count without an array */
    EXPECT(api->queue_submit(inst, q, &sd, &out), RHIFT_INVALID_ARG);
    sd = submit_desc(); sd.wait_count = 1;
    EXPECT(api->queue_submit(inst, q, &sd, &out), RHIFT_INVALID_ARG);
    sd = submit_desc(); sd.signal_count = 1;
    EXPECT(api->queue_submit(inst, q, &sd, &out), RHIFT_INVALID_ARG);
    sd = submit_desc(); sd.swapchain_count = 1;
    EXPECT(api->queue_submit(inst, q, &sd, &out), RHIFT_INVALID_ARG);
    /* Over the caps: INVALID_ARG before any array is read. */
    sd = submit_desc(); sd.lists = lists; sd.list_count = RHIFT_MAX_SUBMIT_LISTS + 1;
    EXPECT(api->queue_submit(inst, q, &sd, &out), RHIFT_INVALID_ARG);
    sd = submit_desc(); sd.lists = lists; sd.list_count = UINT32_MAX;
    EXPECT(api->queue_submit(inst, q, &sd, &out), RHIFT_INVALID_ARG);
    sd = submit_desc(); sd.waits = ops; sd.wait_count = RHIFT_MAX_SUBMIT_FENCE_OPS + 1;
    EXPECT(api->queue_submit(inst, q, &sd, &out), RHIFT_INVALID_ARG);
    sd = submit_desc(); sd.signals = ops; sd.signal_count = RHIFT_MAX_SUBMIT_FENCE_OPS + 1;
    EXPECT(api->queue_submit(inst, q, &sd, &out), RHIFT_INVALID_ARG);
    sd = submit_desc(); sd.swapchains = chains; sd.swapchain_count = RHIFT_MAX_SUBMIT_SWAPCHAINS + 1;
    EXPECT(api->queue_submit(inst, q, &sd, &out), RHIFT_INVALID_ARG);
    EXPECT(api->queue_wait(inst, a, q, 5, 0), RHIFT_INVALID_ARG); /* no refusal issued a serial */
    EXPECT(api->queue_wait(inst, a, q, 4, 0), RHIFT_OK);

    /* device_wait_idle. */
    EXPECT(api->device_wait_idle(inst, a), RHIFT_OK);
    EXPECT(api->device_wait_idle(inst, zero_dev), RHIFT_INVALID_ARG);
    EXPECT(api->device_wait_idle(NULL, a), RHIFT_INVALID_ARG);
    RhiftDevice queue_as_dev = { q.v };
    EXPECT(api->device_wait_idle(inst, queue_as_dev), RHIFT_INVALID_ARG);

    /* Destroying a device takes its queue; the other device's queue stays. */
    EXPECT(api->device_destroy(inst, a), RHIFT_OK);
    sd = submit_desc();
    EXPECT(api->queue_submit(inst, q, &sd, &out), RHIFT_STALE_HANDLE);
    EXPECT(api->queue_wait(inst, a, q, 1, 0), RHIFT_STALE_HANDLE);
    EXPECT(api->device_queue(inst, a, RHIFT_QUEUE_GRAPHICS, 0, &again), RHIFT_STALE_HANDLE);
    EXPECT(api->device_wait_idle(inst, a), RHIFT_STALE_HANDLE);
    EXPECT(api->queue_submit(inst, qb, &sd, &sb), RHIFT_OK);
    EXPECT_TRUE(sb == 2);
    EXPECT(api->device_destroy(inst, b), RHIFT_OK);
}

/* TEST_HOLD (instance TEST_HOOKS): a held serial stays pending (TIMEOUT at 0 and at a short deadline), the next plain
   submit completes it; device_wait_idle and destroy never hang on it; the allocator stays balanced. */
static void test_queue_hold(void)
{
    RhiftInstanceDesc d = instance_desc();
    d.flags = RHIFT_INSTANCE_FLAG_TEST_HOOKS;
    d.alloc_fn = count_alloc;
    d.free_fn = count_free;
    g_allocs = g_frees = 0;
    RhiftInstance inst = NULL;
    EXPECT(api->instance_create(&d, &inst), RHIFT_OK);
    if (!inst) return;
    RhiftDeviceDesc dd = { .size = sizeof dd };
    RhiftDevice dev;
    RhiftQueue q;
    EXPECT(api->device_create(inst, &dd, &dev), RHIFT_OK);
    EXPECT(api->device_queue(inst, dev, RHIFT_QUEUE_GRAPHICS, 0, &q), RHIFT_OK);
    RhiftSubmitDesc plain = submit_desc(), hold = submit_desc();
    hold.flags = RHIFT_SUBMIT_FLAG_TEST_HOLD;
    uint64_t s1 = 0, s2 = 0, s3 = 0, done = 99;
    /* OC7: a test-only flag is bit 31 of its field; bit 0 (TEST_HOLD before H.2b) is an unknown bit, also here. */
    EXPECT_TRUE(RHIFT_SUBMIT_FLAG_TEST_HOLD == 0x80000000u && RHIFT_SWAPCHAIN_FLAG_TEST_SUBOPTIMAL == 0x80000000u);
    RhiftSubmitDesc low = submit_desc();
    low.flags = 0x1u;
    EXPECT(api->queue_submit(inst, q, &low, &s1), RHIFT_UNSUPPORTED);
    EXPECT_TRUE(s1 == 0);
    EXPECT(api->queue_submit(inst, q, &plain, &s1), RHIFT_OK);
    EXPECT(api->queue_submit(inst, q, &hold, &s2), RHIFT_OK);
    EXPECT_TRUE(s1 == 1 && s2 == 2);
    EXPECT(api->queue_wait(inst, dev, q, 1, 0), RHIFT_OK);
    EXPECT(api->queue_wait(inst, dev, q, 2, 0), RHIFT_TIMEOUT);
    EXPECT(api->queue_wait(inst, dev, q, 2, 1000000), RHIFT_TIMEOUT);
    EXPECT(api->queue_serial_completed(inst, dev, q, &done), RHIFT_OK);
    EXPECT_TRUE(done == 1);
    EXPECT(api->queue_submit(inst, q, &plain, &s3), RHIFT_OK); /* releases the hold */
    EXPECT_TRUE(s3 == 3);
    EXPECT(api->queue_wait(inst, dev, q, 2, 0), RHIFT_OK);
    EXPECT(api->queue_wait(inst, dev, q, 3, 0), RHIFT_OK);
    EXPECT(api->queue_serial_completed(inst, dev, q, &done), RHIFT_OK);
    EXPECT_TRUE(done == 3);
    /* wait_idle on a held serial releases it instead of hanging. */
    EXPECT(api->queue_submit(inst, q, &hold, &s1), RHIFT_OK);
    EXPECT(api->queue_wait(inst, dev, q, s1, 0), RHIFT_TIMEOUT);
    EXPECT(api->device_wait_idle(inst, dev), RHIFT_OK);
    EXPECT(api->queue_wait(inst, dev, q, s1, 0), RHIFT_OK);
    /* Destroy with a held submission pending: bounded, no hang. */
    EXPECT(api->queue_submit(inst, q, &hold, &s1), RHIFT_OK);
    EXPECT(api->device_destroy(inst, dev), RHIFT_OK);
    /* Instance destroy with a pending submission on a live device. */
    EXPECT(api->device_create(inst, &dd, &dev), RHIFT_OK);
    EXPECT(api->device_queue(inst, dev, RHIFT_QUEUE_GRAPHICS, 0, &q), RHIFT_OK);
    EXPECT(api->queue_submit(inst, q, &hold, &s1), RHIFT_OK);
    EXPECT(api->instance_destroy(inst), RHIFT_OK);
    EXPECT_TRUE(g_allocs == g_frees && g_allocs > 0);
}

/* A queue slot counts against max_objects; a full table is OUT_OF_MEMORY and the native queue is not leaked. */
static void test_queue_exhaustion(void)
{
    RhiftInstanceDesc d = instance_desc();
    d.max_objects = 1;
    d.alloc_fn = count_alloc;
    d.free_fn = count_free;
    g_allocs = g_frees = 0;
    RhiftInstance inst = NULL;
    EXPECT(api->instance_create(&d, &inst), RHIFT_OK);
    if (!inst) return;
    RhiftDeviceDesc dd = { .size = sizeof dd };
    RhiftDevice dev;
    RhiftQueue q = { 1 };
    EXPECT(api->device_create(inst, &dd, &dev), RHIFT_OK);
    EXPECT(api->device_queue(inst, dev, RHIFT_QUEUE_GRAPHICS, 0, &q), RHIFT_OUT_OF_MEMORY);
    EXPECT_TRUE(q.v == 0);
    EXPECT(api->instance_destroy(inst), RHIFT_OK);
    EXPECT_TRUE(g_allocs == g_frees);
}

/* Run fn(arg) on a new thread and join it; 0 when the thread could not start. */
#ifdef _WIN32
#define THREAD_FN(name) static DWORD WINAPI name(LPVOID p)
typedef DWORD(WINAPI *ThreadFn)(LPVOID);
static int run_thread(ThreadFn fn, void *arg)
{
    HANDLE t = CreateThread(NULL, 0, fn, arg, 0, NULL);
    if (!t) return 0;
    WaitForSingleObject(t, INFINITE);
    CloseHandle(t);
    return 1;
}
#else
#define THREAD_FN(name) static void *name(void *p)
typedef void *(*ThreadFn)(void *);
static int run_thread(ThreadFn fn, void *arg)
{
    pthread_t t;
    if (pthread_create(&t, NULL, fn, arg)) return 0;
    pthread_join(t, NULL);
    return 1;
}
#endif

struct EndArgs { RhiftInstance inst; RhiftCommandList list; RhiftCommandPool pool; RhiftStatus status, begin; };
THREAD_FN(end_on_other_thread)
{
    struct EndArgs *a = p;
    a->status = api->command_list_end(a->inst, a->list);
    RhiftCommandListDesc cd = { sizeof cd, 0 };
    RhiftCommandList l = { 0 };
    a->begin = api->command_list_begin(a->inst, a->pool, &cd, &l); /* the pool is the main thread's */
    return 0;
}

static void test_threads(RhiftInstance inst)
{
    RhiftDeviceDesc dd = { .size = sizeof dd };
    RhiftDevice dev, other;
    EXPECT(api->device_create(inst, &dd, &dev), RHIFT_OK);
    EXPECT(api->device_create(inst, &dd, &other), RHIFT_OK);
    RhiftCommandListDesc cd = { sizeof cd, 0 };
    RhiftCommandList list = { 1 };
    RhiftCommandPool pool = { 0 };
    EXPECT(api->command_pool_create(inst, dev, &g_pool_desc, &pool), RHIFT_OK);
    EXPECT(api->command_list_begin(inst, pool, NULL, &list), RHIFT_INVALID_ARG);
    cd.flags = 1;
    EXPECT(api->command_list_begin(inst, pool, &cd, &list), RHIFT_UNSUPPORTED);
    cd.flags = 0;
    RhiftCommandPool dev_as_pool = { dev.v };
    EXPECT(api->command_list_begin(inst, dev_as_pool, &cd, &list), RHIFT_INVALID_ARG);
    EXPECT(api->command_list_begin(inst, pool, &cd, &list), RHIFT_OK);
    struct EndArgs args = { inst, list, pool, -1, -1 };
    EXPECT_TRUE(run_thread(end_on_other_thread, &args));
    EXPECT(args.status, RHIFT_WRONG_THREAD);
    EXPECT(args.begin, RHIFT_WRONG_THREAD);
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

/* H.1 A5: a pool + recording list made on a thread that has exited; a later thread (whose OS id may be the dead
   one's: glibc hands the joined thread's pthread_self to the next pthread_create) must still be WRONG_THREAD on both
   the pool (begin) and the list (end). Red on the OS-id check (Linux). */
struct ReuseArgs { RhiftInstance inst; RhiftDevice dev; RhiftCommandPool pool; RhiftCommandList list; RhiftStatus create, begin, end; };
THREAD_FN(reuse_owner_thread)
{
    struct ReuseArgs *a = p;
    RhiftCommandListDesc cd = { sizeof cd, 0 };
    a->create = api->command_pool_create(a->inst, a->dev, &g_pool_desc, &a->pool);
    if (a->create == RHIFT_OK) a->begin = api->command_list_begin(a->inst, a->pool, &cd, &a->list);
    return 0;
}
THREAD_FN(reuse_intruder_thread)
{
    struct ReuseArgs *a = p;
    RhiftCommandListDesc cd = { sizeof cd, 0 };
    RhiftCommandList l = { 0 };
    a->begin = api->command_list_begin(a->inst, a->pool, &cd, &l);
    a->end = api->command_list_end(a->inst, a->list);
    return 0;
}

static void test_thread_reuse(RhiftInstance inst)
{
    RhiftDeviceDesc dd = { .size = sizeof dd };
    RhiftDevice dev;
    EXPECT(api->device_create(inst, &dd, &dev), RHIFT_OK);
    for (int i = 0; i < 8; i++) {
        struct ReuseArgs a = { inst, dev, { 0 }, { 0 }, -1, -1, -1 };
        EXPECT_TRUE(run_thread(reuse_owner_thread, &a));
        EXPECT(a.create, RHIFT_OK);
        EXPECT(a.begin, RHIFT_OK);
        a.begin = a.end = -1;
        EXPECT_TRUE(run_thread(reuse_intruder_thread, &a));
        EXPECT(a.begin, RHIFT_WRONG_THREAD);
        EXPECT(a.end, RHIFT_WRONG_THREAD);
        EXPECT(api->command_list_end(inst, a.list), RHIFT_WRONG_THREAD); /* main thread is no owner either */
        EXPECT(api->command_pool_destroy(inst, dev, a.pool), RHIFT_OK);
    }
    EXPECT(api->device_destroy(inst, dev), RHIFT_OK);
}

/* M1 1.4 / 1.5 (NONE): buffer memory matrix, map + bounded writes, 2D texture + view validation, cascades, device
   teardown with live resources (host allocator: every allocation freed). */
static RhiftTextureDesc texture_desc(uint32_t format, uint32_t usage, uint32_t w, uint32_t h)
{
    RhiftTextureDesc t;
    memset(&t, 0, sizeof t);
    t.size = sizeof t;
    t.format = format;
    t.usage = usage;
    t.width = w;
    t.height = h;
    return t;
}

static RhiftTextureViewDesc view_desc(void)
{
    RhiftTextureViewDesc v;
    memset(&v, 0, sizeof v);
    v.size = sizeof v;
    return v;
}

static void test_resources(void)
{
    RhiftInstanceDesc d = instance_desc();
    d.alloc_fn = count_alloc; d.free_fn = count_free;
    g_allocs = g_frees = 0;
    RhiftInstance inst = NULL;
    EXPECT(api->instance_create(&d, &inst), RHIFT_OK);
    if (!inst) return;
    RhiftDeviceDesc dd = { .size = sizeof dd };
    RhiftDevice dev = { 0 }, other = { 0 };
    dd.memory_strategy = 2;
    EXPECT(api->device_create(inst, &dd, &dev), RHIFT_INVALID_ARG);
    dd.memory_strategy = RHIFT_MEMORY_STRATEGY_SUBALLOC;
    EXPECT(api->device_create(inst, &dd, &dev), RHIFT_UNSUPPORTED);
    dd.memory_strategy = RHIFT_MEMORY_STRATEGY_COMMITTED; dd.reserved1 = 1;
    EXPECT(api->device_create(inst, &dd, &dev), RHIFT_UNSUPPORTED);
    dd.reserved1 = 0;
    EXPECT(api->device_create(inst, &dd, &dev), RHIFT_OK);
    EXPECT(api->device_create(inst, &dd, &other), RHIFT_OK);

    /* Usage x memory matrix. */
    RhiftBufferDesc bd = { sizeof bd, RHIFT_BUFFER_USAGE_VERTEX, 64, RHIFT_MEMORY_UPLOAD, 0 };
    RhiftBuffer up = { 0 }, rb = { 0 }, gpu = { 0 }, tmp = { 0 };
    EXPECT(api->buffer_create(inst, dev, &bd, &up), RHIFT_OK);
    bd.usage = RHIFT_BUFFER_USAGE_STORAGE;
    EXPECT(api->buffer_create(inst, dev, &bd, &tmp), RHIFT_INVALID_ARG);
    bd.usage = RHIFT_BUFFER_USAGE_COPY_DST;
    EXPECT(api->buffer_create(inst, dev, &bd, &tmp), RHIFT_INVALID_ARG);
    bd.memory = RHIFT_MEMORY_READBACK;
    EXPECT(api->buffer_create(inst, dev, &bd, &rb), RHIFT_OK);
    bd.usage = RHIFT_BUFFER_USAGE_COPY_DST | RHIFT_BUFFER_USAGE_VERTEX;
    EXPECT(api->buffer_create(inst, dev, &bd, &tmp), RHIFT_INVALID_ARG);
    bd.memory = 3;
    EXPECT(api->buffer_create(inst, dev, &bd, &tmp), RHIFT_INVALID_ARG);
    bd.memory = RHIFT_MEMORY_DEVICE;
    /* F6: flags CONCURRENT / DEDICATED reserved, others unknown: all UNSUPPORTED. */
    EXPECT_TRUE(RHIFT_BUFFER_FLAG_CONCURRENT == 0x1u && RHIFT_BUFFER_FLAG_DEDICATED == 0x2u);
    EXPECT_TRUE(offsetof(RhiftBufferDesc, flags) == 20);
    bd.flags = RHIFT_BUFFER_FLAG_CONCURRENT;
    EXPECT(api->buffer_create(inst, dev, &bd, &tmp), RHIFT_UNSUPPORTED);
    bd.flags = RHIFT_BUFFER_FLAG_DEDICATED;
    EXPECT(api->buffer_create(inst, dev, &bd, &tmp), RHIFT_UNSUPPORTED);
    bd.flags = 0x4;
    EXPECT(api->buffer_create(inst, dev, &bd, &tmp), RHIFT_UNSUPPORTED);
    bd.flags = 0; bd.usage = RHIFT_BUFFER_USAGE_STORAGE | RHIFT_BUFFER_USAGE_COPY_DST;
    EXPECT(api->buffer_create(inst, dev, &bd, &gpu), RHIFT_OK);
    EXPECT_TRUE(tmp.v == 0);

    /* Map + bounded writes. */
    void *p = (void *)1;
    EXPECT(api->buffer_map(inst, dev, gpu, &p), RHIFT_INVALID_ARG);
    EXPECT_TRUE(p == NULL);
    EXPECT(api->buffer_map(inst, dev, up, NULL), RHIFT_INVALID_ARG);
    EXPECT(api->buffer_map(inst, other, up, &p), RHIFT_WRONG_DEVICE);
    EXPECT(api->buffer_map(inst, dev, up, &p), RHIFT_OK);
    EXPECT_TRUE(p != NULL && ((uintptr_t)p & 15) == 0);
    void *q = NULL;
    EXPECT(api->buffer_map(inst, dev, rb, &q), RHIFT_OK);
    EXPECT_TRUE(q != NULL && q != p);
    uint8_t bytes[80];
    for (int i = 0; i < 80; i++) bytes[i] = (uint8_t)(i + 1);
    EXPECT(api->buffer_write(inst, dev, up, 0, bytes, 64), RHIFT_OK);
    EXPECT_TRUE(p && memcmp(p, bytes, 64) == 0);
    EXPECT(api->buffer_write(inst, dev, up, 60, bytes, 4), RHIFT_OK);
    EXPECT_TRUE(p && ((uint8_t *)p)[60] == 1 && ((uint8_t *)p)[63] == 4);
    EXPECT(api->buffer_write(inst, dev, up, 61, bytes, 4), RHIFT_INVALID_ARG);
    EXPECT(api->buffer_write(inst, dev, up, 0, bytes, 65), RHIFT_INVALID_ARG);
    EXPECT(api->buffer_write(inst, dev, up, 65, bytes, 0), RHIFT_INVALID_ARG);
    EXPECT(api->buffer_write(inst, dev, up, 8, bytes, UINT64_MAX), RHIFT_INVALID_ARG);
    EXPECT(api->buffer_write(inst, dev, up, UINT64_MAX, bytes, 2), RHIFT_INVALID_ARG);
    EXPECT(api->buffer_write(inst, dev, up, 64, bytes, 0), RHIFT_OK);
    EXPECT(api->buffer_write(inst, dev, up, 0, NULL, 4), RHIFT_INVALID_ARG);
    EXPECT(api->buffer_write(inst, dev, gpu, 0, bytes, 4), RHIFT_INVALID_ARG);
    EXPECT(api->buffer_write(inst, dev, rb, 0, bytes, 4), RHIFT_INVALID_ARG);
    EXPECT(api->buffer_write(inst, other, up, 0, bytes, 4), RHIFT_WRONG_DEVICE);
    EXPECT(api->buffer_destroy(inst, dev, rb), RHIFT_OK);
    EXPECT(api->buffer_map(inst, dev, rb, &q), RHIFT_STALE_HANDLE);

    /* Texture validation. */
    RhiftDeviceCaps caps;
    memset(&caps, 0, sizeof caps);
    caps.size = sizeof caps;
    EXPECT(api->device_caps(inst, dev, &caps), RHIFT_OK);
    RhiftTexture tex = { 0 }, t2 = { 0 }, tbad = { 0 };
    RhiftTextureDesc td = texture_desc(RHIFT_FORMAT_RGBA8_UNORM, RHIFT_TEXTURE_USAGE_SAMPLED, 0, 4);
    EXPECT(api->texture_create(inst, dev, &td, &tbad), RHIFT_INVALID_ARG);
    td.width = 4; td.height = 0;
    EXPECT(api->texture_create(inst, dev, &td, &tbad), RHIFT_INVALID_ARG);
    td.height = caps.max_texture_2d + 1;
    EXPECT(api->texture_create(inst, dev, &td, &tbad), RHIFT_INVALID_ARG);
    td.height = caps.max_texture_2d;
    EXPECT(api->texture_create(inst, dev, &td, &t2), RHIFT_OK);
    EXPECT(api->texture_destroy(inst, dev, t2), RHIFT_OK);
    td.height = 4; td.format = RHIFT_FORMAT_UNDEFINED;
    EXPECT(api->texture_create(inst, dev, &td, &tbad), RHIFT_INVALID_ARG);
    td.format = 11;
    EXPECT(api->texture_create(inst, dev, &td, &tbad), RHIFT_INVALID_ARG);
    td.format = RHIFT_FORMAT_RGBA8_UNORM; td.usage = 0;
    EXPECT(api->texture_create(inst, dev, &td, &tbad), RHIFT_INVALID_ARG);
    td.usage = 0x100;
    EXPECT(api->texture_create(inst, dev, &td, &tbad), RHIFT_UNSUPPORTED);
    td.usage = RHIFT_TEXTURE_USAGE_SAMPLED; td.dim = RHIFT_TEXTURE_DIM_3D;
    EXPECT(api->texture_create(inst, dev, &td, &tbad), RHIFT_UNSUPPORTED);
    td.dim = 4;
    EXPECT(api->texture_create(inst, dev, &td, &tbad), RHIFT_INVALID_ARG);
    td.dim = RHIFT_TEXTURE_DIM_2D;
    {   /* 2.4b: mips (was UNSUPPORTED): full chain max, attachments one mip. */
        RhiftTextureDesc mt = td;
        RhiftTexture mtex = { 0 };
        mt.width = 64; mt.height = 64; mt.usage = RHIFT_TEXTURE_USAGE_SAMPLED;
        mt.mip_count = 7;
        EXPECT(api->texture_create(inst, dev, &mt, &mtex), RHIFT_OK);
        EXPECT(api->texture_destroy(inst, dev, mtex), RHIFT_OK);
        mt.mip_count = 8;
        EXPECT(api->texture_create(inst, dev, &mt, &tbad), RHIFT_INVALID_ARG);
        mt.mip_count = 0xFFFFFFFFu;
        EXPECT(api->texture_create(inst, dev, &mt, &tbad), RHIFT_INVALID_ARG);
        mt.width = 1; mt.height = 1; mt.mip_count = 2;
        EXPECT(api->texture_create(inst, dev, &mt, &tbad), RHIFT_INVALID_ARG);
        mt.width = 64; mt.usage = RHIFT_TEXTURE_USAGE_COLOR_ATTACHMENT;
        EXPECT(api->texture_create(inst, dev, &mt, &tbad), RHIFT_UNSUPPORTED);
        EXPECT_TRUE(tbad.v == 0);
    }
    td.mip_count = 1; td.depth_or_layers = 6;
    EXPECT(api->texture_create(inst, dev, &td, &tbad), RHIFT_UNSUPPORTED);
    td.depth_or_layers = 0; td.sample_count = 4;
    EXPECT(api->texture_create(inst, dev, &td, &tbad), RHIFT_UNSUPPORTED);
    td.sample_count = 1; td.memory = RHIFT_MEMORY_UPLOAD;
    EXPECT(api->texture_create(inst, dev, &td, &tbad), RHIFT_UNSUPPORTED);
    td.memory = 3;
    EXPECT(api->texture_create(inst, dev, &td, &tbad), RHIFT_INVALID_ARG);
    EXPECT_TRUE(RHIFT_TEXTURE_FLAG_CONCURRENT == 0x1u && RHIFT_TEXTURE_FLAG_DEDICATED == 0x2u);
    td.memory = RHIFT_MEMORY_DEVICE; td.flags = RHIFT_TEXTURE_FLAG_CONCURRENT; /* reserved (F6) */
    EXPECT(api->texture_create(inst, dev, &td, &tbad), RHIFT_UNSUPPORTED);
    td.flags = RHIFT_TEXTURE_FLAG_DEDICATED;
    EXPECT(api->texture_create(inst, dev, &td, &tbad), RHIFT_UNSUPPORTED);
    td.flags = RHIFT_TEXTURE_FLAG_CLEAR_VALUE | 0x8u;
    EXPECT(api->texture_create(inst, dev, &td, &tbad), RHIFT_UNSUPPORTED);
    /* H0-2 clear value tail: 64-B (pre-tail) desc valid, < 64 refused, unknown nonzero bytes past 88 refused. */
    EXPECT_TRUE(sizeof td == 88 && offsetof(RhiftTextureDesc, clear_color) == 64 &&
                offsetof(RhiftTextureDesc, clear_depth) == 80 && offsetof(RhiftTextureDesc, clear_stencil) == 84);
    EXPECT_TRUE(RHIFT_TEXTURE_FLAG_CLEAR_VALUE == 0x4u);
    /* H.2b OC3: CLEAR_VALUE needs COLOR_ATTACHMENT usage; clear_* fields the texture does not use must be 0 (bytes:
       -0.0 counts as set). Color formats: clear_depth / clear_stencil unused. */
    td.flags = RHIFT_TEXTURE_FLAG_CLEAR_VALUE;
    td.clear_color[0] = 0.25f; td.clear_color[3] = 1.0f;
    EXPECT(api->texture_create(inst, dev, &td, &tbad), RHIFT_INVALID_ARG); /* SAMPLED only */
    memset(td.clear_color, 0, sizeof td.clear_color);
    EXPECT(api->texture_create(inst, dev, &td, &tbad), RHIFT_INVALID_ARG); /* also with a zero value */
    td.usage = RHIFT_TEXTURE_USAGE_SAMPLED | RHIFT_TEXTURE_USAGE_COLOR_ATTACHMENT;
    td.clear_color[0] = 0.25f; td.clear_color[3] = 1.0f;
    EXPECT(api->texture_create(inst, dev, &td, &t2), RHIFT_OK);
    EXPECT(api->texture_destroy(inst, dev, t2), RHIFT_OK);
    td.clear_depth = 1.0f;
    EXPECT(api->texture_create(inst, dev, &td, &tbad), RHIFT_INVALID_ARG); /* depth value on a color format */
    td.clear_depth = 0; td.clear_stencil = 7;
    EXPECT(api->texture_create(inst, dev, &td, &tbad), RHIFT_INVALID_ARG);
    td.clear_stencil = 0;
    td.flags = 0; /* a clear value without the flag */
    EXPECT(api->texture_create(inst, dev, &td, &tbad), RHIFT_INVALID_ARG);
    memset(td.clear_color, 0, sizeof td.clear_color); td.clear_color[2] = -0.0f;
    EXPECT(api->texture_create(inst, dev, &td, &tbad), RHIFT_INVALID_ARG);
    td.clear_color[2] = 0; td.clear_depth = 0.5f;
    EXPECT(api->texture_create(inst, dev, &td, &tbad), RHIFT_INVALID_ARG);
    td.clear_depth = 0; td.clear_stencil = 1;
    EXPECT(api->texture_create(inst, dev, &td, &tbad), RHIFT_INVALID_ARG);
    td.clear_stencil = 0;
    EXPECT(api->texture_create(inst, dev, &td, &t2), RHIFT_OK); /* all zero without the flag */
    EXPECT(api->texture_destroy(inst, dev, t2), RHIFT_OK);
    EXPECT_TRUE(tbad.v == 0);
    td.usage = RHIFT_TEXTURE_USAGE_SAMPLED;
    struct { RhiftTextureDesc d; uint32_t extra; } wide_td;
    memset(&wide_td, 0, sizeof wide_td);
    wide_td.d = texture_desc(RHIFT_FORMAT_RGBA8_UNORM, RHIFT_TEXTURE_USAGE_SAMPLED, 4, 4);
    wide_td.d.size = sizeof wide_td;
    EXPECT(api->texture_create(inst, dev, &wide_td.d, &t2), RHIFT_OK);
    EXPECT(api->texture_destroy(inst, dev, t2), RHIFT_OK);
    wide_td.extra = 1;
    EXPECT(api->texture_create(inst, dev, &wide_td.d, &tbad), RHIFT_UNSUPPORTED);
    wide_td.d.size = 64; /* old host: tail not read (extra / clear_* past 64 never seen: no clear value) */
    wide_td.d.clear_color[0] = 1.0f;
    EXPECT(api->texture_create(inst, dev, &wide_td.d, &t2), RHIFT_OK);
    EXPECT(api->texture_destroy(inst, dev, t2), RHIFT_OK);
    wide_td.d.flags = RHIFT_TEXTURE_FLAG_CLEAR_VALUE; /* SAMPLED only: refused at any size */
    EXPECT(api->texture_create(inst, dev, &wide_td.d, &tbad), RHIFT_INVALID_ARG);
    wide_td.d.usage = RHIFT_TEXTURE_USAGE_COLOR_ATTACHMENT; /* 64 B + flag = clear value 0 */
    EXPECT(api->texture_create(inst, dev, &wide_td.d, &t2), RHIFT_OK);
    EXPECT(api->texture_destroy(inst, dev, t2), RHIFT_OK);
    wide_td.d.size = 60;
    EXPECT(api->texture_create(inst, dev, &wide_td.d, &tbad), RHIFT_INVALID_ARG);
    memset(td.clear_color, 0, sizeof td.clear_color); td.clear_depth = 0; td.clear_stencil = 0;
    td.flags = 0; td.view_formats[0] = RHIFT_FORMAT_BGRA8_UNORM;
    EXPECT(api->texture_create(inst, dev, &td, &tbad), RHIFT_INVALID_ARG);
    td.view_formats[0] = 12;
    EXPECT(api->texture_create(inst, dev, &td, &tbad), RHIFT_INVALID_ARG);
    EXPECT_TRUE(tbad.v == 0);
    td.view_formats[0] = RHIFT_FORMAT_RGBA8_SRGB;
    td.usage = RHIFT_TEXTURE_USAGE_SAMPLED | RHIFT_TEXTURE_USAGE_COLOR_ATTACHMENT;
    EXPECT(api->texture_create(inst, dev, &td, &tex), RHIFT_OK);

    /* Views. */
    RhiftTextureViewDesc vd = view_desc();
    RhiftTextureView view = { 0 }, view2 = { 0 }, vbad = { 0 };
    EXPECT(api->texture_view_create(inst, dev, tex, &vd, &view), RHIFT_OK);
    vd.format = RHIFT_FORMAT_RGBA8_UNORM;
    EXPECT(api->texture_view_create(inst, dev, tex, &vd, &view2), RHIFT_OK);
    vd.format = RHIFT_FORMAT_RGBA8_SRGB; /* H0-6: listed cast format */
    RhiftTextureView cast = { 0 };
    EXPECT(api->texture_view_create(inst, dev, tex, &vd, &cast), RHIFT_OK);
    EXPECT(api->texture_view_destroy(inst, dev, cast), RHIFT_OK);
    vd.format = RHIFT_FORMAT_BGRA8_SRGB; /* other class */
    EXPECT(api->texture_view_create(inst, dev, tex, &vd, &vbad), RHIFT_INVALID_ARG);
    RhiftTextureDesc plain_d = texture_desc(RHIFT_FORMAT_RGBA8_UNORM, RHIFT_TEXTURE_USAGE_SAMPLED, 4, 4);
    RhiftTexture plain = { 0 };
    EXPECT(api->texture_create(inst, dev, &plain_d, &plain), RHIFT_OK);
    vd.format = RHIFT_FORMAT_RGBA8_SRGB; /* same class, not listed */
    EXPECT(api->texture_view_create(inst, dev, plain, &vd, &vbad), RHIFT_INVALID_ARG);
    EXPECT(api->texture_destroy(inst, dev, plain), RHIFT_OK);
    vd.format = RHIFT_FORMAT_BGRA8_UNORM;
    EXPECT(api->texture_view_create(inst, dev, tex, &vd, &vbad), RHIFT_INVALID_ARG);
    vd.format = 0; vd.mip_base = 1;
    EXPECT(api->texture_view_create(inst, dev, tex, &vd, &vbad), RHIFT_INVALID_ARG);
    vd.mip_base = 0; vd.mip_count = 2;
    EXPECT(api->texture_view_create(inst, dev, tex, &vd, &vbad), RHIFT_INVALID_ARG);
    vd.mip_count = 0; vd.flags = 1;
    EXPECT(api->texture_view_create(inst, dev, tex, &vd, &vbad), RHIFT_UNSUPPORTED);
    vd.flags = 0;
    EXPECT(api->texture_view_create(inst, other, tex, &vd, &vbad), RHIFT_WRONG_DEVICE);
    RhiftTexture buf_as_tex = { up.v };
    EXPECT(api->texture_view_create(inst, dev, buf_as_tex, &vd, &vbad), RHIFT_INVALID_ARG);
    EXPECT(api->texture_view_create(inst, dev, tex, NULL, &vbad), RHIFT_INVALID_ARG);
    EXPECT_TRUE(vbad.v == 0);
    RhiftTextureDesc cd = texture_desc(RHIFT_FORMAT_R32_UINT, RHIFT_TEXTURE_USAGE_COPY_DST, 8, 8);
    RhiftTexture copy_only = { 0 };
    EXPECT(api->texture_create(inst, dev, &cd, &copy_only), RHIFT_OK);
    EXPECT(api->texture_view_create(inst, dev, copy_only, &vd, &vbad), RHIFT_INVALID_ARG);
    EXPECT(api->texture_view_destroy(inst, dev, view2), RHIFT_OK);
    EXPECT(api->texture_view_destroy(inst, dev, view2), RHIFT_STALE_HANDLE);
    RhiftTextureView tex_as_view = { tex.v };
    EXPECT(api->texture_view_destroy(inst, dev, tex_as_view), RHIFT_INVALID_ARG);

    /* Cascade: texture_destroy makes its views stale; device_destroy / instance_destroy free the rest. */
    EXPECT(api->texture_view_create(inst, dev, tex, &vd, &view2), RHIFT_OK);
    EXPECT(api->texture_destroy(inst, dev, tex), RHIFT_OK);
    EXPECT(api->texture_view_destroy(inst, dev, view), RHIFT_STALE_HANDLE);
    EXPECT(api->texture_view_destroy(inst, dev, view2), RHIFT_STALE_HANDLE);
    EXPECT(api->texture_destroy(inst, dev, tex), RHIFT_STALE_HANDLE);
    EXPECT(api->texture_create(inst, other, &td, &tex), RHIFT_OK);
    EXPECT(api->texture_view_create(inst, other, tex, &vd, &view), RHIFT_OK);
    EXPECT(api->device_destroy(inst, dev), RHIFT_OK);
    EXPECT(api->buffer_write(inst, dev, up, 0, bytes, 4), RHIFT_STALE_HANDLE);
    EXPECT(api->texture_destroy(inst, dev, copy_only), RHIFT_STALE_HANDLE);
    EXPECT(api->instance_destroy(inst), RHIFT_OK); /* other + its texture + view still live */
    EXPECT_TRUE(g_allocs == g_frees);
}

/* 1.7 P pipeline layouts + graphics pipelines on NONE: validation, container checks (NONE takes DXBC or SPIR-V),
   root budget, layout lifetime (a pipeline keeps its layout), device-destroy cascade. Fake blobs: headers only. */
static uint32_t g_spirv[5] = { 0x07230203u, 0x00010600u, 0, 1, 0 };
static uint32_t g_dxbc[12];

static void make_dxbc(void)
{
    memset(g_dxbc, 0, sizeof g_dxbc);
    g_dxbc[0] = 0x43425844u;   /* "DXBC" */
    g_dxbc[1] = 0x12345678u;   /* digest: nonzero = signed */
    g_dxbc[5] = 1;             /* version */
    g_dxbc[6] = sizeof g_dxbc; /* total size (48) */
    g_dxbc[7] = 1;             /* one chunk */
    g_dxbc[8] = 36;            /* chunk offset */
    g_dxbc[9] = 0x4C495844u;   /* "DXIL" fourcc at 36 */
    g_dxbc[10] = 4;            /* chunk body: 4 bytes at 44 */
}

static RhiftGraphicsPipelineDesc pipe_desc(RhiftPipelineLayout layout, const void *vs, uint64_t vs_size)
{
    RhiftGraphicsPipelineDesc d;
    memset(&d, 0, sizeof d);
    d.size = sizeof d;
    d.layout = layout;
    d.vertex.bytes = vs; d.vertex.byte_size = vs_size; d.vertex.entry = "vs_main";
    d.fragment.bytes = vs; d.fragment.byte_size = vs_size; d.fragment.entry = "ps_main";
    d.color_count = 1;
    d.colors[0].format = RHIFT_FORMAT_RGBA8_UNORM;
    return d;
}

/* M2 2.4d layout family on `sd` (sets[0] = b[0] UB, b[1] 2D texture, b[2] static sampler; valid on entry, restored). */
static void test_layout_family(RhiftInstance inst, RhiftDevice dev, RhiftPipelineLayoutDesc *sd, RhiftLayoutBinding *b,
                               RhiftLayoutSet *sets)
{
    RhiftPipelineLayout l = { 0 }, bad = { 0 };
    EXPECT_TRUE(sizeof(RhiftLayoutBinding) == 64 && sizeof(RhiftLayoutSet) == 24);
    /* count: 0 / 1 = one binding; arrays (T2) + the runtime sentinel UNSUPPORTED; INVALID_ARG rules come first. */
    static const uint32_t counts[] = { 2, 64, 0xFFFFFFFEu, RHIFT_BINDING_COUNT_RUNTIME };
    for (size_t i = 0; i < sizeof counts / sizeof counts[0]; i++) {
        b[1].count = counts[i];
        EXPECT(api->pipeline_layout_create(inst, dev, sd, &bad), RHIFT_UNSUPPORTED);
        EXPECT_TRUE(bad.v == 0);
    }
    b[1].count = 2; b[0].shape = RHIFT_SHAPE_2D;
    EXPECT(api->pipeline_layout_create(inst, dev, sd, &bad), RHIFT_INVALID_ARG);
    b[0].shape = 0;
    b[0].count = RHIFT_BINDING_COUNT_RUNTIME; b[1].count = 1;
    EXPECT(api->pipeline_layout_create(inst, dev, sd, &bad), RHIFT_UNSUPPORTED);
    b[0].count = 1; b[2].count = 1;
    EXPECT(api->pipeline_layout_create(inst, dev, sd, &l), RHIFT_OK);
    EXPECT(api->pipeline_layout_destroy(inst, dev, l), RHIFT_OK);
    b[0].count = b[1].count = b[2].count = 0;
    /* Reserved binding flags (F9) + unknown bits. */
    b[1].flags = RHIFT_BINDING_FLAG_PARTIALLY_BOUND;
    EXPECT(api->pipeline_layout_create(inst, dev, sd, &bad), RHIFT_UNSUPPORTED);
    b[1].flags = RHIFT_BINDING_FLAG_UPDATE_AFTER_BIND;
    EXPECT(api->pipeline_layout_create(inst, dev, sd, &bad), RHIFT_UNSUPPORTED);
    b[1].flags = 0x10;
    EXPECT(api->pipeline_layout_create(inst, dev, sd, &bad), RHIFT_UNSUPPORTED);
    b[1].flags = RHIFT_BINDING_FLAG_DYNAMIC_OFFSET; /* still a per-kind INVALID_ARG */
    EXPECT(api->pipeline_layout_create(inst, dev, sd, &bad), RHIFT_INVALID_ARG);
    b[1].flags = 0;
    /* MS shapes reserved (M3); past them INVALID_ARG. */
    b[1].shape = RHIFT_SHAPE_2D_MS;
    EXPECT(api->pipeline_layout_create(inst, dev, sd, &bad), RHIFT_UNSUPPORTED);
    b[1].shape = RHIFT_SHAPE_2D_MS_ARRAY;
    EXPECT(api->pipeline_layout_create(inst, dev, sd, &bad), RHIFT_UNSUPPORTED);
    b[1].shape = 9;
    EXPECT(api->pipeline_layout_create(inst, dev, sd, &bad), RHIFT_INVALID_ARG);
    b[1].shape = RHIFT_SHAPE_2D;
    /* format: storage textures only. */
    b[1].format = RHIFT_FORMAT_RGBA8_UNORM;
    EXPECT(api->pipeline_layout_create(inst, dev, sd, &bad), RHIFT_INVALID_ARG);
    b[1].format = 0; b[0].format = 1;
    EXPECT(api->pipeline_layout_create(inst, dev, sd, &bad), RHIFT_INVALID_ARG);
    b[0].format = 0;
    /* compare / max_anisotropy: static samplers only; on one, compare + aniso > 1 UNSUPPORTED (M3), aniso > 16 bad. */
    b[0].compare = 1;
    EXPECT(api->pipeline_layout_create(inst, dev, sd, &bad), RHIFT_INVALID_ARG);
    b[0].compare = 0; b[1].max_anisotropy = 1;
    EXPECT(api->pipeline_layout_create(inst, dev, sd, &bad), RHIFT_INVALID_ARG);
    b[1].max_anisotropy = 0;
    b[2].compare = 1;
    EXPECT(api->pipeline_layout_create(inst, dev, sd, &bad), RHIFT_UNSUPPORTED);
    b[2].compare = 0; b[2].max_anisotropy = 16;
    EXPECT(api->pipeline_layout_create(inst, dev, sd, &bad), RHIFT_UNSUPPORTED);
    b[2].max_anisotropy = 17;
    EXPECT(api->pipeline_layout_create(inst, dev, sd, &bad), RHIFT_INVALID_ARG);
    b[2].max_anisotropy = 1;
    EXPECT(api->pipeline_layout_create(inst, dev, sd, &l), RHIFT_OK);
    EXPECT(api->pipeline_layout_destroy(inst, dev, l), RHIFT_OK);
    b[2].max_anisotropy = 0;
    /* stages: RHIFT_STAGE_* mask, other bits INVALID_ARG. */
    b[0].stages = RHIFT_STAGE_VERTEX | RHIFT_STAGE_FRAGMENT; b[1].stages = RHIFT_STAGE_FRAGMENT;
    b[2].stages = RHIFT_STAGE_COMPUTE;
    EXPECT(api->pipeline_layout_create(inst, dev, sd, &l), RHIFT_OK);
    EXPECT(api->pipeline_layout_destroy(inst, dev, l), RHIFT_OK);
    b[1].stages = 0x8;
    EXPECT(api->pipeline_layout_create(inst, dev, sd, &bad), RHIFT_INVALID_ARG);
    b[0].stages = b[1].stages = b[2].stages = 0;
    /* B9: read-write storage (buffer READ_WRITE, any STORAGE_TEXTURE) needs STORAGE_RW -> UNSUPPORTED. */
    RhiftLayoutBinding keep = b[1];
    memset(&b[1], 0, sizeof b[1]);
    b[1].binding = 1; b[1].kind = RHIFT_BINDING_KIND_STORAGE_BUFFER; b[1].access = RHIFT_ACCESS_READ; b[1].stride = 16;
    EXPECT(api->pipeline_layout_create(inst, dev, sd, &l), RHIFT_OK);
    EXPECT(api->pipeline_layout_destroy(inst, dev, l), RHIFT_OK);
    b[1].access = RHIFT_ACCESS_READ_WRITE;
    EXPECT(api->pipeline_layout_create(inst, dev, sd, &bad), RHIFT_UNSUPPORTED);
    b[1].stride = 3; /* INVALID_ARG before the feature gate */
    EXPECT(api->pipeline_layout_create(inst, dev, sd, &bad), RHIFT_INVALID_ARG);
    memset(&b[1], 0, sizeof b[1]);
    b[1].binding = 1; b[1].kind = RHIFT_BINDING_KIND_STORAGE_TEXTURE; b[1].shape = RHIFT_SHAPE_2D;
    b[1].texel = RHIFT_TEXEL_FLOAT; b[1].texel_components = 4;
    EXPECT(api->pipeline_layout_create(inst, dev, sd, &bad), RHIFT_UNSUPPORTED);
    b[1].format = RHIFT_FORMAT_RGBA8_UNORM;
    EXPECT(api->pipeline_layout_create(inst, dev, sd, &bad), RHIFT_UNSUPPORTED);
    b[1].shape = 0;
    EXPECT(api->pipeline_layout_create(inst, dev, sd, &bad), RHIFT_INVALID_ARG);
    b[1] = keep;
    /* F11 set flags + F12 layout flags reserved. */
    sets[0].flags = RHIFT_SET_FLAG_UPDATE_AFTER_BIND;
    EXPECT(api->pipeline_layout_create(inst, dev, sd, &bad), RHIFT_UNSUPPORTED);
    sets[0].flags = 0; sets[1].reserved0 = 1;
    EXPECT(api->pipeline_layout_create(inst, dev, sd, &bad), RHIFT_UNSUPPORTED);
    sets[1].reserved0 = 0;
    sd->flags = RHIFT_LAYOUT_FLAG_DESCRIPTOR_HEAP;
    EXPECT(api->pipeline_layout_create(inst, dev, sd, &bad), RHIFT_UNSUPPORTED);
    sd->flags = 0;
    EXPECT_TRUE(bad.v == 0);
    EXPECT(api->pipeline_layout_create(inst, dev, sd, &l), RHIFT_OK);
    EXPECT(api->pipeline_layout_destroy(inst, dev, l), RHIFT_OK);
}

static void test_pipelines(void)
{
    RhiftInstanceDesc id = instance_desc();
    id.alloc_fn = count_alloc; id.free_fn = count_free;
    g_allocs = g_frees = 0;
    RhiftInstance inst = NULL;
    EXPECT(api->instance_create(&id, &inst), RHIFT_OK);
    if (!inst) return;
    RhiftDeviceDesc dd = { .size = sizeof dd };
    RhiftDevice dev = { 0 }, other = { 0 };
    EXPECT(api->device_create(inst, &dd, &dev), RHIFT_OK);
    EXPECT(api->device_create(inst, &dd, &other), RHIFT_OK);
    make_dxbc();

    /* Layouts: push block rules. */
    RhiftPushConstantsDesc push = { 32, 7, 0, 0 };
    RhiftPipelineLayoutDesc ld = { sizeof ld, 0, &push, NULL, 0, 0 };
    RhiftPipelineLayout layout = { 0 }, bad = { 0 };
    EXPECT(api->pipeline_layout_create(inst, dev, &ld, &layout), RHIFT_OK);
    EXPECT_TRUE(layout.v != 0);
    push.size = 6;
    EXPECT(api->pipeline_layout_create(inst, dev, &ld, &bad), RHIFT_INVALID_ARG);
    EXPECT_TRUE(bad.v == 0);
    push.size = 132;
    EXPECT(api->pipeline_layout_create(inst, dev, &ld, &bad), RHIFT_INVALID_ARG);
    push.size = 0;
    EXPECT(api->pipeline_layout_create(inst, dev, &ld, &bad), RHIFT_INVALID_ARG);
    push.size = 128; push.d3d_space = 64;
    EXPECT(api->pipeline_layout_create(inst, dev, &ld, &bad), RHIFT_INVALID_ARG);
    push.d3d_space = 7; push.reserved0 = 1;
    EXPECT(api->pipeline_layout_create(inst, dev, &ld, &bad), RHIFT_UNSUPPORTED);
    push.reserved0 = 0; push.size = 32;
    ld.flags = 1;
    EXPECT(api->pipeline_layout_create(inst, dev, &ld, &bad), RHIFT_UNSUPPORTED);
    ld.flags = 0;
    EXPECT(api->pipeline_layout_create(inst, dev, NULL, &bad), RHIFT_INVALID_ARG);
    EXPECT(api->pipeline_layout_create(inst, dev, &ld, NULL), RHIFT_INVALID_ARG);
    RhiftPipelineLayoutDesc empty = { sizeof empty, 0, NULL, NULL, 0, 0 };
    RhiftPipelineLayout none_layout = { 0 };
    EXPECT(api->pipeline_layout_create(inst, dev, &empty, &none_layout), RHIFT_OK);

    /* Sets + bindings. */
    RhiftLayoutBinding b[3];
    memset(b, 0, sizeof b);
    b[0].binding = 0; b[0].kind = RHIFT_BINDING_KIND_UNIFORM_BUFFER;
    b[1].binding = 1; b[1].kind = RHIFT_BINDING_KIND_TEXTURE; b[1].shape = RHIFT_SHAPE_2D; b[1].texel = RHIFT_TEXEL_FLOAT;
    b[1].texel_components = 4;
    b[2].binding = 2; b[2].kind = RHIFT_BINDING_KIND_SAMPLER; b[2].flags = RHIFT_BINDING_FLAG_STATIC_SAMPLER;
    b[2].filter = RHIFT_FILTER_LINEAR; b[2].address = RHIFT_ADDRESS_WRAP;
    RhiftLayoutSet sets[2] = { { 0, 3, b, 0, 0 }, { 1, 0, NULL, 0, 0 } };
    RhiftPipelineLayoutDesc sd = { sizeof sd, 0, &push, sets, 2, 0 };
    RhiftPipelineLayout with_sets = { 0 };
    EXPECT(api->pipeline_layout_create(inst, dev, &sd, &with_sets), RHIFT_OK);
    b[2].binding = 1; /* duplicate binding in a set */
    EXPECT(api->pipeline_layout_create(inst, dev, &sd, &bad), RHIFT_INVALID_ARG);
    b[2].binding = 2;
    sets[1].set = 0; /* duplicate set */
    EXPECT(api->pipeline_layout_create(inst, dev, &sd, &bad), RHIFT_INVALID_ARG);
    sets[1].set = 8;
    EXPECT(api->pipeline_layout_create(inst, dev, &sd, &bad), RHIFT_INVALID_ARG);
    sets[1].set = 1;
    b[0].shape = RHIFT_SHAPE_2D; /* a field the kind does not use */
    EXPECT(api->pipeline_layout_create(inst, dev, &sd, &bad), RHIFT_INVALID_ARG);
    b[0].shape = 0;
    b[1].kind = 9;
    EXPECT(api->pipeline_layout_create(inst, dev, &sd, &bad), RHIFT_INVALID_ARG);
    b[1].kind = RHIFT_BINDING_KIND_TEXTURE;
    b[0].binding = 64;
    EXPECT(api->pipeline_layout_create(inst, dev, &sd, &bad), RHIFT_INVALID_ARG);
    b[0].binding = 0; b[0].reserved0 = 1;
    EXPECT(api->pipeline_layout_create(inst, dev, &sd, &bad), RHIFT_UNSUPPORTED);
    b[0].reserved0 = 0;
    test_layout_family(inst, dev, &sd, b, sets);
    push.d3d_space = 0; /* push slot (space 0, register 0) == declared (set 0, binding 0) */
    EXPECT(api->pipeline_layout_create(inst, dev, &sd, &bad), RHIFT_INVALID_ARG);
    push.d3d_space = 7;
    sets[0].bindings = NULL;
    EXPECT(api->pipeline_layout_create(inst, dev, &sd, &bad), RHIFT_INVALID_ARG);
    sets[0].bindings = b;

    /* Root budget: push 128 B (32) + 17 dynamic UBs (34) = 66 > 64 -> UNSUPPORTED; 16 (64) fits. */
    RhiftLayoutBinding dyn[17];
    memset(dyn, 0, sizeof dyn);
    for (uint32_t i = 0; i < 17; i++) {
        dyn[i].binding = i; dyn[i].kind = RHIFT_BINDING_KIND_UNIFORM_BUFFER;
        dyn[i].flags = RHIFT_BINDING_FLAG_DYNAMIC_OFFSET;
    }
    RhiftPushConstantsDesc big = { 128, 7, 0, 0 };
    RhiftLayoutSet dset = { 0, 17, dyn, 0, 0 };
    RhiftPipelineLayoutDesc bd = { sizeof bd, 0, &big, &dset, 1, 0 };
    EXPECT(api->pipeline_layout_create(inst, dev, &bd, &bad), RHIFT_UNSUPPORTED);
    dset.binding_count = 16;
    RhiftPipelineLayout budget = { 0 };
    EXPECT(api->pipeline_layout_create(inst, dev, &bd, &budget), RHIFT_OK);
    EXPECT(api->pipeline_layout_destroy(inst, dev, budget), RHIFT_OK);
    EXPECT(api->pipeline_layout_destroy(inst, dev, budget), RHIFT_STALE_HANDLE);

    /* Pipelines: SPIR-V and DXBC both pass on NONE. */
    RhiftPipeline pipe = { 0 }, pbad = { 0 };
    RhiftGraphicsPipelineDesc pd = pipe_desc(layout, g_spirv, sizeof g_spirv);
    EXPECT(api->graphics_pipeline_create(inst, dev, &pd, &pipe), RHIFT_OK);
    EXPECT_TRUE(pipe.v != 0);
    EXPECT(api->pipeline_destroy(inst, dev, pipe), RHIFT_OK);
    pd = pipe_desc(layout, g_dxbc, sizeof g_dxbc);
    EXPECT(api->graphics_pipeline_create(inst, dev, &pd, &pipe), RHIFT_OK);
    /* Fragment absent. */
    memset(&pd.fragment, 0, sizeof pd.fragment);
    RhiftPipeline vs_only = { 0 };
    EXPECT(api->graphics_pipeline_create(inst, dev, &pd, &vs_only), RHIFT_OK);
    pd.vertex.bytes = NULL;
    EXPECT(api->graphics_pipeline_create(inst, dev, &pd, &pbad), RHIFT_INVALID_ARG);
    EXPECT_TRUE(pbad.v == 0);
    pd = pipe_desc(layout, g_dxbc, sizeof g_dxbc);
    /* Container checks. */
    pd.vertex.byte_size = 40; /* header size != byte_size */
    EXPECT(api->graphics_pipeline_create(inst, dev, &pd, &pbad), RHIFT_INVALID_ARG);
    pd.vertex.byte_size = 16; /* truncated */
    EXPECT(api->graphics_pipeline_create(inst, dev, &pd, &pbad), RHIFT_INVALID_ARG);
    pd.vertex.byte_size = sizeof g_dxbc;
    g_dxbc[1] = 0; /* unsigned */
    EXPECT(api->graphics_pipeline_create(inst, dev, &pd, &pbad), RHIFT_INVALID_ARG);
    g_dxbc[1] = 0x12345678u; g_dxbc[10] = 5; /* chunk body past the end */
    EXPECT(api->graphics_pipeline_create(inst, dev, &pd, &pbad), RHIFT_INVALID_ARG);
    g_dxbc[10] = 4; g_dxbc[8] = 44; /* chunk header past the end */
    EXPECT(api->graphics_pipeline_create(inst, dev, &pd, &pbad), RHIFT_INVALID_ARG);
    g_dxbc[8] = 36; g_dxbc[7] = 100; /* chunk table past the end */
    EXPECT(api->graphics_pipeline_create(inst, dev, &pd, &pbad), RHIFT_INVALID_ARG);
    g_dxbc[7] = 1; g_dxbc[0] = 0x43425845u; /* bad magic */
    EXPECT(api->graphics_pipeline_create(inst, dev, &pd, &pbad), RHIFT_INVALID_ARG);
    g_dxbc[0] = 0x43425844u;
    pd.vertex.byte_size = (uint64_t)RHIFT_MAX_SHADER_BLOB_BYTES + 1;
    EXPECT(api->graphics_pipeline_create(inst, dev, &pd, &pbad), RHIFT_INVALID_ARG);
    pd.vertex.byte_size = sizeof g_dxbc;
    pd.fragment.bytes = g_spirv; pd.fragment.byte_size = 18; /* SPIR-V magic, size % 4 != 0 */
    EXPECT(api->graphics_pipeline_create(inst, dev, &pd, &pbad), RHIFT_INVALID_ARG);
    pd.fragment.byte_size = sizeof g_spirv;
    pd.vertex.entry = "";
    EXPECT(api->graphics_pipeline_create(inst, dev, &pd, &pbad), RHIFT_INVALID_ARG);
    pd.vertex.entry = NULL;
    EXPECT(api->graphics_pipeline_create(inst, dev, &pd, &pbad), RHIFT_INVALID_ARG);
    pd.vertex.entry = "vs_main";
    /* H.1 A1: host bytes carry no alignment promise. An odd chunk offset (37: header + body bounds hold, the body
       size reads as 0), a blob at an odd address and descs / sized out structs at odd addresses all read like aligned
       ones (old code: misaligned u32 load -> safe-mode trap). */
    {
        static uint64_t raw[64]; /* 8-aligned base; +1 = odd */
        unsigned char *odd_bytes = (unsigned char *)raw + 1;
        RhiftPipeline odd = { 0 };
        g_dxbc[8] = 37;
        EXPECT(api->graphics_pipeline_create(inst, dev, &pd, &odd), RHIFT_OK);
        if (odd.v) EXPECT(api->pipeline_destroy(inst, dev, odd), RHIFT_OK);
        g_dxbc[8] = 36;
        memcpy(odd_bytes, g_dxbc, sizeof g_dxbc);
        RhiftGraphicsPipelineDesc md = pipe_desc(layout, odd_bytes, sizeof g_dxbc);
        odd.v = 0;
        EXPECT(api->graphics_pipeline_create(inst, dev, &md, &odd), RHIFT_OK);
        if (odd.v) EXPECT(api->pipeline_destroy(inst, dev, odd), RHIFT_OK);
        static uint64_t raw_desc[(sizeof(RhiftGraphicsPipelineDesc) + 16) / 8];
        unsigned char *odd_desc = (unsigned char *)raw_desc + 1;
        md = pipe_desc(layout, g_dxbc, sizeof g_dxbc);
        memcpy(odd_desc, &md, sizeof md);
        odd.v = 0;
        EXPECT(api->graphics_pipeline_create(inst, dev, (const RhiftGraphicsPipelineDesc *)(void *)odd_desc, &odd), RHIFT_OK);
        if (odd.v) EXPECT(api->pipeline_destroy(inst, dev, odd), RHIFT_OK);
        uint32_t bad_size = 2; /* size < 4 at an odd address: still read, still refused */
        memcpy(odd_desc, &bad_size, 4);
        EXPECT(api->graphics_pipeline_create(inst, dev, (const RhiftGraphicsPipelineDesc *)(void *)odd_desc, &odd), RHIFT_INVALID_ARG);
        static uint64_t raw_caps[(sizeof(RhiftDeviceCaps) + 16) / 8];
        unsigned char *odd_caps = (unsigned char *)raw_caps + 1;
        uint32_t caps_size = sizeof(RhiftDeviceCaps);
        memcpy(odd_caps, &caps_size, 4);
        EXPECT(api->device_caps(inst, dev, (RhiftDeviceCaps *)(void *)odd_caps), RHIFT_OK);
        RhiftDeviceCaps caps;
        memcpy(&caps, odd_caps, sizeof caps);
        EXPECT_TRUE(caps.size == sizeof caps && caps.max_texture_2d != 0);
    }
    /* Vertex input. */
    RhiftVertexStream vstream = { 16, 0, 0 };
    RhiftVertexAttr attrs[2] = {
        { 0, 0, "POSITION", RHIFT_VERTEX_FORMAT_FLOAT32X2, 0, 0, 0 },
        { 1, 0, "TEXCOORD", RHIFT_VERTEX_FORMAT_FLOAT32X2, 8, 0, 0 },
    };
    pd.streams = &vstream; pd.stream_count = 1; pd.attrs = attrs; pd.attr_count = 2;
    RhiftPipeline attr_pipe = { 0 };
    EXPECT(api->graphics_pipeline_create(inst, dev, &pd, &attr_pipe), RHIFT_OK);
    attrs[1].offset = 12; /* 12 + 8 > stride 16 */
    EXPECT(api->graphics_pipeline_create(inst, dev, &pd, &pbad), RHIFT_INVALID_ARG);
    attrs[1].offset = 6;
    EXPECT(api->graphics_pipeline_create(inst, dev, &pd, &pbad), RHIFT_INVALID_ARG);
    attrs[1].offset = 8; attrs[1].location = 0; /* duplicate location */
    EXPECT(api->graphics_pipeline_create(inst, dev, &pd, &pbad), RHIFT_INVALID_ARG);
    attrs[1].location = 1; attrs[1].semantic = "TEXCOORD0"; /* trailing digit */
    EXPECT(api->graphics_pipeline_create(inst, dev, &pd, &pbad), RHIFT_INVALID_ARG);
    attrs[1].semantic = "0TEX";
    EXPECT(api->graphics_pipeline_create(inst, dev, &pd, &pbad), RHIFT_INVALID_ARG);
    attrs[1].semantic = "TEXCOORD"; attrs[1].stream = 1;
    EXPECT(api->graphics_pipeline_create(inst, dev, &pd, &pbad), RHIFT_INVALID_ARG);
    attrs[1].stream = 0; attrs[1].format = 14;
    EXPECT(api->graphics_pipeline_create(inst, dev, &pd, &pbad), RHIFT_INVALID_ARG);
    attrs[1].format = RHIFT_VERTEX_FORMAT_FLOAT32X2;
    pd.stream_count = 0;
    EXPECT(api->graphics_pipeline_create(inst, dev, &pd, &pbad), RHIFT_INVALID_ARG);
    pd.streams = NULL; pd.stream_count = 0; pd.attrs = NULL; pd.attr_count = 0;
    /* Color targets, rasterizer, depth / MSAA. */
    pd.colors[1].format = RHIFT_FORMAT_RGBA8_UNORM; /* unused entry not zero */
    EXPECT(api->graphics_pipeline_create(inst, dev, &pd, &pbad), RHIFT_INVALID_ARG);
    pd.colors[1].format = 0;
    /* H.2b: reserved0 nonzero -> UNSUPPORTED on every entry, used or unused (was INVALID_ARG when unused); checked
       before the unused entry's other fields. */
    pd.colors[1].reserved0 = 1;
    EXPECT(api->graphics_pipeline_create(inst, dev, &pd, &pbad), RHIFT_UNSUPPORTED);
    pd.colors[1].format = RHIFT_FORMAT_RGBA8_UNORM;
    EXPECT(api->graphics_pipeline_create(inst, dev, &pd, &pbad), RHIFT_UNSUPPORTED);
    pd.colors[1].format = 0; pd.colors[1].reserved0 = 0;
    pd.colors[0].format = RHIFT_FORMAT_R32_UINT; pd.colors[0].blend = RHIFT_BLEND_ALPHA;
    EXPECT(api->graphics_pipeline_create(inst, dev, &pd, &pbad), RHIFT_INVALID_ARG);
    pd.colors[0].format = RHIFT_FORMAT_RGBA8_UNORM;
    RhiftPipeline blend_pipe = { 0 };
    EXPECT(api->graphics_pipeline_create(inst, dev, &pd, &blend_pipe), RHIFT_OK);
    pd.colors[0].blend = 4; /* unknown blend enum */
    EXPECT(api->graphics_pipeline_create(inst, dev, &pd, &pbad), RHIFT_INVALID_ARG);
    {
        /* 2.4f blend rules (RhiftColorTarget 40 B): presets leave factors / ops 0; CUSTOM sets all six. */
        const RhiftColorTarget add = { RHIFT_FORMAT_RGBA8_UNORM, RHIFT_BLEND_CUSTOM, RHIFT_BLEND_FACTOR_ONE,
                                       RHIFT_BLEND_FACTOR_ONE, RHIFT_BLEND_OP_ADD, RHIFT_BLEND_FACTOR_ONE,
                                       RHIFT_BLEND_FACTOR_ZERO, RHIFT_BLEND_OP_ADD, 0, 0 };
        RhiftColorTarget *ct = &pd.colors[0];
        RhiftPipeline cp = { 0 };
        *ct = add;
        EXPECT(api->graphics_pipeline_create(inst, dev, &pd, &cp), RHIFT_OK);
        EXPECT(api->pipeline_destroy(inst, dev, cp), RHIFT_OK);
        /* Factor / op set without CUSTOM -> INVALID_ARG, for every preset and every field. */
        static const uint32_t presets[3] = { RHIFT_BLEND_NONE, RHIFT_BLEND_PREMULTIPLIED, RHIFT_BLEND_ALPHA };
        for (int p = 0; p < 3; p++) {
            memset(ct, 0, sizeof *ct);
            ct->format = RHIFT_FORMAT_RGBA8_UNORM;
            ct->blend = presets[p];
            EXPECT(api->graphics_pipeline_create(inst, dev, &pd, &cp), RHIFT_OK);
            EXPECT(api->pipeline_destroy(inst, dev, cp), RHIFT_OK);
            ct->write_disable = RHIFT_WRITE_DISABLE_R | RHIFT_WRITE_DISABLE_A; /* any blend mode */
            EXPECT(api->graphics_pipeline_create(inst, dev, &pd, &cp), RHIFT_OK);
            EXPECT(api->pipeline_destroy(inst, dev, cp), RHIFT_OK);
            for (int f = 0; f < 6; f++) {
                uint32_t *field = ct_field(ct, f);
                *field = 1;
                EXPECT(api->graphics_pipeline_create(inst, dev, &pd, &pbad), RHIFT_INVALID_ARG);
                *field = 0;
            }
        }
        /* CUSTOM: each factor / op 0 or out of range -> INVALID_ARG. */
        for (int f = 0; f < 6; f++) {
            uint32_t *field = ct_field(ct, f);
            int is_op = f == 2 || f == 5;
            *ct = add;
            *field = 0;
            EXPECT(api->graphics_pipeline_create(inst, dev, &pd, &pbad), RHIFT_INVALID_ARG);
            *field = is_op ? RHIFT_BLEND_OP_MAX + 1 : RHIFT_BLEND_FACTOR_ONE_MINUS_SRC1_ALPHA + 1;
            EXPECT(api->graphics_pipeline_create(inst, dev, &pd, &pbad), RHIFT_INVALID_ARG);
            *field = 0xFFFFFFFFu;
            EXPECT(api->graphics_pipeline_create(inst, dev, &pd, &pbad), RHIFT_INVALID_ARG);
        }
        /* Every valid factor in every slot (colour factors refused in alpha slots), every op. */
        for (uint32_t v = RHIFT_BLEND_FACTOR_ZERO; v <= RHIFT_BLEND_FACTOR_ONE_MINUS_SRC1_ALPHA; v++) {
            int reserved = v > RHIFT_BLEND_FACTOR_SRC_ALPHA_SATURATE;
            int color = v == RHIFT_BLEND_FACTOR_SRC_COLOR || v == RHIFT_BLEND_FACTOR_ONE_MINUS_SRC_COLOR ||
                        v == RHIFT_BLEND_FACTOR_DST_COLOR || v == RHIFT_BLEND_FACTOR_ONE_MINUS_DST_COLOR ||
                        v == RHIFT_BLEND_FACTOR_SRC1_COLOR || v == RHIFT_BLEND_FACTOR_ONE_MINUS_SRC1_COLOR;
            static const int slots[4] = { 0, 1, 3, 4 };
            for (int s = 0; s < 4; s++) {
                *ct = add;
                *ct_field(ct, slots[s]) = v;
                RhiftStatus want = s >= 2 && color ? RHIFT_INVALID_ARG : reserved ? RHIFT_UNSUPPORTED : RHIFT_OK;
                cp.v = 0;
                EXPECT(api->graphics_pipeline_create(inst, dev, &pd, &cp), want);
                if (want == RHIFT_OK) EXPECT(api->pipeline_destroy(inst, dev, cp), RHIFT_OK);
            }
        }
        for (uint32_t op = RHIFT_BLEND_OP_ADD; op <= RHIFT_BLEND_OP_MAX; op++) {
            *ct = add;
            ct->color_op = op;
            ct->alpha_op = RHIFT_BLEND_OP_MAX + RHIFT_BLEND_OP_ADD - op;
            EXPECT(api->graphics_pipeline_create(inst, dev, &pd, &cp), RHIFT_OK);
            EXPECT(api->pipeline_destroy(inst, dev, cp), RHIFT_OK);
        }
        /* Ordering: reserved0 / unknown write_disable bit -> UNSUPPORTED before INVALID_ARG; INVALID_ARG before a
           reserved factor's UNSUPPORTED. */
        *ct = add;
        ct->write_disable = 0x10;
        EXPECT(api->graphics_pipeline_create(inst, dev, &pd, &pbad), RHIFT_UNSUPPORTED);
        ct->write_disable = 0x80000000u;
        EXPECT(api->graphics_pipeline_create(inst, dev, &pd, &pbad), RHIFT_UNSUPPORTED);
        ct->color_op = 0; /* invalid too: unknown bit wins */
        EXPECT(api->graphics_pipeline_create(inst, dev, &pd, &pbad), RHIFT_UNSUPPORTED);
        *ct = add;
        ct->reserved0 = 1;
        ct->blend = 9;
        EXPECT(api->graphics_pipeline_create(inst, dev, &pd, &pbad), RHIFT_UNSUPPORTED);
        *ct = add;
        ct->src_color = RHIFT_BLEND_FACTOR_SRC1_COLOR; /* reserved */
        ct->alpha_op = 0;                               /* + invalid: INVALID_ARG wins */
        EXPECT(api->graphics_pipeline_create(inst, dev, &pd, &pbad), RHIFT_INVALID_ARG);
        ct->alpha_op = RHIFT_BLEND_OP_ADD;
        EXPECT(api->graphics_pipeline_create(inst, dev, &pd, &pbad), RHIFT_UNSUPPORTED);
        /* CUSTOM still needs a blendable format; write_disable alone does not. */
        *ct = add;
        ct->format = RHIFT_FORMAT_R32_UINT;
        EXPECT(api->graphics_pipeline_create(inst, dev, &pd, &pbad), RHIFT_INVALID_ARG);
        memset(ct, 0, sizeof *ct);
        ct->format = RHIFT_FORMAT_R32_UINT;
        ct->write_disable = 0xF;
        EXPECT(api->graphics_pipeline_create(inst, dev, &pd, &cp), RHIFT_OK);
        EXPECT(api->pipeline_destroy(inst, dev, cp), RHIFT_OK);
        /* Unused entry: every new field must be 0 too. */
        memset(ct, 0, sizeof *ct);
        ct->format = RHIFT_FORMAT_RGBA8_UNORM;
        for (int f = 0; f < 7; f++) {
            uint32_t *field = ct_field(&pd.colors[1], f);
            *field = 1;
            EXPECT(api->graphics_pipeline_create(inst, dev, &pd, &pbad), RHIFT_INVALID_ARG);
            *field = 0;
        }
        /* Mixed blend state across targets: NONE backend has INDEPENDENT_BLEND. */
        pd.color_count = 2;
        pd.colors[1] = add;
        pd.colors[1].write_disable = RHIFT_WRITE_DISABLE_G;
        EXPECT(api->graphics_pipeline_create(inst, dev, &pd, &cp), RHIFT_OK);
        EXPECT(api->pipeline_destroy(inst, dev, cp), RHIFT_OK);
        pd.color_count = 1;
        memset(&pd.colors[1], 0, sizeof pd.colors[1]);
        ct->blend = RHIFT_BLEND_ALPHA;
    }
    pd.colors[0].blend = 0; pd.colors[0].format = 0;
    EXPECT(api->graphics_pipeline_create(inst, dev, &pd, &pbad), RHIFT_INVALID_ARG);
    pd.colors[0].format = RHIFT_FORMAT_RGBA8_UNORM;
    pd.topology = 5;
    EXPECT(api->graphics_pipeline_create(inst, dev, &pd, &pbad), RHIFT_INVALID_ARG);
    pd.topology = 0; pd.cull_mode = 3;
    EXPECT(api->graphics_pipeline_create(inst, dev, &pd, &pbad), RHIFT_INVALID_ARG);
    pd.cull_mode = 0;
    pd.depth_format = RHIFT_FORMAT_R32_FLOAT;
    EXPECT(api->graphics_pipeline_create(inst, dev, &pd, &pbad), RHIFT_UNSUPPORTED);
    pd.depth_format = 0; pd.sample_count = 4;
    EXPECT(api->graphics_pipeline_create(inst, dev, &pd, &pbad), RHIFT_UNSUPPORTED);
    pd.sample_count = 0; pd.flags = 1;
    EXPECT(api->graphics_pipeline_create(inst, dev, &pd, &pbad), RHIFT_UNSUPPORTED);
    pd.flags = 0;
    /* Handles: foreign device, wrong type, stale. */
    EXPECT(api->graphics_pipeline_create(inst, other, &pd, &pbad), RHIFT_WRONG_DEVICE);
    RhiftPipelineLayout pipe_as_layout = { pipe.v };
    pd.layout = pipe_as_layout;
    EXPECT(api->graphics_pipeline_create(inst, dev, &pd, &pbad), RHIFT_INVALID_ARG);
    pd.layout = layout;
    EXPECT(api->pipeline_destroy(inst, other, pipe), RHIFT_WRONG_DEVICE);
    RhiftPipeline layout_as_pipe = { layout.v };
    EXPECT(api->pipeline_destroy(inst, dev, layout_as_pipe), RHIFT_INVALID_ARG);
    EXPECT(api->pipeline_layout_destroy(inst, dev, none_layout), RHIFT_OK);

    /* Layout lifetime: destroy the layout first; its pipelines stay valid and destroyable. */
    EXPECT(api->pipeline_layout_destroy(inst, dev, layout), RHIFT_OK);
    EXPECT(api->graphics_pipeline_create(inst, dev, &pd, &pbad), RHIFT_STALE_HANDLE);
    EXPECT(api->pipeline_destroy(inst, dev, pipe), RHIFT_OK);
    EXPECT(api->pipeline_destroy(inst, dev, pipe), RHIFT_STALE_HANDLE);
    EXPECT(api->pipeline_destroy(inst, dev, attr_pipe), RHIFT_OK);
    /* Cascade: device_destroy frees the rest (vs_only, blend_pipe, with_sets + set_pipe); other's via
       instance_destroy. */
    pd = pipe_desc(with_sets, g_spirv, sizeof g_spirv);
    RhiftPipeline set_pipe = { 0 };
    EXPECT(api->graphics_pipeline_create(inst, dev, &pd, &set_pipe), RHIFT_OK);
    RhiftPipelineLayout other_layout = { 0 };
    EXPECT(api->pipeline_layout_create(inst, other, &ld, &other_layout), RHIFT_OK);
    pd = pipe_desc(other_layout, g_spirv, sizeof g_spirv);
    RhiftPipeline other_pipe = { 0 };
    EXPECT(api->graphics_pipeline_create(inst, other, &pd, &other_pipe), RHIFT_OK);
    EXPECT(api->device_destroy(inst, dev), RHIFT_OK);
    EXPECT(api->pipeline_destroy(inst, dev, vs_only), RHIFT_STALE_HANDLE);
    EXPECT(api->pipeline_layout_destroy(inst, dev, with_sets), RHIFT_STALE_HANDLE);
    EXPECT(api->instance_destroy(inst), RHIFT_OK);
    EXPECT_TRUE(g_allocs == g_frees);
}

/* 2.4b: one buffer <-> texture copy region (0 extents = to the edge, as rhift.h). */
static RhiftBufferTextureCopy btc(RhiftTexture t, uint32_t mip, uint32_t x, uint32_t y, uint32_t w, uint32_t h,
                                  RhiftBuffer b, uint64_t offset, uint32_t row_pitch)
{
    RhiftBufferTextureCopy c;
    memset(&c, 0, sizeof c);
    c.size = sizeof c;
    c.texture = t; c.mip = mip; c.x = x; c.y = y; c.width = w; c.height = h;
    c.buffer = b; c.offset = offset; c.row_pitch = row_pitch;
    return c;
}

/* M1 1.8 P + 1.9 P (NONE): pools (type, exhaustion + reuse), recording rules, copy + barrier validation, submit
   (consumes; a refused submit leaves lists intact; stale referenced objects), cascades (pool / device destroy). */
static RhiftBarrier barrier(uint32_t kind, uint64_t h, uint32_t before, uint32_t after)
{
    RhiftBarrier b;
    memset(&b, 0, sizeof b);
    b.kind = kind; b.handle = h; b.access_before = before; b.access_after = after;
    return b;
}

static void test_commands(void)
{
    RhiftInstanceDesc id = instance_desc();
    id.alloc_fn = count_alloc; id.free_fn = count_free;
    g_allocs = g_frees = 0;
    RhiftInstance inst = NULL;
    EXPECT(api->instance_create(&id, &inst), RHIFT_OK);
    if (!inst) return;
    RhiftDeviceDesc dd = { .size = sizeof dd };
    RhiftDevice dev = { 0 }, other = { 0 };
    EXPECT(api->device_create(inst, &dd, &dev), RHIFT_OK);
    EXPECT(api->device_create(inst, &dd, &other), RHIFT_OK);
    RhiftQueue q = { 0 }, oq = { 0 };
    EXPECT(api->device_queue(inst, dev, RHIFT_QUEUE_GRAPHICS, 0, &q), RHIFT_OK);
    EXPECT(api->device_queue(inst, other, RHIFT_QUEUE_GRAPHICS, 0, &oq), RHIFT_OK);
    make_dxbc();

    /* Pools. */
    RhiftCommandPool pool = { 0 }, pbad = { 0 }, opool = { 0 };
    RhiftCommandPoolDesc pdesc = g_pool_desc;
    pdesc.queue_type = 3;
    EXPECT(api->command_pool_create(inst, dev, &pdesc, &pbad), RHIFT_INVALID_ARG);
    pdesc.queue_type = RHIFT_QUEUE_COMPUTE;
    EXPECT(api->command_pool_create(inst, dev, &pdesc, &pbad), RHIFT_UNSUPPORTED);
    EXPECT(api->command_pool_create(inst, dev, NULL, &pbad), RHIFT_INVALID_ARG);
    EXPECT(api->command_pool_create(inst, dev, &g_pool_desc, NULL), RHIFT_INVALID_ARG);
    EXPECT_TRUE(pbad.v == 0);
    EXPECT(api->command_pool_create(inst, dev, &g_pool_desc, &pool), RHIFT_OK);
    EXPECT(api->command_pool_create(inst, other, &g_pool_desc, &opool), RHIFT_OK);
    EXPECT(api->command_pool_destroy(inst, other, pool), RHIFT_WRONG_DEVICE);

    /* Objects: a 64x64 RGBA8 target + view, vertex / uniform / readback buffers, pipelines. */
    RhiftTextureDesc td = texture_desc(RHIFT_FORMAT_RGBA8_UNORM,
        RHIFT_TEXTURE_USAGE_COLOR_ATTACHMENT | RHIFT_TEXTURE_USAGE_COPY_SRC, 64, 64);
    RhiftTexture tex = { 0 }, sampled = { 0 }, otex = { 0 };
    EXPECT(api->texture_create(inst, dev, &td, &tex), RHIFT_OK);
    EXPECT(api->texture_create(inst, other, &td, &otex), RHIFT_OK);
    RhiftTextureDesc sd = texture_desc(RHIFT_FORMAT_RGBA8_UNORM, RHIFT_TEXTURE_USAGE_SAMPLED, 64, 64);
    EXPECT(api->texture_create(inst, dev, &sd, &sampled), RHIFT_OK);
    RhiftTextureDesc md = texture_desc(RHIFT_FORMAT_RGBA8_UNORM, RHIFT_TEXTURE_USAGE_COPY_SRC, 64, 64);
    md.mip_count = 2;
    RhiftTexture mtex = { 0 };
    EXPECT(api->texture_create(inst, dev, &md, &mtex), RHIFT_OK);
    RhiftTextureViewDesc vd = view_desc();
    RhiftTextureView view = { 0 }, sview = { 0 }, oview = { 0 };
    EXPECT(api->texture_view_create(inst, dev, tex, &vd, &view), RHIFT_OK);
    EXPECT(api->texture_view_create(inst, dev, sampled, &vd, &sview), RHIFT_OK);
    EXPECT(api->texture_view_create(inst, other, otex, &vd, &oview), RHIFT_OK);
    RhiftBufferDesc bd = { sizeof bd, RHIFT_BUFFER_USAGE_VERTEX, 160, RHIFT_MEMORY_UPLOAD, 0 };
    RhiftBuffer vb = { 0 }, rb = { 0 }, ub = { 0 };
    EXPECT(api->buffer_create(inst, dev, &bd, &vb), RHIFT_OK);
    bd.usage = RHIFT_BUFFER_USAGE_UNIFORM;
    EXPECT(api->buffer_create(inst, dev, &bd, &ub), RHIFT_OK);
    RhiftBufferDesc rd = { sizeof rd, RHIFT_BUFFER_USAGE_COPY_DST, 256 * 64, RHIFT_MEMORY_READBACK, 0 };
    EXPECT(api->buffer_create(inst, dev, &rd, &rb), RHIFT_OK);
    RhiftPushConstantsDesc push = { 32, 7, 0, 0 };
    RhiftPipelineLayoutDesc ld = { sizeof ld, 0, &push, NULL, 0, 0 };
    RhiftPipelineLayout layout = { 0 };
    EXPECT(api->pipeline_layout_create(inst, dev, &ld, &layout), RHIFT_OK);
    RhiftGraphicsPipelineDesc pd = pipe_desc(layout, g_dxbc, sizeof g_dxbc);
    RhiftPipeline pipe = { 0 }, vpipe = { 0 }, bgra = { 0 }, unused = { 0 };
    EXPECT(api->graphics_pipeline_create(inst, dev, &pd, &pipe), RHIFT_OK);
    EXPECT(api->graphics_pipeline_create(inst, dev, &pd, &unused), RHIFT_OK);
    RhiftVertexStream vstream = { 16, 0, 0 };
    RhiftVertexAttr attrs[1] = { { 0, 0, "POSITION", RHIFT_VERTEX_FORMAT_FLOAT32X2, 8, 0, 0 } };
    pd.streams = &vstream; pd.stream_count = 1; pd.attrs = attrs; pd.attr_count = 1;
    EXPECT(api->graphics_pipeline_create(inst, dev, &pd, &vpipe), RHIFT_OK);
    pd = pipe_desc(layout, g_dxbc, sizeof g_dxbc);
    pd.colors[0].format = RHIFT_FORMAT_BGRA8_UNORM;
    EXPECT(api->graphics_pipeline_create(inst, dev, &pd, &bgra), RHIFT_OK);

    /* Begin. */
    RhiftCommandListDesc cd = { sizeof cd, 0 };
    RhiftCommandList list = { 0 }, l2 = { 0 }, ol = { 0 };
    RhiftCommandPool zero_pool = { 0 };
    EXPECT(api->command_list_begin(inst, zero_pool, &cd, &list), RHIFT_INVALID_ARG);
    EXPECT(api->command_list_begin(inst, pool, &cd, NULL), RHIFT_INVALID_ARG);
    EXPECT(api->command_list_begin(inst, pool, &cd, &list), RHIFT_OK);

    /* Rendering desc rules. */
    RhiftColorAttachment ca;
    memset(&ca, 0, sizeof ca);
    ca.view = view; ca.load_op = RHIFT_LOAD_OP_CLEAR; ca.store_op = RHIFT_STORE_OP_STORE;
    ca.clear[3] = 1.0f;
    RhiftColorAttachment two[2] = { ca, ca };
    RhiftRenderingDesc rdesc = { sizeof rdesc, 0, { 0, 0, 64, 64 }, &ca, 1, 0 };
    RhiftRenderingDesc r = rdesc;
    EXPECT(api->cmd_begin_rendering(inst, list, NULL), RHIFT_INVALID_ARG);
    r.flags = 1;
    EXPECT(api->cmd_begin_rendering(inst, list, &r), RHIFT_UNSUPPORTED);
    r = rdesc; r.reserved0 = 1;
    EXPECT(api->cmd_begin_rendering(inst, list, &r), RHIFT_UNSUPPORTED);
    r = rdesc; r.color_count = 0;
    EXPECT(api->cmd_begin_rendering(inst, list, &r), RHIFT_UNSUPPORTED);
    r = rdesc; r.color_count = RHIFT_MAX_COLOR_TARGETS + 1;
    EXPECT(api->cmd_begin_rendering(inst, list, &r), RHIFT_INVALID_ARG);
    r = rdesc; r.colors = NULL;
    EXPECT(api->cmd_begin_rendering(inst, list, &r), RHIFT_INVALID_ARG);
    r = rdesc; r.area.width = 0;
    EXPECT(api->cmd_begin_rendering(inst, list, &r), RHIFT_INVALID_ARG);
    r = rdesc; r.area.x = 1; /* 1 + 64 > 64 */
    EXPECT(api->cmd_begin_rendering(inst, list, &r), RHIFT_INVALID_ARG);
    r = rdesc; r.area.y = UINT32_MAX; /* no wrap */
    EXPECT(api->cmd_begin_rendering(inst, list, &r), RHIFT_INVALID_ARG);
    r = rdesc; r.colors = two; r.color_count = 2; /* same view twice */
    EXPECT(api->cmd_begin_rendering(inst, list, &r), RHIFT_INVALID_ARG);
    r = rdesc;
    ca.load_op = 3;
    EXPECT(api->cmd_begin_rendering(inst, list, &r), RHIFT_INVALID_ARG);
    ca.load_op = RHIFT_LOAD_OP_CLEAR; ca.store_op = 2;
    EXPECT(api->cmd_begin_rendering(inst, list, &r), RHIFT_INVALID_ARG);
    ca.store_op = RHIFT_STORE_OP_STORE; ca.reserved1 = 1;
    EXPECT(api->cmd_begin_rendering(inst, list, &r), RHIFT_UNSUPPORTED);
    ca.reserved1 = 0; ca.view = sview; /* texture without COLOR_ATTACHMENT */
    EXPECT(api->cmd_begin_rendering(inst, list, &r), RHIFT_INVALID_ARG);
    ca.view = oview;
    EXPECT(api->cmd_begin_rendering(inst, list, &r), RHIFT_WRONG_DEVICE);
    RhiftTextureView dead = { 0 };
    EXPECT(api->texture_view_create(inst, dev, tex, &vd, &dead), RHIFT_OK);
    EXPECT(api->texture_view_destroy(inst, dev, dead), RHIFT_OK);
    ca.view = dead;
    EXPECT(api->cmd_begin_rendering(inst, list, &r), RHIFT_STALE_HANDLE);
    ca.view = view;

    /* Outside rendering. */
    RhiftViewport vp = { 0, 0, 64, 64, 0, 1 };
    RhiftRect2D sc = { 0, 0, 64, 64 };
    uint32_t pc[8] = { 0 };
    EXPECT(api->cmd_end_rendering(inst, list), RHIFT_INVALID_ARG);
    EXPECT(api->cmd_set_viewport(inst, list, &vp), RHIFT_INVALID_ARG);
    EXPECT(api->cmd_set_scissor(inst, list, &sc), RHIFT_INVALID_ARG);
    EXPECT(api->cmd_draw(inst, list, 3, 1, 0, 0), RHIFT_INVALID_ARG);
    EXPECT(api->cmd_push_constants(inst, list, 0, 32, pc), RHIFT_INVALID_ARG); /* no pipeline */
    RhiftBarrier tb = barrier(RHIFT_BARRIER_KIND_TEXTURE, tex.v, 0, RHIFT_ACCESS_BIT_COLOR_ATTACHMENT);
    tb.flags = RHIFT_BARRIER_FLAG_DISCARD;
    EXPECT(api->cmd_barrier(inst, list, &tb, 1), RHIFT_OK);

    /* Inside rendering. */
    EXPECT(api->cmd_begin_rendering(inst, list, &rdesc), RHIFT_OK);
    EXPECT(api->cmd_begin_rendering(inst, list, &rdesc), RHIFT_INVALID_ARG); /* nested */
    EXPECT(api->cmd_draw(inst, list, 3, 1, 0, 0), RHIFT_INVALID_ARG);         /* no pipeline */
    EXPECT(api->cmd_barrier(inst, list, &tb, 1), RHIFT_INVALID_ARG);
    EXPECT(api->command_list_end(inst, list), RHIFT_INVALID_ARG);
    RhiftBufferTextureCopy whole = btc(tex, 0, 0, 0, 0, 0, rb, 0, 256);
    EXPECT(api->cmd_copy_texture_to_buffer(inst, list, &whole), RHIFT_INVALID_ARG);
    EXPECT(api->cmd_set_viewport(inst, list, &vp), RHIFT_OK);
    EXPECT(api->cmd_set_viewport(inst, list, NULL), RHIFT_INVALID_ARG);
    RhiftViewport v2 = vp; v2.width = 0;
    EXPECT(api->cmd_set_viewport(inst, list, &v2), RHIFT_INVALID_ARG);
    v2 = vp; v2.height = -1.0f;
    EXPECT(api->cmd_set_viewport(inst, list, &v2), RHIFT_INVALID_ARG);
    v2 = vp; v2.min_depth = 0.75f; v2.max_depth = 0.5f;
    EXPECT(api->cmd_set_viewport(inst, list, &v2), RHIFT_INVALID_ARG);
    v2 = vp; v2.max_depth = 2.0f;
    EXPECT(api->cmd_set_viewport(inst, list, &v2), RHIFT_INVALID_ARG);
    {
        volatile float zero = 0.0f;
        v2 = vp; v2.x = zero / zero; /* NaN */
        EXPECT(api->cmd_set_viewport(inst, list, &v2), RHIFT_INVALID_ARG);
        v2 = vp; v2.width = 1.0f / zero; /* inf */
        EXPECT(api->cmd_set_viewport(inst, list, &v2), RHIFT_INVALID_ARG);
    }
    v2 = vp; v2.x = 32767.0f; /* x + width past the D3D12 bound */
    EXPECT(api->cmd_set_viewport(inst, list, &v2), RHIFT_INVALID_ARG);
    /* H.2b OC2: width / height <= 16384 (the T0 floor every backend meets), even with x + width inside the bound. */
    v2 = vp; v2.x = -16384.0f; v2.width = 16384.0f; v2.height = 16384.0f;
    EXPECT(api->cmd_set_viewport(inst, list, &v2), RHIFT_OK);
    v2.x = -16385.0f; v2.width = 16385.0f;
    EXPECT(api->cmd_set_viewport(inst, list, &v2), RHIFT_INVALID_ARG);
    v2.x = -16384.0f; v2.width = 16384.0f; v2.y = -20000.0f; v2.height = 20000.0f;
    EXPECT(api->cmd_set_viewport(inst, list, &v2), RHIFT_INVALID_ARG);
    v2 = vp; v2.width = 16384.5f;
    EXPECT(api->cmd_set_viewport(inst, list, &v2), RHIFT_INVALID_ARG);
    EXPECT(api->cmd_set_scissor(inst, list, &sc), RHIFT_OK);
    RhiftRect2D s2 = { 0x7FFFFFFFu, 0, 1, 1 };
    EXPECT(api->cmd_set_scissor(inst, list, &s2), RHIFT_INVALID_ARG);
    EXPECT(api->cmd_set_scissor(inst, list, NULL), RHIFT_INVALID_ARG);

    /* Pipeline + push constants. */
    RhiftPipeline zero_pipe = { 0 };
    EXPECT(api->cmd_set_pipeline(inst, list, zero_pipe), RHIFT_INVALID_ARG);
    RhiftPipeline layout_as_pipe = { layout.v };
    EXPECT(api->cmd_set_pipeline(inst, list, layout_as_pipe), RHIFT_INVALID_ARG);
    EXPECT(api->cmd_set_pipeline(inst, list, pipe), RHIFT_OK);
    EXPECT(api->cmd_push_constants(inst, list, 0, 32, pc), RHIFT_OK);
    EXPECT(api->cmd_push_constants(inst, list, 16, 16, pc), RHIFT_OK);
    EXPECT(api->cmd_push_constants(inst, list, 16, 20, pc), RHIFT_INVALID_ARG); /* past 32 */
    EXPECT(api->cmd_push_constants(inst, list, 2, 4, pc), RHIFT_INVALID_ARG);
    EXPECT(api->cmd_push_constants(inst, list, 0, 6, pc), RHIFT_INVALID_ARG);
    EXPECT(api->cmd_push_constants(inst, list, 0, 0, pc), RHIFT_INVALID_ARG);
    EXPECT(api->cmd_push_constants(inst, list, 0, 4, NULL), RHIFT_INVALID_ARG);
    EXPECT(api->cmd_push_constants(inst, list, UINT32_MAX - 3, 8, pc), RHIFT_INVALID_ARG);

    /* Draws. */
    EXPECT(api->cmd_draw(inst, list, 3, 1, 0, 0), RHIFT_OK);
    EXPECT(api->cmd_draw(inst, list, 0, 1, 0, 0), RHIFT_OK); /* no-op */
    EXPECT(api->cmd_draw(inst, list, 3, 1, UINT32_MAX, 0), RHIFT_INVALID_ARG);
    EXPECT(api->cmd_draw(inst, list, 1, 2, 0, UINT32_MAX), RHIFT_INVALID_ARG);
    EXPECT(api->cmd_set_pipeline(inst, list, bgra), RHIFT_OK);
    EXPECT(api->cmd_draw(inst, list, 3, 1, 0, 0), RHIFT_INVALID_ARG); /* BGRA pipeline, RGBA attachment */
    EXPECT(api->cmd_set_pipeline(inst, list, vpipe), RHIFT_OK);
    EXPECT(api->cmd_draw(inst, list, 3, 1, 0, 0), RHIFT_INVALID_ARG); /* stream 0 unbound */
    uint64_t off = 0;
    EXPECT(api->cmd_bind_vertex_buffers(inst, list, 0, 1, &ub, &off), RHIFT_INVALID_ARG); /* not VERTEX */
    EXPECT(api->cmd_bind_vertex_buffers(inst, list, 8, 1, &vb, &off), RHIFT_INVALID_ARG);
    EXPECT(api->cmd_bind_vertex_buffers(inst, list, UINT32_MAX, 2, &vb, &off), RHIFT_INVALID_ARG);
    EXPECT(api->cmd_bind_vertex_buffers(inst, list, 0, 1, NULL, &off), RHIFT_INVALID_ARG);
    EXPECT(api->cmd_bind_vertex_buffers(inst, list, 0, 1, &vb, NULL), RHIFT_INVALID_ARG);
    off = 160;
    EXPECT(api->cmd_bind_vertex_buffers(inst, list, 0, 1, &vb, &off), RHIFT_INVALID_ARG); /* offset == size */
    off = 0;
    EXPECT(api->cmd_bind_vertex_buffers(inst, list, 0, 0, NULL, NULL), RHIFT_OK);
    EXPECT(api->cmd_bind_vertex_buffers(inst, list, 0, 1, &vb, &off), RHIFT_OK);
    /* 160 B, stride 16, attr end 16: 10 vertices fit, 11 do not. */
    EXPECT(api->cmd_draw(inst, list, 10, 1, 0, 0), RHIFT_OK);
    EXPECT(api->cmd_draw(inst, list, 11, 1, 0, 0), RHIFT_INVALID_ARG);
    EXPECT(api->cmd_draw(inst, list, 2, 1, 8, 0), RHIFT_OK);
    EXPECT(api->cmd_draw(inst, list, 2, 1, 9, 0), RHIFT_INVALID_ARG);
    off = 16;
    EXPECT(api->cmd_bind_vertex_buffers(inst, list, 0, 1, &vb, &off), RHIFT_OK);
    EXPECT(api->cmd_draw(inst, list, 10, 1, 0, 0), RHIFT_INVALID_ARG);
    EXPECT(api->cmd_draw(inst, list, 9, 1, 0, 0), RHIFT_OK);
    EXPECT(api->cmd_end_rendering(inst, list), RHIFT_OK);
    EXPECT(api->cmd_draw(inst, list, 3, 1, 0, 0), RHIFT_INVALID_ARG);

    /* Copies: rb = 64 rows x 256 B; NONE aligns pitch 256, offset 512. 2.4b: one RhiftBufferTextureCopy, zero
       extents = to the edge (the old NULL rect = a zeroed region). COPY_TB checks then resets `cc`. */
    RhiftBufferTextureCopy cc = btc(tex, 0, 0, 0, 0, 0, rb, 0, 256);
#define COPY_TB(want) do { EXPECT(api->cmd_copy_texture_to_buffer(inst, list, &cc), want); \
                           cc = btc(tex, 0, 0, 0, 0, 0, rb, 0, 256); } while (0)
    COPY_TB(RHIFT_OK);
    cc.width = 64; cc.height = 64;
    COPY_TB(RHIFT_OK);
    cc.mip = 1;
    COPY_TB(RHIFT_INVALID_ARG); /* no mip 1 */
    cc.row_pitch = 0;
    COPY_TB(RHIFT_INVALID_ARG);
    cc.row_pitch = 300;
    COPY_TB(RHIFT_INVALID_ARG); /* % 256 */
    cc.offset = 256;
    COPY_TB(RHIFT_INVALID_ARG); /* % 512 */
    cc.offset = 512;
    COPY_TB(RHIFT_INVALID_ARG); /* offset + footprint past end */
    cc.row_pitch = 512;
    COPY_TB(RHIFT_INVALID_ARG); /* footprint past end */
    cc.offset = 0xFFFFFFFFFFFFFE00ull;
    COPY_TB(RHIFT_INVALID_ARG); /* offset + footprint wraps 2^64 */
    cc.height = 32; cc.offset = 512;
    COPY_TB(RHIFT_OK);
    cc.height = 63; cc.offset = 512;
    COPY_TB(RHIFT_INVALID_ARG); /* 512 + 62 x 256 + 256 > 16384 */
    cc.x = 1; cc.width = 64;
    COPY_TB(RHIFT_INVALID_ARG); /* 1 + 64 > 64 */
    cc.x = 1;
    COPY_TB(RHIFT_OK);          /* width 0 = to the edge: 63 */
    cc.x = 64;
    COPY_TB(RHIFT_INVALID_ARG); /* origin at the edge: empty */
    cc.y = 0xFFFFFFFFu; cc.height = 1;
    COPY_TB(RHIFT_INVALID_ARG); /* y + height past the mip (64-bit sum) */
    cc.width = 0xFFFFFFFFu;
    COPY_TB(RHIFT_INVALID_ARG); /* row bytes ~2^34: past the mip, never wraps */
    /* Size-first struct. */
    EXPECT(api->cmd_copy_texture_to_buffer(inst, list, NULL), RHIFT_INVALID_ARG);
    cc.size = 0;
    COPY_TB(RHIFT_INVALID_ARG);
    cc.size = sizeof cc - 4;
    COPY_TB(RHIFT_INVALID_ARG);
    struct { RhiftBufferTextureCopy c; uint64_t tail; } longer;
    memset(&longer, 0, sizeof longer);
    longer.c = btc(tex, 0, 0, 0, 0, 0, rb, 0, 256);
    longer.c.size = sizeof longer;
    EXPECT(api->cmd_copy_texture_to_buffer(inst, list, &longer.c), RHIFT_OK);          /* zero tail */
    longer.tail = 1;
    EXPECT(api->cmd_copy_texture_to_buffer(inst, list, &longer.c), RHIFT_UNSUPPORTED); /* unknown tail */
    cc.flags = 1;
    COPY_TB(RHIFT_UNSUPPORTED);
    cc.aspect = 1;
    COPY_TB(RHIFT_UNSUPPORTED);
    /* Layers / depth: shape only (P textures: 2D, one layer). */
    cc.layer_count = 2;
    COPY_TB(RHIFT_UNSUPPORTED);
    cc.depth = 2;
    COPY_TB(RHIFT_UNSUPPORTED);
    cc.layer_count = 1; cc.depth = 1;
    COPY_TB(RHIFT_OK);
    cc.layer_base = 1;
    COPY_TB(RHIFT_INVALID_ARG); /* layer_count 0 = rest: none left */
    cc.layer_base = 1; cc.layer_count = 1;
    COPY_TB(RHIFT_INVALID_ARG); /* past the last layer */
    cc.z = 1;
    COPY_TB(RHIFT_INVALID_ARG); /* depth 0 = rest: none left */
    cc.z = 1; cc.depth = 1;
    COPY_TB(RHIFT_INVALID_ARG); /* past depth 1 */
    cc.rows_per_layer = 63;
    COPY_TB(RHIFT_INVALID_ARG); /* < height 64 */
    cc.rows_per_layer = 64;
    COPY_TB(RHIFT_OK);
    cc.rows_per_layer = 0xFFFFFFFFu;
    COPY_TB(RHIFT_OK);          /* one slice: the layer stride is never used */
    /* 64-bit footprint: 256 x 64 x (2^32 - 2) fits (-> the layer shape check); x 2^24 depth does not. */
    cc.layer_count = 0xFFFFFFFFu;
    COPY_TB(RHIFT_UNSUPPORTED);
    cc.layer_count = 0xFFFFFFFFu; cc.depth = 0x1000000u;
    COPY_TB(RHIFT_INVALID_ARG);
    cc.layer_count = 0xFFFFFFFFu; cc.depth = 0xFFFFFFFFu; cc.rows_per_layer = 0xFFFFFFFFu;
    COPY_TB(RHIFT_INVALID_ARG);
    /* Mip > 0: mtex 64x64, 2 mips (mip 1 = 32x32). */
    RhiftBufferTextureCopy mc = btc(mtex, 1, 0, 0, 0, 0, rb, 0, 256);
    EXPECT(api->cmd_copy_texture_to_buffer(inst, list, &mc), RHIFT_OK);
    mc.x = 31; mc.y = 31; mc.width = 1; mc.height = 1;
    EXPECT(api->cmd_copy_texture_to_buffer(inst, list, &mc), RHIFT_OK);
    mc.x = 0; mc.y = 0; mc.width = 33;
    EXPECT(api->cmd_copy_texture_to_buffer(inst, list, &mc), RHIFT_INVALID_ARG); /* 33 > 32 */
    mc.width = 0; mc.y = 32;
    EXPECT(api->cmd_copy_texture_to_buffer(inst, list, &mc), RHIFT_INVALID_ARG); /* origin at mip 1's edge */
    mc.y = 0; mc.row_pitch = 0;
    EXPECT(api->cmd_copy_texture_to_buffer(inst, list, &mc), RHIFT_INVALID_ARG);
    mc.row_pitch = 256; mc.mip = 2;
    EXPECT(api->cmd_copy_texture_to_buffer(inst, list, &mc), RHIFT_INVALID_ARG); /* no mip 2 */
    /* Usages + devices. */
    cc.texture = sampled;
    COPY_TB(RHIFT_INVALID_ARG); /* no COPY_SRC */
    cc.buffer = vb;
    COPY_TB(RHIFT_INVALID_ARG); /* no COPY_DST */
    cc.texture = otex;
    COPY_TB(RHIFT_WRONG_DEVICE);
    EXPECT(api->cmd_copy_buffer_to_texture(inst, list, &cc), RHIFT_INVALID_ARG); /* tex: no COPY_DST */
#undef COPY_TB

    /* Barriers. */
    RhiftBarrier bs[3];
    EXPECT(api->cmd_barrier(inst, list, NULL, 0), RHIFT_OK);
    EXPECT(api->cmd_barrier(inst, list, NULL, 1), RHIFT_INVALID_ARG);
    EXPECT(api->cmd_barrier(inst, list, bs, RHIFT_MAX_BARRIERS + 1), RHIFT_INVALID_ARG);
    bs[0] = barrier(RHIFT_BARRIER_KIND_TEXTURE, tex.v, RHIFT_ACCESS_BIT_COLOR_ATTACHMENT, RHIFT_ACCESS_BIT_COPY_SRC);
    bs[1] = barrier(RHIFT_BARRIER_KIND_BUFFER, vb.v, 0, RHIFT_ACCESS_BIT_VERTEX_INPUT);
    bs[2] = barrier(RHIFT_BARRIER_KIND_GLOBAL, 0, RHIFT_ACCESS_BIT_STORAGE_WRITE, RHIFT_ACCESS_BIT_STORAGE_READ);
    EXPECT(api->cmd_barrier(inst, list, bs, 3), RHIFT_OK);
#define BAR(field, value, want) do { RhiftBarrier x_ = bs[0]; x_.field = (value); \
        EXPECT(api->cmd_barrier(inst, list, &x_, 1), (want)); } while (0)
    BAR(kind, 0, RHIFT_INVALID_ARG);
    BAR(kind, 4, RHIFT_INVALID_ARG);
    BAR(flags, 8, RHIFT_UNSUPPORTED);          /* unknown flag bit */
    BAR(flags, 0x80000000u, RHIFT_UNSUPPORTED);
    BAR(reserved0, 1, RHIFT_UNSUPPORTED);
    /* 2.4e B4 + F5: new fields / flags. Malformed -> INVALID_ARG, well-formed -> UNSUPPORTED until M3 / M4. */
    BAR(aspect, 1, RHIFT_UNSUPPORTED);         /* M3 depth / stencil */
    BAR(aspect, 0xFFFFFFFFu, RHIFT_UNSUPPORTED);
    BAR(split_id, 1, RHIFT_UNSUPPORTED);       /* M3 split barriers */
    BAR(split_id, 0xFFFFFFFFu, RHIFT_UNSUPPORTED);
    BAR(flags, RHIFT_BARRIER_FLAG_QUEUE_RELEASE, RHIFT_INVALID_ARG); /* queues equal (0 -> 0) */
    BAR(flags, RHIFT_BARRIER_FLAG_QUEUE_RELEASE | RHIFT_BARRIER_FLAG_QUEUE_ACQUIRE, RHIFT_INVALID_ARG);
    BAR(queue_before, RHIFT_QUEUE_COMPUTE, RHIFT_INVALID_ARG);       /* queue without a QUEUE_* flag */
    BAR(queue_after, RHIFT_QUEUE_COPY, RHIFT_INVALID_ARG);
    {
        RhiftBarrier q_ = bs[0];
        q_.flags = RHIFT_BARRIER_FLAG_QUEUE_RELEASE;
        q_.queue_before = RHIFT_QUEUE_GRAPHICS; q_.queue_after = RHIFT_QUEUE_COMPUTE;
        EXPECT(api->cmd_barrier(inst, list, &q_, 1), RHIFT_UNSUPPORTED);   /* well-formed release: M4 */
        q_.flags |= RHIFT_BARRIER_FLAG_DISCARD;
        EXPECT(api->cmd_barrier(inst, list, &q_, 1), RHIFT_UNSUPPORTED);
        q_.flags = RHIFT_BARRIER_FLAG_QUEUE_RELEASE;
        q_.queue_after = 3;
        EXPECT(api->cmd_barrier(inst, list, &q_, 1), RHIFT_INVALID_ARG);   /* not a queue type */
        q_.queue_after = 0xFFFF;
        EXPECT(api->cmd_barrier(inst, list, &q_, 1), RHIFT_INVALID_ARG);
        q_.queue_before = RHIFT_QUEUE_COMPUTE; q_.queue_after = RHIFT_QUEUE_GRAPHICS;
        EXPECT(api->cmd_barrier(inst, list, &q_, 1), RHIFT_INVALID_ARG);   /* release not on its source queue type */
        q_.flags = RHIFT_BARRIER_FLAG_QUEUE_ACQUIRE;
        EXPECT(api->cmd_barrier(inst, list, &q_, 1), RHIFT_UNSUPPORTED);   /* acquire on graphics: M4 */
        q_.queue_before = RHIFT_QUEUE_GRAPHICS; q_.queue_after = RHIFT_QUEUE_COPY;
        EXPECT(api->cmd_barrier(inst, list, &q_, 1), RHIFT_INVALID_ARG);   /* acquire not on its destination */
        q_.flags = RHIFT_BARRIER_FLAG_QUEUE_RELEASE; q_.queue_after = RHIFT_QUEUE_COMPUTE;
        q_.reserved0 = 1;
        EXPECT(api->cmd_barrier(inst, list, &q_, 1), RHIFT_UNSUPPORTED);   /* reserved first */
        q_.reserved0 = 0; q_.kind = 0;
        EXPECT(api->cmd_barrier(inst, list, &q_, 1), RHIFT_INVALID_ARG);   /* kind before the UNSUPPORTED ones */
        q_ = bs[0];
        q_.aspect = 1; q_.access_after = 0;
        EXPECT(api->cmd_barrier(inst, list, &q_, 1), RHIFT_UNSUPPORTED);   /* aspect before access rules */
    }
    BAR(access_after, 0x4000, RHIFT_UNSUPPORTED);                        /* unknown access bit */
    BAR(stages_before, 8, RHIFT_UNSUPPORTED);                            /* unknown stage bit */
    BAR(access_after, RHIFT_ACCESS_BIT_DEPTH_WRITE, RHIFT_UNSUPPORTED);  /* T1 */
    BAR(access_after, 0, RHIFT_INVALID_ARG);                             /* texture after 0 */
    BAR(access_after, RHIFT_ACCESS_BIT_COPY_SRC | RHIFT_ACCESS_BIT_SAMPLED, RHIFT_INVALID_ARG);          /* 2 layouts */
    BAR(access_after, RHIFT_ACCESS_BIT_COLOR_ATTACHMENT | RHIFT_ACCESS_BIT_COPY_SRC, RHIFT_INVALID_ARG); /* write + */
    BAR(access_after, RHIFT_ACCESS_BIT_UNIFORM, RHIFT_INVALID_ARG);       /* buffer-only bit */
    BAR(access_after, RHIFT_ACCESS_BIT_SAMPLED, RHIFT_INVALID_ARG);       /* no SAMPLED usage */
    BAR(access_after, RHIFT_ACCESS_BIT_COPY_DST, RHIFT_INVALID_ARG);      /* no COPY_DST usage */
    BAR(access_after, RHIFT_ACCESS_BIT_STORAGE_WRITE, RHIFT_INVALID_ARG); /* no storage textures in T0 */
    BAR(access_after, RHIFT_ACCESS_BIT_PRESENT, RHIFT_INVALID_ARG);       /* H.1 C12: not a swapchain image */
    BAR(access_before, RHIFT_ACCESS_BIT_PRESENT, RHIFT_INVALID_ARG);
    BAR(mip_count, 1, RHIFT_OK);
    BAR(mip_count, 2, RHIFT_INVALID_ARG);
    BAR(mip_base, 1, RHIFT_INVALID_ARG);
    BAR(layer_count, 2, RHIFT_INVALID_ARG);
    BAR(handle, otex.v, RHIFT_WRONG_DEVICE);
    BAR(handle, vb.v, RHIFT_INVALID_ARG); /* a buffer handle as a texture */
    BAR(handle, 0, RHIFT_INVALID_ARG);
    bs[0] = bs[1];
    BAR(access_after, RHIFT_ACCESS_BIT_INDEX, RHIFT_INVALID_ARG);            /* no INDEX usage */
    BAR(access_after, RHIFT_ACCESS_BIT_COLOR_ATTACHMENT, RHIFT_INVALID_ARG); /* texture-only bit */
    BAR(access_after, RHIFT_ACCESS_BIT_HOST_READ, RHIFT_INVALID_ARG);        /* not READBACK */
    BAR(flags, RHIFT_BARRIER_FLAG_DISCARD, RHIFT_INVALID_ARG);
    BAR(aspect, 1, RHIFT_INVALID_ARG);   /* aspect on a buffer */
    BAR(split_id, 1, RHIFT_UNSUPPORTED);
    BAR(mip_count, 1, RHIFT_INVALID_ARG);
    BAR(access_after, 0, RHIFT_OK);
    BAR(handle, rb.v, RHIFT_INVALID_ARG); /* rb: COPY_DST only, not VERTEX */
    bs[0] = barrier(RHIFT_BARRIER_KIND_BUFFER, rb.v, RHIFT_ACCESS_BIT_COPY_DST, RHIFT_ACCESS_BIT_HOST_READ);
    EXPECT(api->cmd_barrier(inst, list, bs, 1), RHIFT_OK);
    bs[0] = bs[2];
    BAR(handle, tex.v, RHIFT_INVALID_ARG);
    BAR(access_after, RHIFT_ACCESS_BIT_COPY_SRC, RHIFT_UNSUPPORTED); /* GLOBAL: storage only in T0 */
    BAR(aspect, 2, RHIFT_INVALID_ARG);   /* aspect on GLOBAL */
    BAR(split_id, 7, RHIFT_UNSUPPORTED);
    BAR(mip_count, 1, RHIFT_INVALID_ARG);
    BAR(access_before, RHIFT_ACCESS_BIT_STORAGE_READ | RHIFT_ACCESS_BIT_STORAGE_WRITE, RHIFT_OK);
#undef BAR

    /* End + submit rules. */
    EXPECT(api->command_list_begin(inst, pool, &cd, &l2), RHIFT_OK);
    EXPECT(api->command_list_begin(inst, opool, &cd, &ol), RHIFT_OK);
    RhiftSubmitDesc sub;
    memset(&sub, 0, sizeof sub);
    sub.size = sizeof sub;
    RhiftCommandList lists[3] = { list, l2, list };
    uint64_t serial = 7;
    sub.lists = lists; sub.list_count = 1;
    EXPECT(api->queue_submit(inst, q, &sub, &serial), RHIFT_INVALID_ARG); /* still recording */
    EXPECT_TRUE(serial == 0);
    EXPECT(api->command_list_end(inst, list), RHIFT_OK);
    EXPECT(api->command_list_end(inst, l2), RHIFT_OK);
    EXPECT(api->command_list_end(inst, ol), RHIFT_OK);
    EXPECT(api->command_list_end(inst, list), RHIFT_INVALID_ARG);     /* twice */
    EXPECT(api->cmd_draw(inst, list, 3, 1, 0, 0), RHIFT_INVALID_ARG); /* ended */
    sub.list_count = 3;
    EXPECT(api->queue_submit(inst, q, &sub, &serial), RHIFT_INVALID_ARG); /* list twice */
    lists[2] = ol;
    EXPECT(api->queue_submit(inst, q, &sub, &serial), RHIFT_WRONG_DEVICE);
    sub.list_count = 2;
    EXPECT(api->queue_submit(inst, oq, &sub, &serial), RHIFT_WRONG_DEVICE);
    EXPECT(api->pipeline_destroy(inst, dev, bgra), RHIFT_OK); /* `list` used it */
    EXPECT(api->queue_submit(inst, q, &sub, &serial), RHIFT_STALE_HANDLE);
    EXPECT(api->command_list_destroy(inst, dev, list), RHIFT_OK); /* never submitted */
    lists[0] = l2; sub.list_count = 1;
    EXPECT(api->queue_submit(inst, q, &sub, &serial), RHIFT_OK); /* empty list */
    EXPECT_TRUE(serial == 1);
    EXPECT(api->queue_submit(inst, q, &sub, &serial), RHIFT_STALE_HANDLE); /* consumed */
    EXPECT(api->command_list_destroy(inst, dev, l2), RHIFT_STALE_HANDLE);

    /* A pipeline destroyed while recorded: the next use is STALE, never a dangling read. */
    EXPECT(api->command_list_begin(inst, pool, &cd, &list), RHIFT_OK);
    EXPECT(api->cmd_set_pipeline(inst, list, unused), RHIFT_OK);
    EXPECT(api->pipeline_destroy(inst, dev, unused), RHIFT_OK);
    EXPECT(api->cmd_push_constants(inst, list, 0, 4, pc), RHIFT_STALE_HANDLE);
    EXPECT(api->cmd_begin_rendering(inst, list, &rdesc), RHIFT_OK);
    EXPECT(api->cmd_draw(inst, list, 3, 1, 0, 0), RHIFT_STALE_HANDLE);
    EXPECT(api->cmd_end_rendering(inst, list), RHIFT_OK);
    EXPECT(api->command_list_end(inst, list), RHIFT_OK);
    lists[0] = list;
    EXPECT(api->queue_submit(inst, q, &sub, &serial), RHIFT_STALE_HANDLE);
    EXPECT(api->command_list_destroy(inst, dev, list), RHIFT_OK);

    /* Pool exhaustion: 64 lists recording, the 65th -> OUT_OF_MEMORY; completed submissions come back. */
    RhiftCommandList many[RHIFT_MAX_POOL_LISTS];
    for (uint32_t i = 0; i < RHIFT_MAX_POOL_LISTS; i++)
        EXPECT(api->command_list_begin(inst, pool, &cd, &many[i]), RHIFT_OK);
    list.v = 5;
    EXPECT(api->command_list_begin(inst, pool, &cd, &list), RHIFT_OUT_OF_MEMORY);
    EXPECT_TRUE(list.v == 0);
    for (uint32_t i = 0; i < RHIFT_MAX_POOL_LISTS; i++) EXPECT(api->command_list_end(inst, many[i]), RHIFT_OK);
    sub.lists = many; sub.list_count = RHIFT_MAX_POOL_LISTS;
    EXPECT(api->queue_submit(inst, q, &sub, &serial), RHIFT_OK);
    EXPECT(api->command_list_begin(inst, pool, &cd, &list), RHIFT_OK); /* NONE completes at once */

    /* Pool destroy takes its live lists; device destroy the rest. */
    EXPECT(api->command_list_begin(inst, pool, &cd, &l2), RHIFT_OK);
    EXPECT(api->command_pool_destroy(inst, dev, pool), RHIFT_OK);
    EXPECT(api->command_list_end(inst, list), RHIFT_STALE_HANDLE);
    EXPECT(api->command_list_destroy(inst, dev, l2), RHIFT_STALE_HANDLE);
    EXPECT(api->command_pool_destroy(inst, dev, pool), RHIFT_STALE_HANDLE);
    EXPECT(api->command_list_begin(inst, pool, &cd, &list), RHIFT_STALE_HANDLE);
    EXPECT(api->command_pool_create(inst, dev, &g_pool_desc, &pool), RHIFT_OK);
    EXPECT(api->command_list_begin(inst, pool, &cd, &list), RHIFT_OK);
    EXPECT(api->device_destroy(inst, dev), RHIFT_OK);
    EXPECT(api->command_list_end(inst, list), RHIFT_STALE_HANDLE);
    EXPECT(api->command_pool_destroy(inst, dev, pool), RHIFT_STALE_HANDLE);
    EXPECT(api->instance_destroy(inst), RHIFT_OK); /* `other` + its pool + an ended list still live */
    EXPECT_TRUE(g_allocs == g_frees);
}

/* M2 2.4c: RhiftCommandPoolDesc rules (size-first, flags, bounds 1024 / 65536, defaults), max_list_objects
   exhaustion at exactly N + 1 distinct objects, max_lists exhaustion, destroy-epoch submit (skip + scan paths). */
static void test_pool_desc(void)
{
    RhiftInstanceDesc id = instance_desc();
    id.alloc_fn = count_alloc; id.free_fn = count_free;
    g_allocs = g_frees = 0;
    RhiftInstance inst = NULL;
    EXPECT(api->instance_create(&id, &inst), RHIFT_OK);
    if (!inst) return;
    RhiftDeviceDesc dd = { .size = sizeof dd };
    RhiftDevice dev = { 0 };
    EXPECT(api->device_create(inst, &dd, &dev), RHIFT_OK);
    RhiftQueue q = { 0 };
    EXPECT(api->device_queue(inst, dev, RHIFT_QUEUE_GRAPHICS, 0, &q), RHIFT_OK);
    RhiftDeviceCaps caps;
    memset(&caps, 0, sizeof caps);
    caps.size = sizeof caps;
    EXPECT(api->device_caps(inst, dev, &caps), RHIFT_OK);

    /* Layout + desc rules. */
    EXPECT_TRUE(sizeof(RhiftCommandPoolDesc) == 20);
    RhiftCommandPool pool = { 0 };
    RhiftCommandPoolDesc pd = g_pool_desc;
    pool.v = 7;
    pd.size = 16; /* older / short desc */
    EXPECT(api->command_pool_create(inst, dev, &pd, &pool), RHIFT_INVALID_ARG);
    EXPECT_TRUE(pool.v == 0);
    pd.size = 0;
    EXPECT(api->command_pool_create(inst, dev, &pd, &pool), RHIFT_INVALID_ARG);
    pd = g_pool_desc; pd.flags = 1;
    EXPECT(api->command_pool_create(inst, dev, &pd, &pool), RHIFT_UNSUPPORTED);
    pd = g_pool_desc; pd.max_list_objects = 65537;
    EXPECT(api->command_pool_create(inst, dev, &pd, &pool), RHIFT_INVALID_ARG);
    pd.max_list_objects = caps.max_list_objects + 1;
    EXPECT(api->command_pool_create(inst, dev, &pd, &pool), RHIFT_INVALID_ARG);
    pd.max_list_objects = 0xFFFFFFFFu;
    EXPECT(api->command_pool_create(inst, dev, &pd, &pool), RHIFT_INVALID_ARG);
    pd = g_pool_desc; pd.max_lists = 1025;
    EXPECT(api->command_pool_create(inst, dev, &pd, &pool), RHIFT_INVALID_ARG);
    pd.max_lists = caps.max_pool_lists + 1;
    EXPECT(api->command_pool_create(inst, dev, &pd, &pool), RHIFT_INVALID_ARG);
    pd.max_lists = 0xFFFFFFFFu;
    EXPECT(api->command_pool_create(inst, dev, &pd, &pool), RHIFT_INVALID_ARG);
    pd = g_pool_desc; pd.max_lists = 1025; pd.flags = 1;
    EXPECT(api->command_pool_create(inst, dev, &pd, &pool), RHIFT_INVALID_ARG); /* bounds before flags */
    EXPECT_TRUE(pool.v == 0);
    /* Newer host: larger desc with a zero tail OK, nonzero tail UNSUPPORTED. */
    struct {
        RhiftCommandPoolDesc d;
        uint32_t extra[3];
    } wide;
    memset(&wide, 0, sizeof wide);
    wide.d = g_pool_desc; wide.d.size = sizeof wide;
    RhiftCommandPool wpool = { 0 };
    EXPECT(api->command_pool_create(inst, dev, &wide.d, &wpool), RHIFT_OK);
    wide.extra[2] = 1;
    EXPECT(api->command_pool_create(inst, dev, &wide.d, &pool), RHIFT_UNSUPPORTED);
    EXPECT(api->command_pool_destroy(inst, dev, wpool), RHIFT_OK);
    /* Bounds themselves accepted (storage is per list, made on first use: cheap here). */
    pd = g_pool_desc; pd.max_lists = 1024; pd.max_list_objects = 65536;
    RhiftCommandPool maxpool = { 0 };
    EXPECT(api->command_pool_create(inst, dev, &pd, &maxpool), RHIFT_OK);
    RhiftCommandListDesc cd = { sizeof cd, 0 };
    RhiftCommandList list = { 0 };
    EXPECT(api->command_list_begin(inst, maxpool, &cd, &list), RHIFT_OK);
    EXPECT(api->command_list_end(inst, list), RHIFT_OK);
    EXPECT(api->command_list_destroy(inst, dev, list), RHIFT_OK);
    EXPECT(api->command_pool_destroy(inst, dev, maxpool), RHIFT_OK);

    /* Buffers: one copy source + 4 destinations. */
    RhiftBufferDesc sbd = { sizeof sbd, RHIFT_BUFFER_USAGE_COPY_SRC, 256, RHIFT_MEMORY_UPLOAD, 0 };
    RhiftBufferDesc dbd = { sizeof dbd, RHIFT_BUFFER_USAGE_COPY_DST, 256, RHIFT_MEMORY_DEVICE, 0 };
    RhiftBuffer src = { 0 }, dst[4] = { { 0 } };
    EXPECT(api->buffer_create(inst, dev, &sbd, &src), RHIFT_OK);
    for (int i = 0; i < 4; i++) EXPECT(api->buffer_create(inst, dev, &dbd, &dst[i]), RHIFT_OK);

    /* Custom max_list_objects 3: src + dst[0..1] fit, re-use is free, the 4th distinct object -> OUT_OF_MEMORY. */
    pd = g_pool_desc; pd.max_list_objects = 3;
    EXPECT(api->command_pool_create(inst, dev, &pd, &pool), RHIFT_OK);
    EXPECT(api->command_list_begin(inst, pool, &cd, &list), RHIFT_OK);
    EXPECT(api->cmd_copy_buffer(inst, list, src, 0, dst[0], 0, 4), RHIFT_OK);
    EXPECT(api->cmd_copy_buffer(inst, list, src, 0, dst[1], 0, 4), RHIFT_OK);
    EXPECT(api->cmd_copy_buffer(inst, list, src, 0, dst[0], 4, 4), RHIFT_OK); /* already referenced */
    EXPECT(api->cmd_copy_buffer(inst, list, src, 0, dst[2], 0, 4), RHIFT_OUT_OF_MEMORY);
    EXPECT(api->cmd_copy_buffer(inst, list, src, 0, dst[1], 4, 4), RHIFT_OK); /* list still usable */
    EXPECT(api->command_list_end(inst, list), RHIFT_OK);
    /* Destroy-epoch skip path: nothing released since begin -> submit OK. */
    RhiftSubmitDesc sub = submit_desc();
    uint64_t serial = 0;
    sub.lists = &list; sub.list_count = 1;
    EXPECT(api->queue_submit(inst, q, &sub, &serial), RHIFT_OK);
    /* Scan path: an unrelated destroy after record -> still OK; a referenced one -> STALE_HANDLE. */
    EXPECT(api->command_list_begin(inst, pool, &cd, &list), RHIFT_OK);
    EXPECT(api->cmd_copy_buffer(inst, list, src, 0, dst[0], 0, 4), RHIFT_OK);
    EXPECT(api->command_list_end(inst, list), RHIFT_OK);
    EXPECT(api->buffer_destroy(inst, dev, dst[3]), RHIFT_OK);
    EXPECT(api->queue_submit(inst, q, &sub, &serial), RHIFT_OK);
    EXPECT(api->command_list_begin(inst, pool, &cd, &list), RHIFT_OK);
    EXPECT(api->cmd_copy_buffer(inst, list, src, 0, dst[2], 0, 4), RHIFT_OK);
    EXPECT(api->command_list_end(inst, list), RHIFT_OK);
    EXPECT(api->buffer_destroy(inst, dev, dst[2]), RHIFT_OK);
    EXPECT(api->queue_submit(inst, q, &sub, &serial), RHIFT_STALE_HANDLE);
    EXPECT(api->command_list_destroy(inst, dev, list), RHIFT_OK);
    /* A list destroyed / submitted elsewhere releases quietly: the skip path still sees live refs correctly. */
    RhiftCommandList other = { 0 };
    EXPECT(api->command_list_begin(inst, pool, &cd, &list), RHIFT_OK);
    EXPECT(api->command_list_begin(inst, pool, &cd, &other), RHIFT_OK);
    EXPECT(api->cmd_copy_buffer(inst, list, src, 0, dst[1], 0, 4), RHIFT_OK);
    EXPECT(api->command_list_destroy(inst, dev, other), RHIFT_OK);
    EXPECT(api->command_list_end(inst, list), RHIFT_OK);
    EXPECT(api->queue_submit(inst, q, &sub, &serial), RHIFT_OK);
    EXPECT(api->command_pool_destroy(inst, dev, pool), RHIFT_OK);

    /* Custom max_lists 2: the 3rd list recording -> OUT_OF_MEMORY. */
    pd = g_pool_desc; pd.max_lists = 2;
    EXPECT(api->command_pool_create(inst, dev, &pd, &pool), RHIFT_OK);
    RhiftCommandList two[3] = { { 0 } };
    EXPECT(api->command_list_begin(inst, pool, &cd, &two[0]), RHIFT_OK);
    EXPECT(api->command_list_begin(inst, pool, &cd, &two[1]), RHIFT_OK);
    two[2].v = 5;
    EXPECT(api->command_list_begin(inst, pool, &cd, &two[2]), RHIFT_OUT_OF_MEMORY);
    EXPECT_TRUE(two[2].v == 0);
    EXPECT(api->command_list_destroy(inst, dev, two[1]), RHIFT_OK);
    EXPECT(api->command_list_begin(inst, pool, &cd, &two[2]), RHIFT_OK);
    /* Pool destroyed with live lists; device + instance teardown frees the rest. */
    EXPECT(api->command_pool_destroy(inst, dev, pool), RHIFT_OK);
    EXPECT(api->command_list_end(inst, two[0]), RHIFT_STALE_HANDLE);
    pd = g_pool_desc; pd.max_list_objects = 65536;
    EXPECT(api->command_pool_create(inst, dev, &pd, &pool), RHIFT_OK);
    EXPECT(api->command_list_begin(inst, pool, &cd, &list), RHIFT_OK);
    EXPECT(api->device_destroy(inst, dev), RHIFT_OK);
    EXPECT(api->instance_destroy(inst), RHIFT_OK);
    EXPECT_TRUE(g_allocs == g_frees);
}

static RhiftSwapchainDesc swapchain_desc(void)
{
    RhiftSwapchainDesc d;
    memset(&d, 0, sizeof d);
    d.size = sizeof d;
    d.window.kind = RHIFT_WINDOW_WIN32_HWND;
    d.window.window = (void *)(uintptr_t)0x1234; /* NONE never touches the window */
    d.width = 64;
    d.height = 48;
    d.format = RHIFT_FORMAT_BGRA8_UNORM;
    d.usage = RHIFT_TEXTURE_USAGE_COLOR_ATTACHMENT;
    return d;
}

/* M1 1.10: swapchain desc rules, the frame protocol (acquire -> submit listing it -> present), image handle
   lifetimes across resize / destroy / device teardown, on NONE (virtual images). */
static void test_swapchains(void)
{
    RhiftInstanceDesc id = instance_desc();
    id.alloc_fn = count_alloc; id.free_fn = count_free;
    g_allocs = g_frees = 0;
    RhiftInstance inst = NULL;
    EXPECT(api->instance_create(&id, &inst), RHIFT_OK);
    if (!inst) return;
    RhiftDeviceDesc dd = { .size = sizeof dd };
    RhiftDevice dev = { 0 }, other = { 0 };
    EXPECT(api->device_create(inst, &dd, &dev), RHIFT_OK);
    EXPECT(api->device_create(inst, &dd, &other), RHIFT_OK);
    RhiftQueue q = { 0 }, oq = { 0 };
    EXPECT(api->device_queue(inst, dev, RHIFT_QUEUE_GRAPHICS, 0, &q), RHIFT_OK);
    EXPECT(api->device_queue(inst, other, RHIFT_QUEUE_GRAPHICS, 0, &oq), RHIFT_OK);

    /* Desc rules. */
    RhiftSwapchainDesc base = swapchain_desc(), d;
    RhiftSwapchain sc = { 0 }, bad = { 0 };
    EXPECT(api->swapchain_create(inst, dev, q, &base, NULL), RHIFT_INVALID_ARG);
    EXPECT(api->swapchain_create(inst, dev, q, NULL, &bad), RHIFT_INVALID_ARG);
    d = base; d.size = 8;
    EXPECT(api->swapchain_create(inst, dev, q, &d, &bad), RHIFT_INVALID_ARG);
    d = base; d.window.kind = 0;
    EXPECT(api->swapchain_create(inst, dev, q, &d, &bad), RHIFT_INVALID_ARG);
    d = base; d.window.kind = 99;
    EXPECT(api->swapchain_create(inst, dev, q, &d, &bad), RHIFT_INVALID_ARG);
    d = base; d.window.window = NULL;
    EXPECT(api->swapchain_create(inst, dev, q, &d, &bad), RHIFT_INVALID_ARG);
    d = base; d.window.window_id = 5; /* a field HWND does not use */
    EXPECT(api->swapchain_create(inst, dev, q, &d, &bad), RHIFT_INVALID_ARG);
    d = base; d.window.reserved0 = 1;
    EXPECT(api->swapchain_create(inst, dev, q, &d, &bad), RHIFT_UNSUPPORTED); /* reserved -> UNSUPPORTED (H.2b) */
    d = base; d.window.reserved1 = 1;
    EXPECT(api->swapchain_create(inst, dev, q, &d, &bad), RHIFT_UNSUPPORTED); /* reserved -> UNSUPPORTED (H.2b) */
    d = base; d.window.kind = RHIFT_WINDOW_WAYLAND; d.window.display = (void *)(uintptr_t)8;
    EXPECT(api->swapchain_create(inst, dev, q, &d, &bad), RHIFT_UNSUPPORTED); /* known kind, T0: HWND only */
    d = base; d.window.kind = RHIFT_WINDOW_XLIB; d.window.display = (void *)(uintptr_t)8; d.window.window = NULL;
    d.window.window_id = 7;
    EXPECT(api->swapchain_create(inst, dev, q, &d, &bad), RHIFT_UNSUPPORTED);
    d.window.window = (void *)(uintptr_t)8; /* XLIB uses window_id, not window */
    EXPECT(api->swapchain_create(inst, dev, q, &d, &bad), RHIFT_INVALID_ARG);
    d = base; d.window.kind = RHIFT_WINDOW_VK_SURFACE; d.window.window = NULL; d.window.window_id = 3;
    EXPECT(api->swapchain_create(inst, dev, q, &d, &bad), RHIFT_UNSUPPORTED);
    d = base; d.format = RHIFT_FORMAT_BGRA8_SRGB; /* sRGB is a view */
    EXPECT(api->swapchain_create(inst, dev, q, &d, &bad), RHIFT_INVALID_ARG);
    d = base; d.format = RHIFT_FORMAT_RGBA16_FLOAT;
    EXPECT(api->swapchain_create(inst, dev, q, &d, &bad), RHIFT_UNSUPPORTED);
    d = base; d.view_format = RHIFT_FORMAT_BGRA8_SRGB; /* not listed */
    EXPECT(api->swapchain_create(inst, dev, q, &d, &bad), RHIFT_INVALID_ARG);
    d = base; d.view_formats[0] = RHIFT_FORMAT_RGBA8_SRGB; /* other texel class */
    EXPECT(api->swapchain_create(inst, dev, q, &d, &bad), RHIFT_INVALID_ARG);
    d = base; d.usage = RHIFT_TEXTURE_USAGE_COPY_SRC;
    EXPECT(api->swapchain_create(inst, dev, q, &d, &bad), RHIFT_INVALID_ARG);
    d = base; d.usage |= RHIFT_TEXTURE_USAGE_SAMPLED;
    EXPECT(api->swapchain_create(inst, dev, q, &d, &bad), RHIFT_UNSUPPORTED);
    d = base; d.usage |= 0x100u;
    EXPECT(api->swapchain_create(inst, dev, q, &d, &bad), RHIFT_UNSUPPORTED);
    d = base; d.width = 0;
    EXPECT(api->swapchain_create(inst, dev, q, &d, &bad), RHIFT_INVALID_ARG);
    d = base; d.height = 1u << 20; /* over max_texture_2d */
    EXPECT(api->swapchain_create(inst, dev, q, &d, &bad), RHIFT_INVALID_ARG);
    d = base; d.image_count = 1;
    EXPECT(api->swapchain_create(inst, dev, q, &d, &bad), RHIFT_INVALID_ARG);
    d = base; d.image_count = RHIFT_MAX_SWAPCHAIN_IMAGES + 1;
    EXPECT(api->swapchain_create(inst, dev, q, &d, &bad), RHIFT_INVALID_ARG);
    {   /* 2.4g: cap 3 -> 8 (lavapipe X11 MAILBOX wants 4+): 8 images made. */
        RhiftSwapchain eight = { 0 };
        RhiftSwapchainImage img;
        memset(&img, 0, sizeof img); img.size = sizeof img;
        EXPECT_TRUE(RHIFT_MAX_SWAPCHAIN_IMAGES == 8u);
        d = base; d.image_count = RHIFT_MAX_SWAPCHAIN_IMAGES;
        EXPECT(api->swapchain_create(inst, dev, q, &d, &eight), RHIFT_OK);
        EXPECT(api->swapchain_acquire(inst, dev, eight, 0, &img), RHIFT_OK);
        EXPECT_TRUE(img.image_count == RHIFT_MAX_SWAPCHAIN_IMAGES && img.index < RHIFT_MAX_SWAPCHAIN_IMAGES);
        EXPECT_TRUE(img.texture.v != 0 && img.view.v != 0);
        EXPECT(api->swapchain_destroy(inst, dev, eight), RHIFT_OK);
    }
    /* H0d optional shape: NONE accepts every in-range mode / alpha / composition / WAITABLE (backends refuse what
       they cannot do: gpu/present.c); out of range stays INVALID_ARG. */
    {
        RhiftSwapchainDesc ok_shapes[6];
        for (int i = 0; i < 6; i++) ok_shapes[i] = base;
        ok_shapes[0].alpha = RHIFT_ALPHA_PREMULTIPLIED;
        ok_shapes[1].present_mode = RHIFT_PRESENT_MAILBOX;
        ok_shapes[2].present_mode = RHIFT_PRESENT_IMMEDIATE;
        ok_shapes[3].composition = RHIFT_COMPOSITION_DCOMP; ok_shapes[3].alpha = RHIFT_ALPHA_PREMULTIPLIED;
        ok_shapes[4].flags = RHIFT_SWAPCHAIN_FLAG_WAITABLE; ok_shapes[4].max_latency = 1;
        ok_shapes[5].flags = RHIFT_SWAPCHAIN_FLAG_WAITABLE; ok_shapes[5].max_latency = 16;
        for (int i = 0; i < 6; i++) {
            RhiftSwapchain t = { 0 };
            EXPECT(api->swapchain_create(inst, dev, q, &ok_shapes[i], &t), RHIFT_OK);
            uint64_t h = 9;
            /* WAITABLE on NONE: no OS handle (UNSUPPORTED, out zeroed); not WAITABLE: INVALID_ARG */
            EXPECT(api->swapchain_wait_handle(inst, dev, t, &h), i >= 4 ? RHIFT_UNSUPPORTED : RHIFT_INVALID_ARG);
            EXPECT_TRUE(h == 0);
            EXPECT(api->swapchain_destroy(inst, dev, t), RHIFT_OK);
        }
    }
    d = base; d.alpha = 2;
    EXPECT(api->swapchain_create(inst, dev, q, &d, &bad), RHIFT_INVALID_ARG);
    d = base; d.present_mode = 3;
    EXPECT(api->swapchain_create(inst, dev, q, &d, &bad), RHIFT_INVALID_ARG);
    d = base; d.composition = 2;
    EXPECT(api->swapchain_create(inst, dev, q, &d, &bad), RHIFT_INVALID_ARG);
    /* DCOMP needs an HWND (shape rule: INVALID_ARG before the kind's UNSUPPORTED) */
    d = base; d.composition = RHIFT_COMPOSITION_DCOMP; d.window.kind = RHIFT_WINDOW_WAYLAND;
    d.window.display = (void *)(uintptr_t)8;
    EXPECT(api->swapchain_create(inst, dev, q, &d, &bad), RHIFT_INVALID_ARG);
    d.window.reserved0 = 1; /* H.2e: window reserved fields checked first, before the DCOMP shape rule */
    EXPECT(api->swapchain_create(inst, dev, q, &d, &bad), RHIFT_UNSUPPORTED);
    d = base; d.flags = RHIFT_SWAPCHAIN_FLAG_WAITABLE;
    EXPECT(api->swapchain_create(inst, dev, q, &d, &bad), RHIFT_INVALID_ARG); /* max_latency 0 */
    d = base; d.flags = RHIFT_SWAPCHAIN_FLAG_WAITABLE; d.max_latency = 17;
    EXPECT(api->swapchain_create(inst, dev, q, &d, &bad), RHIFT_INVALID_ARG);
    d = base; d.max_latency = 2; /* without WAITABLE */
    EXPECT(api->swapchain_create(inst, dev, q, &d, &bad), RHIFT_INVALID_ARG);
    d = base; d.flags = 0x80u;
    EXPECT(api->swapchain_create(inst, dev, q, &d, &bad), RHIFT_UNSUPPORTED);
    d = base; d.flags = RHIFT_SWAPCHAIN_FLAG_TEST_SUBOPTIMAL; /* this instance has no TEST_HOOKS */
    EXPECT(api->swapchain_create(inst, dev, q, &d, &bad), RHIFT_UNSUPPORTED);
    EXPECT(api->swapchain_create(inst, dev, oq, &base, &bad), RHIFT_WRONG_DEVICE);
    EXPECT_TRUE(bad.v == 0);

    /* Create: BGRA8 images + a listed sRGB view, 3 images. */
    d = base; d.view_format = RHIFT_FORMAT_BGRA8_SRGB; d.view_formats[0] = RHIFT_FORMAT_BGRA8_SRGB;
    d.image_count = 3; d.usage |= RHIFT_TEXTURE_USAGE_COPY_SRC;
    EXPECT(api->swapchain_create(inst, dev, q, &d, &sc), RHIFT_OK);
    {   /* H.2d core rule: one swapchain per window per device (NONE has no OS to refuse it). */
        RhiftSwapchain twin = { 0 };
        EXPECT(api->swapchain_create(inst, dev, q, &base, &twin), RHIFT_INVALID_ARG);
        EXPECT_TRUE(twin.v == 0);
        RhiftSwapchainDesc w2 = base; w2.window.window = (void *)(uintptr_t)0x5678; /* another window: OK */
        EXPECT(api->swapchain_create(inst, dev, q, &w2, &twin), RHIFT_OK);
        EXPECT(api->swapchain_destroy(inst, dev, twin), RHIFT_OK);
        EXPECT(api->swapchain_create(inst, other, oq, &base, &twin), RHIFT_OK); /* same window, other device */
        EXPECT(api->swapchain_destroy(inst, other, twin), RHIFT_OK);
    }
    EXPECT(api->swapchain_destroy(inst, other, sc), RHIFT_WRONG_DEVICE);
    uint64_t wh = 9;
    EXPECT(api->swapchain_wait_handle(inst, dev, sc, &wh), RHIFT_INVALID_ARG); /* not WAITABLE */
    EXPECT_TRUE(wh == 0);
    EXPECT(api->swapchain_wait_handle(inst, dev, sc, NULL), RHIFT_INVALID_ARG);

    /* Frame protocol. */
    RhiftSwapchainImage img, img2;
    memset(&img, 0xAB, sizeof img);
    img.size = 4;
    EXPECT(api->swapchain_acquire(inst, dev, sc, RHIFT_TIMEOUT_INFINITE, NULL), RHIFT_INVALID_ARG);
    EXPECT(api->swapchain_present(inst, dev, sc), RHIFT_INVALID_ARG); /* nothing acquired */
    img.size = sizeof img;
    EXPECT(api->swapchain_acquire(inst, dev, sc, RHIFT_TIMEOUT_INFINITE, &img), RHIFT_OK);
    EXPECT_TRUE(img.index == 0 && img.texture.v != 0 && img.view.v != 0 && img.wait_ns == 0);
    EXPECT_TRUE(img.flags == 0 && img.image_count == 3);
    memset(&img2, 0, sizeof img2); img2.size = sizeof img2;
    EXPECT(api->swapchain_acquire(inst, dev, sc, 0, &img2), RHIFT_INVALID_ARG); /* one image at a time */
    EXPECT_TRUE(img2.texture.v == 0);
    EXPECT(api->swapchain_present(inst, dev, sc), RHIFT_INVALID_ARG); /* acquired, never submitted */
    EXPECT(api->texture_destroy(inst, dev, img.texture), RHIFT_INVALID_ARG);  /* owned by the swapchain */
    EXPECT(api->texture_view_destroy(inst, dev, img.view), RHIFT_INVALID_ARG);
    RhiftTextureViewDesc vd = view_desc();
    RhiftTextureView host_view = { 0 };
    EXPECT(api->texture_view_create(inst, dev, img.texture, &vd, &host_view), RHIFT_OK); /* dies with the image */

    /* Record into the image: barrier 0 -> COLOR_ATTACHMENT, render, -> PRESENT. */
    RhiftCommandPool pool = { 0 };
    EXPECT(api->command_pool_create(inst, dev, &g_pool_desc, &pool), RHIFT_OK);
    RhiftCommandListDesc cd = { sizeof cd, 0 };
    RhiftCommandList list = { 0 };
    EXPECT(api->command_list_begin(inst, pool, &cd, &list), RHIFT_OK);
    RhiftBarrier b;
    memset(&b, 0, sizeof b);
    b.kind = RHIFT_BARRIER_KIND_TEXTURE; b.handle = img.texture.v; b.access_after = RHIFT_ACCESS_BIT_COLOR_ATTACHMENT;
    EXPECT(api->cmd_barrier(inst, list, &b, 1), RHIFT_OK);
    RhiftColorAttachment ca;
    memset(&ca, 0, sizeof ca);
    ca.view = img.view; ca.load_op = RHIFT_LOAD_OP_CLEAR; ca.store_op = RHIFT_STORE_OP_STORE;
    RhiftRenderingDesc rdesc = { sizeof rdesc, 0, { 0, 0, 64, 48 }, &ca, 1, 0 };
    EXPECT(api->cmd_begin_rendering(inst, list, &rdesc), RHIFT_OK);
    EXPECT(api->cmd_end_rendering(inst, list), RHIFT_OK);
    b.access_before = RHIFT_ACCESS_BIT_COLOR_ATTACHMENT; b.access_after = RHIFT_ACCESS_BIT_PRESENT;
    EXPECT(api->cmd_barrier(inst, list, &b, 1), RHIFT_OK);
    EXPECT(api->command_list_end(inst, list), RHIFT_OK);

    /* Submit listing the swapchain: other device's queue / listed twice refused first, lists untouched. */
    RhiftSwapchain two[2] = { sc, sc };
    RhiftSubmitDesc sub = submit_desc();
    uint64_t serial = 0;
    sub.lists = &list; sub.list_count = 1; sub.swapchains = &sc; sub.swapchain_count = 1;
    EXPECT(api->queue_submit(inst, oq, &sub, &serial), RHIFT_WRONG_DEVICE);
    sub.swapchains = two; sub.swapchain_count = 2;
    EXPECT(api->queue_submit(inst, q, &sub, &serial), RHIFT_INVALID_ARG);
    sub.swapchains = &sc; sub.swapchain_count = 1;
    EXPECT(api->queue_submit(inst, q, &sub, &serial), RHIFT_OK);
    EXPECT_TRUE(serial != 0);
    sub.list_count = 0;
    EXPECT(api->queue_submit(inst, q, &sub, &serial), RHIFT_INVALID_ARG); /* already submitted, not acquired */
    EXPECT(api->swapchain_present(inst, dev, sc), RHIFT_OK);
    EXPECT(api->swapchain_present(inst, dev, sc), RHIFT_INVALID_ARG);

    /* Next frames: images rotate; a submit with no lists can carry the swapchain. */
    EXPECT(api->swapchain_acquire(inst, dev, sc, RHIFT_TIMEOUT_INFINITE, &img2), RHIFT_OK);
    EXPECT_TRUE(img2.index == 1 && img2.texture.v != img.texture.v);
    EXPECT(api->queue_submit(inst, q, &sub, &serial), RHIFT_OK);
    EXPECT(api->swapchain_present(inst, dev, sc), RHIFT_OK);

    /* Resize: old handles STALE (host view too), new ones work; zero extent -> NOT_READY until a real one. */
    EXPECT(api->swapchain_resize(inst, dev, sc, 1u << 20, 32), RHIFT_INVALID_ARG);
    EXPECT(api->swapchain_resize(inst, dev, sc, 32, 16), RHIFT_OK);
    EXPECT(api->texture_view_destroy(inst, dev, host_view), RHIFT_STALE_HANDLE);
    EXPECT(api->texture_view_create(inst, dev, img.texture, &vd, &host_view), RHIFT_STALE_HANDLE);
    EXPECT(api->command_list_begin(inst, pool, &cd, &list), RHIFT_OK);
    b.handle = img.texture.v; b.access_before = 0; b.access_after = RHIFT_ACCESS_BIT_COLOR_ATTACHMENT;
    EXPECT(api->cmd_barrier(inst, list, &b, 1), RHIFT_STALE_HANDLE);
    EXPECT(api->command_list_destroy(inst, dev, list), RHIFT_OK);
    EXPECT(api->swapchain_acquire(inst, dev, sc, RHIFT_TIMEOUT_INFINITE, &img), RHIFT_OK);
    EXPECT_TRUE(img.texture.v != img2.texture.v);
    EXPECT(api->queue_submit(inst, q, &sub, &serial), RHIFT_OK);
    /* Between the submit that wrote it and present (H.1 A3: from acquire to that submit, resize drops the image). */
    EXPECT(api->swapchain_resize(inst, dev, sc, 8, 8), RHIFT_INVALID_ARG);
    EXPECT(api->swapchain_present(inst, dev, sc), RHIFT_OK);
    EXPECT(api->swapchain_resize(inst, dev, sc, 0, 16), RHIFT_OK);
    img2.index = 7;
    EXPECT(api->swapchain_acquire(inst, dev, sc, RHIFT_TIMEOUT_INFINITE, &img2), RHIFT_NOT_READY);
    EXPECT_TRUE(img2.index == 0 && img2.texture.v == 0);
    EXPECT(api->texture_destroy(inst, dev, img.texture), RHIFT_STALE_HANDLE);
    EXPECT(api->swapchain_resize(inst, dev, sc, 64, 64), RHIFT_OK);
    EXPECT(api->swapchain_acquire(inst, dev, sc, RHIFT_TIMEOUT_INFINITE, &img2), RHIFT_OK);

    /* Destroy with an image acquired: everything goes; a second swapchain + a device teardown leak nothing. */
    EXPECT(api->swapchain_destroy(inst, dev, sc), RHIFT_OK);
    EXPECT(api->swapchain_destroy(inst, dev, sc), RHIFT_STALE_HANDLE);
    EXPECT(api->swapchain_acquire(inst, dev, sc, 0, &img), RHIFT_STALE_HANDLE);
    EXPECT(api->swapchain_present(inst, dev, sc), RHIFT_STALE_HANDLE);
    EXPECT(api->swapchain_resize(inst, dev, sc, 8, 8), RHIFT_STALE_HANDLE);
    EXPECT(api->texture_view_create(inst, dev, img2.texture, &vd, &host_view), RHIFT_STALE_HANDLE);
    EXPECT(api->swapchain_create(inst, dev, q, &base, &sc), RHIFT_OK);
    EXPECT(api->swapchain_acquire(inst, dev, sc, 0, &img), RHIFT_OK);
    EXPECT(api->texture_view_create(inst, dev, img.texture, &vd, &host_view), RHIFT_OK);
    RhiftSwapchain osc = { 0 };
    EXPECT(api->swapchain_create(inst, other, oq, &base, &osc), RHIFT_OK);
    EXPECT(api->device_destroy(inst, dev), RHIFT_OK);
    EXPECT(api->swapchain_present(inst, dev, sc), RHIFT_STALE_HANDLE);
    EXPECT(api->instance_destroy(inst), RHIFT_OK); /* `other` + its swapchain still live */
    EXPECT_TRUE(g_allocs == g_frees);
}

/* H0d (H0-21): RhiftSwapchainImage tail (flags + image_count) size rules, the SUBOPTIMAL latch through the
   TEST_SUBOPTIMAL hook (needs TEST_HOOKS), WAITABLE acquire on NONE (no wait, wait_ns 0). */
static RhiftStatus present_frame(RhiftInstance inst, RhiftDevice dev, RhiftQueue q, RhiftSwapchain sc)
{
    RhiftSubmitDesc sub = submit_desc();
    uint64_t serial = 0;
    sub.swapchains = &sc; sub.swapchain_count = 1;
    RhiftStatus s = api->queue_submit(inst, q, &sub, &serial);
    return s ? s : api->swapchain_present(inst, dev, sc);
}

static void test_swapchain_tail(void)
{
    EXPECT_TRUE(sizeof(RhiftSwapchainImage) == 40);
    EXPECT_TRUE(offsetof(RhiftSwapchainImage, flags) == 32 && offsetof(RhiftSwapchainImage, image_count) == 36);
    EXPECT_TRUE(RHIFT_SWAPCHAIN_IMAGE_FLAG_SUBOPTIMAL == 0x1u);
    RhiftInstanceDesc id = instance_desc();
    id.flags = RHIFT_INSTANCE_FLAG_TEST_HOOKS;
    id.alloc_fn = count_alloc; id.free_fn = count_free;
    g_allocs = g_frees = 0;
    RhiftInstance inst = NULL;
    EXPECT(api->instance_create(&id, &inst), RHIFT_OK);
    if (!inst) return;
    RhiftDeviceDesc dd = { .size = sizeof dd };
    RhiftDevice dev = { 0 };
    EXPECT(api->device_create(inst, &dd, &dev), RHIFT_OK);
    RhiftQueue q = { 0 };
    EXPECT(api->device_queue(inst, dev, RHIFT_QUEUE_GRAPHICS, 0, &q), RHIFT_OK);

    RhiftSwapchainDesc d = swapchain_desc();
    d.flags = RHIFT_SWAPCHAIN_FLAG_TEST_SUBOPTIMAL;
    RhiftSwapchain sc = { 0 };
    EXPECT(api->swapchain_create(inst, dev, q, &d, &sc), RHIFT_OK);
    /* 32-B (pre-H0d) host: first five fields filled, bytes past 32 untouched. */
    union { uint8_t b[64]; RhiftSwapchainImage img; uint64_t align; } raw;
    memset(raw.b, 0xCD, sizeof raw.b);
    raw.img.size = 32;
    EXPECT(api->swapchain_acquire(inst, dev, sc, 0, &raw.img), RHIFT_OK);
    EXPECT_TRUE(raw.img.texture.v != 0 && raw.img.view.v != 0 && raw.img.wait_ns == 0);
    int untouched = 1;
    for (int i = 32; i < 64; i++) untouched &= raw.b[i] == 0xCD;
    EXPECT_TRUE(untouched);
    EXPECT(present_frame(inst, dev, q, sc), RHIFT_OK); /* forced suboptimal */
    /* 40-B host: SUBOPTIMAL reported at the next acquire, real image count. */
    RhiftSwapchainImage img;
    memset(&img, 0xCD, sizeof img);
    img.size = sizeof img;
    EXPECT(api->swapchain_acquire(inst, dev, sc, RHIFT_TIMEOUT_INFINITE, &img), RHIFT_OK);
    EXPECT_TRUE(img.flags == RHIFT_SWAPCHAIN_IMAGE_FLAG_SUBOPTIMAL && img.image_count == 2 && img.wait_ns == 0);
    EXPECT(present_frame(inst, dev, q, sc), RHIFT_OK);
    /* Wider host (48 B): its tail past 40 zeroed; flag again (each forced present reports). */
    memset(raw.b, 0xCD, sizeof raw.b);
    raw.img.size = 48;
    EXPECT(api->swapchain_acquire(inst, dev, sc, 0, &raw.img), RHIFT_OK);
    EXPECT_TRUE(raw.img.flags == RHIFT_SWAPCHAIN_IMAGE_FLAG_SUBOPTIMAL && raw.img.image_count == 2);
    int zeroed = 1;
    for (int i = 40; i < 48; i++) zeroed &= raw.b[i] == 0;
    EXPECT_TRUE(zeroed && raw.b[48] == 0xCD);
    EXPECT(present_frame(inst, dev, q, sc), RHIFT_OK);
    /* Resize clears the latch: the first acquire after it reports 0. */
    EXPECT(api->swapchain_resize(inst, dev, sc, 32, 32), RHIFT_OK);
    memset(&img, 0, sizeof img); img.size = sizeof img;
    EXPECT(api->swapchain_acquire(inst, dev, sc, 0, &img), RHIFT_OK);
    EXPECT_TRUE(img.flags == 0 && img.image_count == 2);
    /* H.1 A3: resize mid-frame (acquired above, never submitted) gives the image back; acquire works after it. */
    EXPECT(api->swapchain_resize(inst, dev, sc, 32, 32), RHIFT_OK);
    EXPECT(api->texture_view_destroy(inst, dev, img.view), RHIFT_STALE_HANDLE); /* the dropped image's view is gone */
    memset(&img, 0, sizeof img); img.size = sizeof img;
    EXPECT(api->swapchain_acquire(inst, dev, sc, 0, &img), RHIFT_OK);
    /* Non-OK acquire zeroes the tail too. */
    EXPECT(present_frame(inst, dev, q, sc), RHIFT_OK);
    EXPECT(api->swapchain_resize(inst, dev, sc, 0, 0), RHIFT_OK);
    memset(&img, 0xCD, sizeof img); img.size = sizeof img;
    EXPECT(api->swapchain_acquire(inst, dev, sc, 0, &img), RHIFT_NOT_READY);
    EXPECT_TRUE(img.flags == 0 && img.image_count == 0 && img.texture.v == 0);
    EXPECT(api->swapchain_destroy(inst, dev, sc), RHIFT_OK);

    /* No hook: a presented frame never reports SUBOPTIMAL on NONE. WAITABLE: acquire OK at 0 / finite / infinite. */
    d = swapchain_desc();
    d.flags = RHIFT_SWAPCHAIN_FLAG_WAITABLE; d.max_latency = 1; d.image_count = 3;
    EXPECT(api->swapchain_create(inst, dev, q, &d, &sc), RHIFT_OK);
    uint64_t timeouts[3] = { 0, 1000000, RHIFT_TIMEOUT_INFINITE };
    for (int i = 0; i < 3; i++) {
        memset(&img, 0xCD, sizeof img); img.size = sizeof img;
        EXPECT(api->swapchain_acquire(inst, dev, sc, timeouts[i], &img), RHIFT_OK);
        EXPECT_TRUE(img.flags == 0 && img.image_count == 3 && img.wait_ns == 0);
        EXPECT(present_frame(inst, dev, q, sc), RHIFT_OK);
    }
    EXPECT(api->instance_destroy(inst), RHIFT_OK); /* device + swapchain cascade */
    EXPECT_TRUE(g_allocs == g_frees);
}

/* M1 1.7b: samplers, bind groups, cmd_bind_group, buffer -> buffer / texture copies (core rules, NONE backend). */
static void test_bind_groups(void)
{
    RhiftInstanceDesc id = instance_desc();
    id.alloc_fn = count_alloc; id.free_fn = count_free;
    g_allocs = g_frees = 0;
    RhiftInstance inst = NULL;
    EXPECT(api->instance_create(&id, &inst), RHIFT_OK);
    if (!inst) return;
    RhiftDeviceDesc dd = { .size = sizeof dd };
    RhiftDevice dev = { 0 }, other = { 0 }, bad_dev = { 0 };
    dd.descriptor_capacity = RHIFT_MAX_DESCRIPTOR_CAPACITY + 1;
    EXPECT(api->device_create(inst, &dd, &bad_dev), RHIFT_INVALID_ARG);
    dd.descriptor_capacity = 0; dd.sampler_capacity = RHIFT_MAX_SAMPLER_CAPACITY + 1;
    EXPECT(api->device_create(inst, &dd, &bad_dev), RHIFT_INVALID_ARG);
    dd.sampler_capacity = RHIFT_MAX_SAMPLER_CAPACITY;
    EXPECT(api->device_create(inst, &dd, &dev), RHIFT_OK);
    dd.sampler_capacity = 0;
    EXPECT(api->device_create(inst, &dd, &other), RHIFT_OK);
    make_dxbc();

    /* Samplers. */
    RhiftSamplerDesc smd = { sizeof smd, 0, RHIFT_FILTER_NEAREST, RHIFT_FILTER_LINEAR, RHIFT_FILTER_NEAREST,
        RHIFT_ADDRESS_CLAMP, RHIFT_ADDRESS_WRAP, RHIFT_ADDRESS_MIRROR };
    RhiftSampler smp = { 0 }, osmp = { 0 }, sbad = { 0 };
    RhiftSamplerDesc s2 = smd; s2.flags = 1;
    EXPECT(api->sampler_create(inst, dev, &s2, &sbad), RHIFT_UNSUPPORTED);
    s2 = smd; s2.min_filter = 2;
    EXPECT(api->sampler_create(inst, dev, &s2, &sbad), RHIFT_INVALID_ARG);
    s2 = smd; s2.address_w = 3;
    EXPECT(api->sampler_create(inst, dev, &s2, &sbad), RHIFT_INVALID_ARG);
    s2 = smd; s2.size = 8;
    EXPECT(api->sampler_create(inst, dev, &s2, &sbad), RHIFT_INVALID_ARG);
    EXPECT(api->sampler_create(inst, dev, NULL, &sbad), RHIFT_INVALID_ARG);
    EXPECT(api->sampler_create(inst, dev, &smd, NULL), RHIFT_INVALID_ARG);
    EXPECT_TRUE(sbad.v == 0);
    EXPECT(api->sampler_create(inst, dev, &smd, &smp), RHIFT_OK);
    EXPECT(api->sampler_create(inst, other, &smd, &osmp), RHIFT_OK);
    EXPECT(api->sampler_destroy(inst, other, smp), RHIFT_WRONG_DEVICE);

    /* Resources: 4x4 sampled texture + view, uniform 1024 B, storage 256 B, copy buffers. */
    RhiftTextureDesc td = texture_desc(RHIFT_FORMAT_RGBA8_UNORM,
        RHIFT_TEXTURE_USAGE_SAMPLED | RHIFT_TEXTURE_USAGE_COPY_DST, 4, 4);
    RhiftTexture tex = { 0 }, target = { 0 };
    EXPECT(api->texture_create(inst, dev, &td, &tex), RHIFT_OK);
    RhiftTextureDesc rtd = texture_desc(RHIFT_FORMAT_RGBA8_UNORM, RHIFT_TEXTURE_USAGE_COLOR_ATTACHMENT, 64, 64);
    EXPECT(api->texture_create(inst, dev, &rtd, &target), RHIFT_OK);
    RhiftTextureViewDesc vd = view_desc();
    RhiftTextureView view = { 0 }, rview = { 0 };
    EXPECT(api->texture_view_create(inst, dev, tex, &vd, &view), RHIFT_OK);
    EXPECT(api->texture_view_create(inst, dev, target, &vd, &rview), RHIFT_OK);
    /* H.1 A4: an integer-format view must not reach a FLOAT / HALF texture binding (sampled as float). */
    RhiftTextureDesc utd = texture_desc(RHIFT_FORMAT_R32_UINT, RHIFT_TEXTURE_USAGE_SAMPLED, 4, 4);
    RhiftTexture utex = { 0 };
    RhiftTextureView uview = { 0 };
    EXPECT(api->texture_create(inst, dev, &utd, &utex), RHIFT_OK);
    EXPECT(api->texture_view_create(inst, dev, utex, &vd, &uview), RHIFT_OK);
    RhiftBufferDesc ubd = { sizeof ubd, RHIFT_BUFFER_USAGE_UNIFORM, 1024, RHIFT_MEMORY_UPLOAD, 0 };
    RhiftBufferDesc sbd = { sizeof sbd, RHIFT_BUFFER_USAGE_STORAGE | RHIFT_BUFFER_USAGE_COPY_DST, 256, RHIFT_MEMORY_DEVICE, 0 };
    RhiftBufferDesc cbd = { sizeof cbd, RHIFT_BUFFER_USAGE_COPY_SRC, 256, RHIFT_MEMORY_UPLOAD, 0 };
    RhiftBuffer ub = { 0 }, sb = { 0 }, cb = { 0 }, ub2 = { 0 };
    EXPECT(api->buffer_create(inst, dev, &ubd, &ub), RHIFT_OK);
    EXPECT(api->buffer_create(inst, dev, &ubd, &ub2), RHIFT_OK);
    EXPECT(api->buffer_create(inst, dev, &sbd, &sb), RHIFT_OK);
    EXPECT(api->buffer_create(inst, dev, &cbd, &cb), RHIFT_OK);

    /* Layout: set 0 = dynamic UB 0, read-only storage 1, texture 2, dynamic sampler 3, UB 4; set 2 = static sampler. */
    RhiftLayoutBinding b[5];
    memset(b, 0, sizeof b);
    b[0].binding = 0; b[0].kind = RHIFT_BINDING_KIND_UNIFORM_BUFFER; b[0].flags = RHIFT_BINDING_FLAG_DYNAMIC_OFFSET;
    b[1].binding = 1; b[1].kind = RHIFT_BINDING_KIND_STORAGE_BUFFER; b[1].access = RHIFT_ACCESS_READ;
    b[2].binding = 2; b[2].kind = RHIFT_BINDING_KIND_TEXTURE; b[2].shape = RHIFT_SHAPE_2D; b[2].texel = RHIFT_TEXEL_FLOAT;
    b[2].texel_components = 4;
    b[3].binding = 3; b[3].kind = RHIFT_BINDING_KIND_SAMPLER;
    b[4].binding = 4; b[4].kind = RHIFT_BINDING_KIND_UNIFORM_BUFFER;
    RhiftLayoutBinding st;
    memset(&st, 0, sizeof st);
    st.binding = 0; st.kind = RHIFT_BINDING_KIND_SAMPLER; st.flags = RHIFT_BINDING_FLAG_STATIC_SAMPLER;
    st.filter = RHIFT_FILTER_NEAREST; st.address = RHIFT_ADDRESS_CLAMP;
    RhiftLayoutSet sets[2] = { { 0, 5, b, 0, 0 }, { 2, 1, &st, 0, 0 } };
    RhiftPipelineLayoutDesc ld = { sizeof ld, 0, NULL, sets, 2, 0 };
    RhiftPipelineLayout layout = { 0 }, twin = { 0 }, stage_twin = { 0 }, rw_layout = { 0 }, olayout = { 0 };
    EXPECT(api->pipeline_layout_create(inst, dev, &ld, &layout), RHIFT_OK);
    for (int k = 0; k < 5; k++) b[k].count = 1; /* count 1 == count 0: the twin still has an identical list */
    EXPECT(api->pipeline_layout_create(inst, dev, &ld, &twin), RHIFT_OK);
    for (int k = 0; k < 5; k++) b[k].count = 0;
    b[4].stages = RHIFT_STAGE_FRAGMENT; /* R143: differs from `layout` in one binding's stages only */
    EXPECT(api->pipeline_layout_create(inst, dev, &ld, &stage_twin), RHIFT_OK);
    b[4].stages = 0;
    EXPECT(api->pipeline_layout_create(inst, other, &ld, &olayout), RHIFT_OK);
    b[1].access = RHIFT_ACCESS_READ_WRITE;
    EXPECT(api->pipeline_layout_create(inst, dev, &ld, &rw_layout), RHIFT_UNSUPPORTED); /* B9: no STORAGE_RW */
    EXPECT_TRUE(rw_layout.v == 0);
    b[1].access = RHIFT_ACCESS_READ;

    RhiftBindEntry e[4];
    memset(e, 0, sizeof e);
    e[0].binding = 0; e[0].handle = ub.v; e[0].offset = 0; e[0].range = 64;
    e[1].binding = 1; e[1].handle = sb.v; e[1].offset = 16; e[1].range = 0;
    e[2].binding = 2; e[2].handle = view.v;
    e[3].binding = 3; e[3].handle = smp.v;
    RhiftBindEntry e5[5];
    memcpy(e5, e, sizeof e);
    memset(&e5[4], 0, sizeof e5[4]);
    e5[4].binding = 4; e5[4].handle = ub2.v; e5[4].offset = 256; e5[4].range = 0;
    RhiftBindGroupDesc gd = { sizeof gd, 0, layout, 0, 5, e5, 0 };
    RhiftBindGroup group = { 0 }, twin_group = { 0 }, stage_group = { 0 }, sgroup = { 0 }, gbad = { 0 };
    RhiftBindGroupDesc g2 = gd;

    /* Desc-level rules. */
    EXPECT(api->bind_group_create(inst, dev, NULL, &gbad), RHIFT_INVALID_ARG);
    EXPECT(api->bind_group_create(inst, dev, &gd, NULL), RHIFT_INVALID_ARG);
    g2.flags = 1;
    EXPECT(api->bind_group_create(inst, dev, &g2, &gbad), RHIFT_UNSUPPORTED);
    g2 = gd; g2.reserved0 = 1;
    EXPECT(api->bind_group_create(inst, dev, &g2, &gbad), RHIFT_UNSUPPORTED);
    g2 = gd; g2.set = 1; /* not declared */
    EXPECT(api->bind_group_create(inst, dev, &g2, &gbad), RHIFT_INVALID_ARG);
    g2 = gd; g2.entry_count = 4; /* binding 4 missing */
    EXPECT(api->bind_group_create(inst, dev, &g2, &gbad), RHIFT_INVALID_ARG);
    g2 = gd; g2.entries = NULL;
    EXPECT(api->bind_group_create(inst, dev, &g2, &gbad), RHIFT_INVALID_ARG);
    g2 = gd; g2.entry_count = RHIFT_MAX_SET_BINDINGS + 1;
    EXPECT(api->bind_group_create(inst, dev, &g2, &gbad), RHIFT_INVALID_ARG);
    g2 = gd; g2.layout = olayout;
    EXPECT(api->bind_group_create(inst, dev, &g2, &gbad), RHIFT_WRONG_DEVICE);
    g2 = gd; g2.layout.v = ub.v;
    EXPECT(api->bind_group_create(inst, dev, &g2, &gbad), RHIFT_INVALID_ARG);

    /* Entry rules (each case mutates one entry, then restores it). */
    RhiftBindEntry keep;
#define ENTRY_CASE(i, stmt, want) do { keep = e5[i]; stmt; EXPECT(api->bind_group_create(inst, dev, &gd, &gbad), want); e5[i] = keep; } while (0)
    ENTRY_CASE(0, e5[0].array_index = 1, RHIFT_UNSUPPORTED);
    ENTRY_CASE(0, e5[0].reserved0 = 1, RHIFT_UNSUPPORTED);
    ENTRY_CASE(1, e5[1].binding = 0, RHIFT_INVALID_ARG);          /* duplicate */
    ENTRY_CASE(1, e5[1].binding = 9, RHIFT_INVALID_ARG);          /* not in the set */
    ENTRY_CASE(0, e5[0].range = 0, RHIFT_INVALID_ARG);            /* dynamic needs a range */
    ENTRY_CASE(0, e5[0].offset = 128, RHIFT_INVALID_ARG);         /* % 256 */
    ENTRY_CASE(0, e5[0].range = 65540, RHIFT_INVALID_ARG);        /* > buffer */
    ENTRY_CASE(0, e5[0].offset = 1024, RHIFT_INVALID_ARG);        /* at the end */
    ENTRY_CASE(0, e5[0].handle = sb.v, RHIFT_INVALID_ARG);        /* not UNIFORM */
    ENTRY_CASE(0, e5[0].handle = view.v, RHIFT_INVALID_ARG);      /* not a buffer */
    ENTRY_CASE(0, e5[0].handle = 0, RHIFT_INVALID_ARG);
    ENTRY_CASE(1, e5[1].offset = 8, RHIFT_INVALID_ARG);           /* % storage_offset_align (16) */
    ENTRY_CASE(1, e5[1].range = 6, RHIFT_INVALID_ARG);            /* % 4 */
    ENTRY_CASE(1, e5[1].range = 256, RHIFT_INVALID_ARG);          /* 16 + 256 > 256 */
    ENTRY_CASE(1, e5[1].handle = ub.v, RHIFT_INVALID_ARG);        /* not STORAGE */
    ENTRY_CASE(2, e5[2].handle = rview.v, RHIFT_INVALID_ARG);     /* texture not SAMPLED */
    ENTRY_CASE(2, e5[2].offset = 4, RHIFT_INVALID_ARG);
    ENTRY_CASE(2, e5[2].handle = tex.v, RHIFT_INVALID_ARG);       /* a texture, not a view */
    ENTRY_CASE(2, e5[2].handle = uview.v, RHIFT_INVALID_ARG);     /* H.1 A4: R32_UINT view, FLOAT binding */
    ENTRY_CASE(3, e5[3].handle = osmp.v, RHIFT_WRONG_DEVICE);
    ENTRY_CASE(3, e5[3].range = 4, RHIFT_INVALID_ARG);
    ENTRY_CASE(3, e5[3].handle = view.v, RHIFT_INVALID_ARG);
    ENTRY_CASE(4, e5[4].offset = UINT64_MAX - 255, RHIFT_INVALID_ARG);
#undef ENTRY_CASE
    EXPECT_TRUE(gbad.v == 0);
    /* H.1 A8: a non-dynamic UNIFORM entry with range 0 binds min(to the end, 65536): a buffer larger than 64 KiB is OK. */
    {
        RhiftBufferDesc bigd = { sizeof bigd, RHIFT_BUFFER_USAGE_UNIFORM, 2 * RHIFT_MAX_UNIFORM_RANGE, RHIFT_MEMORY_UPLOAD, 0 };
        RhiftBuffer big = { 0 };
        RhiftBindGroup bg = { 0 };
        EXPECT(api->buffer_create(inst, dev, &bigd, &big), RHIFT_OK);
        keep = e5[4]; e5[4].handle = big.v; e5[4].offset = 256; e5[4].range = 0;
        EXPECT(api->bind_group_create(inst, dev, &gd, &bg), RHIFT_OK);
        e5[4].range = RHIFT_MAX_UNIFORM_RANGE + 256; /* an explicit range still has the cap */
        EXPECT(api->bind_group_create(inst, dev, &gd, &gbad), RHIFT_INVALID_ARG);
        e5[4] = keep;
        EXPECT(api->bind_group_destroy(inst, dev, bg), RHIFT_OK);
        EXPECT(api->buffer_destroy(inst, dev, big), RHIFT_OK);
    }
    EXPECT(api->bind_group_create(inst, dev, &gd, &group), RHIFT_OK);
    g2 = gd; g2.layout = twin;
    EXPECT(api->bind_group_create(inst, dev, &g2, &twin_group), RHIFT_OK);
    g2.layout = stage_twin;
    EXPECT(api->bind_group_create(inst, dev, &g2, &stage_group), RHIFT_OK);
    RhiftBindGroupDesc sgd = { sizeof sgd, 0, layout, 2, 0, NULL, 0 };
    RhiftBindEntry stat = { 0 };
    stat.binding = 0; stat.handle = smp.v;
    sgd.entry_count = 1; sgd.entries = &stat;
    EXPECT(api->bind_group_create(inst, dev, &sgd, &gbad), RHIFT_INVALID_ARG); /* no entry for a static sampler */
    sgd.entry_count = 0; sgd.entries = NULL;
    EXPECT(api->bind_group_create(inst, dev, &sgd, &sgroup), RHIFT_OK);
    EXPECT(api->bind_group_destroy(inst, other, group), RHIFT_WRONG_DEVICE);
    /* The group keeps its layout alive. */
    EXPECT(api->pipeline_layout_destroy(inst, dev, twin), RHIFT_OK);
    EXPECT(api->pipeline_layout_destroy(inst, dev, stage_twin), RHIFT_OK);

    /* Pipeline + list. */
    RhiftGraphicsPipelineDesc pd = pipe_desc(layout, g_dxbc, sizeof g_dxbc);
    RhiftPipeline pipe = { 0 };
    EXPECT(api->graphics_pipeline_create(inst, dev, &pd, &pipe), RHIFT_OK);
    RhiftCommandPool pool = { 0 };
    EXPECT(api->command_pool_create(inst, dev, &g_pool_desc, &pool), RHIFT_OK);
    RhiftCommandListDesc cd = { sizeof cd, 0 };
    RhiftCommandList list = { 0 };
    EXPECT(api->command_list_begin(inst, pool, &cd, &list), RHIFT_OK);

    /* Copies (outside rendering). */
    EXPECT(api->cmd_copy_buffer(inst, list, cb, 0, sb, 0, 256), RHIFT_OK);
    EXPECT(api->cmd_copy_buffer(inst, list, cb, 0, sb, 0, 0), RHIFT_INVALID_ARG);
    EXPECT(api->cmd_copy_buffer(inst, list, cb, 2, sb, 0, 4), RHIFT_INVALID_ARG);
    EXPECT(api->cmd_copy_buffer(inst, list, cb, 0, sb, 0, 6), RHIFT_INVALID_ARG);
    EXPECT(api->cmd_copy_buffer(inst, list, cb, 4, sb, 0, 256), RHIFT_INVALID_ARG);  /* past src */
    EXPECT(api->cmd_copy_buffer(inst, list, cb, 0, sb, UINT64_MAX - 3, 8), RHIFT_INVALID_ARG);
    EXPECT(api->cmd_copy_buffer(inst, list, cb, 0, cb, 128, 4), RHIFT_INVALID_ARG);  /* same buffer */
    EXPECT(api->cmd_copy_buffer(inst, list, sb, 0, cb, 0, 4), RHIFT_INVALID_ARG);    /* usages */
    RhiftBufferTextureCopy up = btc(tex, 0, 0, 0, 0, 0, cb, 0, 256);
    EXPECT(api->cmd_copy_buffer_to_texture(inst, list, &up), RHIFT_INVALID_ARG); /* 3 x 256 + 16 > 256 */
    RhiftBufferDesc big = { sizeof big, RHIFT_BUFFER_USAGE_COPY_SRC, 1024, RHIFT_MEMORY_UPLOAD, 0 };
    RhiftBuffer bigb = { 0 };
    EXPECT(api->buffer_create(inst, dev, &big, &bigb), RHIFT_OK);
    up.buffer = bigb;
    EXPECT(api->cmd_copy_buffer_to_texture(inst, list, &up), RHIFT_OK);
    up.width = 4; up.height = 4;
    EXPECT(api->cmd_copy_buffer_to_texture(inst, list, &up), RHIFT_OK);
    up.x = 2; up.width = 3;
    EXPECT(api->cmd_copy_buffer_to_texture(inst, list, &up), RHIFT_INVALID_ARG); /* 2 + 3 > 4 */
    up.x = 0; up.width = 4; up.layer_count = 2;
    EXPECT(api->cmd_copy_buffer_to_texture(inst, list, &up), RHIFT_UNSUPPORTED);
    up.layer_count = 0; up.depth = 2;
    EXPECT(api->cmd_copy_buffer_to_texture(inst, list, &up), RHIFT_UNSUPPORTED);
    up.depth = 0; up.offset = 0xFFFFFFFFFFFFFE00ull;
    EXPECT(api->cmd_copy_buffer_to_texture(inst, list, &up), RHIFT_INVALID_ARG); /* offset + footprint wraps */
    up.offset = 512;
    EXPECT(api->cmd_copy_buffer_to_texture(inst, list, &up), RHIFT_INVALID_ARG); /* 512 + 3 x 256 + 16 > 1024 */
    up.offset = 0; up.size = 0;
    EXPECT(api->cmd_copy_buffer_to_texture(inst, list, &up), RHIFT_INVALID_ARG);
    up.size = sizeof up;
    EXPECT(api->cmd_copy_buffer_to_texture(inst, list, NULL), RHIFT_INVALID_ARG);
    EXPECT(api->cmd_copy_texture_to_buffer(inst, list, &up), RHIFT_INVALID_ARG); /* reverse: usages */
    up.texture = target;
    EXPECT(api->cmd_copy_buffer_to_texture(inst, list, &up), RHIFT_INVALID_ARG); /* no COPY_DST */
    up.texture = tex; up.buffer = ub;
    EXPECT(api->cmd_copy_buffer_to_texture(inst, list, &up), RHIFT_INVALID_ARG); /* no COPY_SRC */

    /* Bind rules. */
    uint32_t dyn[2] = { 256, 0 };
    EXPECT(api->cmd_bind_group(inst, list, 0, group, 1, dyn), RHIFT_INVALID_ARG); /* no pipeline */
    RhiftColorAttachment ca;
    memset(&ca, 0, sizeof ca);
    ca.view = rview; ca.load_op = RHIFT_LOAD_OP_CLEAR; ca.store_op = RHIFT_STORE_OP_STORE;
    RhiftRenderingDesc rdesc = { sizeof rdesc, 0, { 0, 0, 64, 64 }, &ca, 1, 0 };
    RhiftBarrier tb = barrier(RHIFT_BARRIER_KIND_TEXTURE, target.v, 0, RHIFT_ACCESS_BIT_COLOR_ATTACHMENT);
    tb.flags = RHIFT_BARRIER_FLAG_DISCARD;
    EXPECT(api->cmd_barrier(inst, list, &tb, 1), RHIFT_OK);
    EXPECT(api->cmd_begin_rendering(inst, list, &rdesc), RHIFT_OK);
    EXPECT(api->cmd_copy_buffer(inst, list, cb, 0, sb, 0, 4), RHIFT_INVALID_ARG); /* inside rendering */
    EXPECT(api->cmd_set_pipeline(inst, list, pipe), RHIFT_OK);
    EXPECT(api->cmd_draw(inst, list, 3, 1, 0, 0), RHIFT_INVALID_ARG);  /* set 0 unbound */
    EXPECT(api->cmd_draw(inst, list, 0, 1, 0, 0), RHIFT_INVALID_ARG);  /* checked before the no-op */
    EXPECT(api->cmd_bind_group(inst, list, 0, group, 0, NULL), RHIFT_INVALID_ARG);  /* count */
    EXPECT(api->cmd_bind_group(inst, list, 0, group, 2, dyn), RHIFT_INVALID_ARG);
    EXPECT(api->cmd_bind_group(inst, list, 0, group, 1, NULL), RHIFT_INVALID_ARG);
    dyn[0] = 128;
    EXPECT(api->cmd_bind_group(inst, list, 0, group, 1, dyn), RHIFT_INVALID_ARG);   /* % 256 */
    dyn[0] = 1024 - 64 + 256;
    EXPECT(api->cmd_bind_group(inst, list, 0, group, 1, dyn), RHIFT_INVALID_ARG);   /* past the end */
    dyn[0] = 768; /* 768 + 64 <= 1024 */
    EXPECT(api->cmd_bind_group(inst, list, 1, group, 1, dyn), RHIFT_INVALID_ARG);   /* set 1 not declared */
    EXPECT(api->cmd_bind_group(inst, list, 2, group, 1, dyn), RHIFT_INVALID_ARG);   /* group of set 0 */
    EXPECT(api->cmd_bind_group(inst, list, 8, group, 1, dyn), RHIFT_INVALID_ARG);
    EXPECT(api->cmd_bind_group(inst, list, 0, group, RHIFT_MAX_DYNAMIC_OFFSETS + 1, dyn), RHIFT_INVALID_ARG);
    RhiftBindGroup forged = { (group.v & ~0xFFFFFFull) | 0xFFFFFFull }; /* index past the table */
    EXPECT(api->cmd_bind_group(inst, list, 0, forged, 1, dyn), RHIFT_STALE_HANDLE);
    EXPECT(api->cmd_bind_group(inst, list, 0, group, 1, dyn), RHIFT_OK);
    EXPECT(api->cmd_draw(inst, list, 3, 1, 0, 0), RHIFT_INVALID_ARG);  /* set 2 (static sampler only) unbound */
    EXPECT(api->cmd_bind_group(inst, list, 2, sgroup, 0, NULL), RHIFT_OK);
    EXPECT(api->cmd_draw(inst, list, 3, 1, 0, 0), RHIFT_OK);
    EXPECT(api->cmd_bind_group(inst, list, 0, stage_group, 1, dyn), RHIFT_INVALID_ARG); /* stages differ: no fit */
    EXPECT(api->cmd_bind_group(inst, list, 0, twin_group, 1, dyn), RHIFT_OK);    /* identical binding list */
    EXPECT(api->cmd_draw(inst, list, 3, 1, 0, 0), RHIFT_OK);
    EXPECT(api->cmd_set_pipeline(inst, list, pipe), RHIFT_OK);                   /* groups stay bound */
    EXPECT(api->cmd_draw(inst, list, 3, 1, 0, 0), RHIFT_OK);
    /* A destroyed resource named by a bound group -> STALE_HANDLE at the draw. */
    EXPECT(api->sampler_destroy(inst, dev, smp), RHIFT_OK);
    EXPECT(api->cmd_draw(inst, list, 3, 1, 0, 0), RHIFT_STALE_HANDLE);
    EXPECT(api->bind_group_destroy(inst, dev, group), RHIFT_OK);
    EXPECT(api->bind_group_destroy(inst, dev, group), RHIFT_STALE_HANDLE);
    EXPECT(api->cmd_bind_group(inst, list, 0, group, 1, dyn), RHIFT_STALE_HANDLE);
    EXPECT(api->cmd_end_rendering(inst, list), RHIFT_OK);
    EXPECT(api->command_list_end(inst, list), RHIFT_OK);

    /* A list reusing the destroyed list's pool entry inherits no bound group. */
    EXPECT(api->command_list_destroy(inst, dev, list), RHIFT_OK);
    RhiftCommandList l2 = { 0 };
    EXPECT(api->command_list_begin(inst, pool, &cd, &l2), RHIFT_OK);
    EXPECT(api->cmd_begin_rendering(inst, l2, &rdesc), RHIFT_OK);
    EXPECT(api->cmd_set_pipeline(inst, l2, pipe), RHIFT_OK);
    EXPECT(api->cmd_draw(inst, l2, 3, 1, 0, 0), RHIFT_INVALID_ARG);
    EXPECT(api->cmd_bind_group(inst, l2, 0, twin_group, 1, dyn), RHIFT_OK);
    EXPECT(api->cmd_bind_group(inst, l2, 2, sgroup, 0, NULL), RHIFT_OK);
    EXPECT(api->cmd_draw(inst, l2, 3, 1, 0, 0), RHIFT_STALE_HANDLE); /* twin_group still names the dead sampler */
    EXPECT(api->cmd_end_rendering(inst, l2), RHIFT_OK);
    EXPECT(api->command_list_end(inst, l2), RHIFT_OK);
    EXPECT(api->command_list_destroy(inst, dev, l2), RHIFT_OK);

    /* 2.4c destroy-epoch: the sampler died before this list began (no release since) and the group naming it is
       bound but never drawn: submit still refuses it (STALE_HANDLE, no epoch skip). */
    RhiftQueue bq = { 0 };
    EXPECT(api->device_queue(inst, dev, RHIFT_QUEUE_GRAPHICS, 0, &bq), RHIFT_OK);
    EXPECT(api->command_list_begin(inst, pool, &cd, &l2), RHIFT_OK);
    EXPECT(api->cmd_begin_rendering(inst, l2, &rdesc), RHIFT_OK);
    EXPECT(api->cmd_set_pipeline(inst, l2, pipe), RHIFT_OK);
    EXPECT(api->cmd_bind_group(inst, l2, 0, twin_group, 1, dyn), RHIFT_OK);
    EXPECT(api->cmd_end_rendering(inst, l2), RHIFT_OK);
    EXPECT(api->command_list_end(inst, l2), RHIFT_OK);
    RhiftSubmitDesc bsub = submit_desc();
    uint64_t bserial = 0;
    bsub.lists = &l2; bsub.list_count = 1;
    EXPECT(api->queue_submit(inst, bq, &bsub, &bserial), RHIFT_STALE_HANDLE);
    EXPECT(api->command_list_destroy(inst, dev, l2), RHIFT_OK);

    EXPECT(api->bind_group_destroy(inst, dev, twin_group), RHIFT_OK);
    EXPECT(api->bind_group_destroy(inst, dev, stage_group), RHIFT_OK);
    EXPECT(api->device_destroy(inst, dev), RHIFT_OK); /* sgroup, layouts, resources freed with it */
    EXPECT(api->instance_destroy(inst), RHIFT_OK);
    EXPECT_TRUE(g_allocs == g_frees);
}

/* The shared-instance scenarios (main's own instance; OS heap outside the sweep). */
static void test_main_instance(void)
{
    RhiftInstanceDesc d = instance_desc();
    RhiftInstance inst = NULL;
    g_allocs = g_frees = 0;
    EXPECT(api->instance_create(&d, &inst), RHIFT_OK);
    if (inst) {
        test_handles(inst);
        test_threads(inst);
        test_thread_reuse(inst);
        test_adapters_caps(inst);
        test_queues(inst);
        EXPECT(api->instance_destroy(inst), RHIFT_OK);
    }
}

static int env_flag(const char *name)
{
#ifdef _WIN32
    char b[8];
    DWORD n = GetEnvironmentVariableA(name, b, sizeof b);
    return n == 1 && b[0] == '1';
#else
    const char *v = getenv(name);
    return v && !strcmp(v, "1");
#endif
}

/* H.2e: every scenario that runs on its own instance, re-run with allocation call n failing for n = 1 .. the clean
   run's total, once failing call n only, once every call from n on (heap stays exhausted). Per run: the injected call happened (same path as the clean run up to it), the first status that
   differs from the clean run is OUT_OF_MEMORY (nothing else may surface an allocator failure; later cascades on the
   handles that were never made are expected), no trap, and allocs == frees after the scenario's instance_destroy.
   RHIFT_TEST_SWEEP_VERBOSE=1 prints each run before it starts (to find a run that traps). */
static int sweep(void)
{
    static const struct { const char *name; void (*fn)(void); } scen[] = {
        { "main_instance", test_main_instance }, { "queue_hold", test_queue_hold },
        { "queue_exhaustion", test_queue_exhaustion }, { "exhaustion", test_exhaustion },
        { "resources", test_resources }, { "pipelines", test_pipelines }, { "commands", test_commands },
        { "pool_desc", test_pool_desc }, { "bind_groups", test_bind_groups }, { "swapchains", test_swapchains },
        { "swapchain_tail", test_swapchain_tail },
    };
    int verbose = env_flag("RHIFT_TEST_SWEEP_VERBOSE"), runs = 0, failed = 0;
    g_sweep = 1;
    for (size_t i = 0; i < sizeof scen / sizeof scen[0]; i++) {
        g_fail_at = 0;
        g_alloc_calls = 0;
        g_dev_line = 0;
        g_allocs = g_frees = 0;
        scen[i].fn();
        long total = g_alloc_calls;
        if (g_dev_line || g_allocs != g_frees || total <= 0) {
            fprintf(stderr, "abi_test sweep FAIL %s clean run: line %d -> %d want %d, allocs %ld frees %ld, %ld calls\n",
                    scen[i].name, g_dev_line, g_dev_got, g_dev_want, g_allocs, g_frees, total);
            failed++;
            continue;
        }
        for (int sticky = 0; sticky < 2; sticky++) {
            int scen_failed = 0, absorbed = 0;
            g_fail_sticky = sticky;
            for (long n = 1; n <= total; n++) {
                if (verbose) fprintf(stderr, "  sweep %s %s n=%ld/%ld\n", scen[i].name, sticky ? "from" : "at", n, total);
                g_dev_line = 0;
                g_alloc_calls = 0;
                g_fail_at = n;
                g_allocs = g_frees = 0;
                scen[i].fn();
                runs++;
                if (!g_dev_line) absorbed++;
                const char *why = g_alloc_calls < n ? "injected call never made (path differs before it)"
                                : g_dev_line && g_dev_calls < n ? "deviation before the injected call"
                                : g_dev_line && g_dev_got != RHIFT_OUT_OF_MEMORY ? "first deviation not OUT_OF_MEMORY"
                                : g_allocs != g_frees ? "allocs != frees (leak / double free)" : NULL;
                if (why) {
                    if (scen_failed++ < 5)
                        fprintf(stderr, "abi_test sweep FAIL %s %s n=%ld: %s: line %d -> %d want %d, allocs %ld frees %ld\n",
                                scen[i].name, sticky ? "from" : "at", n, why, g_dev_line, g_dev_got, g_dev_want, g_allocs,
                                g_frees);
                    failed++;
                }
            }
            printf("  sweep %s (fail %s n): %ld allocation calls, %d failed runs, %d absorbed (no status changed)\n",
                   scen[i].name, sticky ? "from" : "at", total, scen_failed, absorbed);
        }
        g_fail_sticky = 0;
    }
    g_sweep = 0;
    g_fail_at = 0;
    printf("abi_test alloc sweep: %d runs, %d failed\n", runs, failed);
    return failed > 99 ? 99 : failed;
}

int main(void)
{
    test_version_table();
    if (!api) { fprintf(stderr, "abi_test: no table\n"); return 100; }
    if (env_flag("RHIFT_TEST_ALLOC_SWEEP")) return sweep();
    test_instance_desc();
    test_main_instance();
    test_queue_hold();
    test_queue_exhaustion();
    test_exhaustion();
    test_resources();
    test_pipelines();
    test_commands();
    test_pool_desc();
    test_bind_groups();
    test_swapchains();
    test_swapchain_tail();
    printf("abi_test: %d checks, %d failed\n", g_run, g_failed);
    return g_failed > 99 ? 99 : g_failed;
}

/* rhift.h: Rhift C ABI (C11). Hand-written ground truth (M0-OC2); C3 mirror = src/rhift/abi.c3, both sides assert
   the same sizes / offsets (C _Static_assert below, C3 $assert).

   Rules (docs/architecture/m0-foundation.md §Step 0.3):
   - One export: rhift_get_api(version, &table). Every table entry returns RhiftStatus; results via out-params only,
     zeroed before validation.
   - Descs start with `uint32_t size` (= sizeof the struct the host compiled against). Smaller than v1 or above
     RHIFT_MAX_DESC_SIZE -> INVALID_ARG; larger than this library knows -> accepted only if the unknown tail is all
     zero, else UNSUPPORTED (never silently ignore a field the host set). Reserved / unknown flag bits -> UNSUPPORTED.
   - RhiftInstance is the only pointer; its lifetime is a host contract (like FILE*). Every other object is a checked
     64-bit handle in the instance's table: index 24 | generation 24 | type tag 16; 0 is never valid.
     Zero / wrong type -> INVALID_ARG, destroyed or never-issued -> STALE_HANDLE, other device's -> WRONG_DEVICE.
     Never a crash, in every build mode. Handles from another instance are not detected (no global state).
   - Threading: creation / destruction thread-safe. A command list is recorded on the thread that began it;
     recording calls from any other thread -> WRONG_THREAD. */
#ifndef RHIFT_H
#define RHIFT_H

#include <stddef.h>
#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

#if defined(RHIFT_DLL) && defined(_WIN32)
#define RHIFT_IMPORT __declspec(dllimport)
#else
#define RHIFT_IMPORT
#endif

/* Status (int32). Append-only: numbers never change or get reused. */
typedef int32_t RhiftStatus;
#define RHIFT_OK 0
#define RHIFT_INVALID_ARG 1
#define RHIFT_STALE_HANDLE 2
#define RHIFT_WRONG_DEVICE 3
#define RHIFT_WRONG_THREAD 4
#define RHIFT_OUT_OF_MEMORY 5
#define RHIFT_UNSUPPORTED 6
#define RHIFT_LOST 7
#define RHIFT_OUT_OF_DATE 8
#define RHIFT_NOT_READY 9
#define RHIFT_TIMEOUT 10
#define RHIFT_INTERNAL 11

/* Table versions. A major change = a new table (RhiftApiV2); a table only grows at its end (check `size`). */
#define RHIFT_API_VERSION_1 1u

#define RHIFT_MAX_DESC_SIZE 4096u

/* Handles. */
typedef struct RhiftInstanceT *RhiftInstance;
typedef struct RhiftDevice { uint64_t v; } RhiftDevice;
typedef struct RhiftBuffer { uint64_t v; } RhiftBuffer;
typedef struct RhiftCommandList { uint64_t v; } RhiftCommandList;

/* Backends. */
#define RHIFT_BACKEND_NONE 1u /* no GPU: objects + checks only (tests, fuzzing) */

/* Host allocator: both callbacks or neither (neither = OS heap). alloc must honour `alignment` (power of two,
   <= 4096) or return NULL. */
typedef void *(*RhiftAllocFn)(void *user, size_t size, size_t alignment);
typedef void (*RhiftFreeFn)(void *user, void *ptr);

typedef struct RhiftInstanceDesc {
    uint32_t size;
    uint32_t flags;       /* reserved: 0 */
    uint32_t backend;     /* RHIFT_BACKEND_* */
    uint32_t max_objects; /* handle table capacity; 0 = 4096, max 1048576 */
    RhiftAllocFn alloc_fn;
    RhiftFreeFn free_fn;
    void *alloc_user;
} RhiftInstanceDesc;

typedef struct RhiftDeviceDesc {
    uint32_t size;
    uint32_t flags;           /* reserved: 0 */
    uint64_t features;        /* feature-tier mask; NONE backend supports none (nonzero -> UNSUPPORTED) */
    uint32_t frames_in_flight; /* 0 = 2, else 1..8 */
    uint32_t reserved0;       /* 0 */
} RhiftDeviceDesc;

#define RHIFT_BUFFER_USAGE_VERTEX 0x01u
#define RHIFT_BUFFER_USAGE_INDEX 0x02u
#define RHIFT_BUFFER_USAGE_UNIFORM 0x04u
#define RHIFT_BUFFER_USAGE_STORAGE 0x08u
#define RHIFT_BUFFER_USAGE_INDIRECT 0x10u
#define RHIFT_BUFFER_USAGE_COPY_SRC 0x20u
#define RHIFT_BUFFER_USAGE_COPY_DST 0x40u
#define RHIFT_MAX_BUFFER_SIZE (1ull << 40)

typedef struct RhiftBufferDesc {
    uint32_t size;
    uint32_t usage;     /* RHIFT_BUFFER_USAGE_*, nonzero */
    uint64_t byte_size; /* 1 .. RHIFT_MAX_BUFFER_SIZE */
} RhiftBufferDesc;

typedef struct RhiftCommandListDesc {
    uint32_t size;
    uint32_t flags; /* reserved: 0 */
} RhiftCommandListDesc;

typedef struct RhiftApiV1 {
    uint32_t size;    /* sizeof the table this library ships (>= the host's sizeof(RhiftApiV1)) */
    uint32_t version; /* RHIFT_API_VERSION_1 */
    RhiftStatus (*status_name)(RhiftStatus status, const char **out_name); /* unknown -> INVALID_ARG, "?" */
    RhiftStatus (*instance_create)(const RhiftInstanceDesc *desc, RhiftInstance *out);
    RhiftStatus (*instance_destroy)(RhiftInstance instance); /* destroys every object it still holds */
    RhiftStatus (*device_create)(RhiftInstance instance, const RhiftDeviceDesc *desc, RhiftDevice *out);
    RhiftStatus (*device_destroy)(RhiftInstance instance, RhiftDevice device); /* + its buffers / lists */
    RhiftStatus (*buffer_create)(RhiftInstance instance, RhiftDevice device, const RhiftBufferDesc *desc,
                                 RhiftBuffer *out);
    RhiftStatus (*buffer_destroy)(RhiftInstance instance, RhiftDevice device, RhiftBuffer buffer);
    RhiftStatus (*buffer_byte_size)(RhiftInstance instance, RhiftDevice device, RhiftBuffer buffer, uint64_t *out);
    /* Begins recording on the calling thread. */
    RhiftStatus (*command_list_begin)(RhiftInstance instance, RhiftDevice device, const RhiftCommandListDesc *desc,
                                      RhiftCommandList *out);
    /* Recording call: owning thread only; after end -> INVALID_ARG. */
    RhiftStatus (*command_list_end)(RhiftInstance instance, RhiftCommandList list);
    RhiftStatus (*command_list_destroy)(RhiftInstance instance, RhiftDevice device, RhiftCommandList list);
} RhiftApiV1;

/* `*out` = the table for `version` (static, lives as long as the library), or NULL + UNSUPPORTED for a version
   this library does not ship. NULL out -> INVALID_ARG. Any thread. */
RHIFT_IMPORT RhiftStatus rhift_get_api(uint32_t version, const RhiftApiV1 **out);

/* Layout pins (64-bit targets); src/rhift/abi.c3 asserts the same numbers. */
#if UINTPTR_MAX == 0xFFFFFFFFFFFFFFFFu
_Static_assert(sizeof(RhiftDevice) == 8 && sizeof(RhiftBuffer) == 8 && sizeof(RhiftCommandList) == 8, "handle size");
_Static_assert(sizeof(RhiftInstanceDesc) == 40, "RhiftInstanceDesc size");
_Static_assert(offsetof(RhiftInstanceDesc, max_objects) == 12, "RhiftInstanceDesc.max_objects");
_Static_assert(offsetof(RhiftInstanceDesc, alloc_fn) == 16, "RhiftInstanceDesc.alloc_fn");
_Static_assert(offsetof(RhiftInstanceDesc, free_fn) == 24, "RhiftInstanceDesc.free_fn");
_Static_assert(offsetof(RhiftInstanceDesc, alloc_user) == 32, "RhiftInstanceDesc.alloc_user");
_Static_assert(sizeof(RhiftDeviceDesc) == 24, "RhiftDeviceDesc size");
_Static_assert(offsetof(RhiftDeviceDesc, features) == 8, "RhiftDeviceDesc.features");
_Static_assert(offsetof(RhiftDeviceDesc, frames_in_flight) == 16, "RhiftDeviceDesc.frames_in_flight");
_Static_assert(offsetof(RhiftDeviceDesc, reserved0) == 20, "RhiftDeviceDesc.reserved0");
_Static_assert(sizeof(RhiftBufferDesc) == 16, "RhiftBufferDesc size");
_Static_assert(offsetof(RhiftBufferDesc, byte_size) == 8, "RhiftBufferDesc.byte_size");
_Static_assert(sizeof(RhiftCommandListDesc) == 8, "RhiftCommandListDesc size");
_Static_assert(offsetof(RhiftApiV1, status_name) == 8, "RhiftApiV1.status_name");
_Static_assert(offsetof(RhiftApiV1, command_list_destroy) == 8 + 10 * 8, "RhiftApiV1.command_list_destroy");
_Static_assert(sizeof(RhiftApiV1) == 8 + 11 * 8, "RhiftApiV1 size");
#endif

#ifdef __cplusplus
}
#endif
#endif /* RHIFT_H */

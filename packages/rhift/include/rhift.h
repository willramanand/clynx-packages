/* rhift.h: Rhift C ABI (C11). Hand-written ground truth (M0-OC2); C3 mirror = src/rhift/abi.c3. tools/bindings/abi.py
   parses this header and generates the layout pins at the end, the C3 consts + mirror checks
   (src/rhift/abi_layout.c3) and tests/c/layout_abi.c.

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

/* Layout pins below compile as C11 and C++ (Vortex). */
#ifdef __cplusplus
#define RHIFT_STATIC_ASSERT(c, m) static_assert(c, m)
#define RHIFT_ALIGNOF(T) alignof(T)
#else
#define RHIFT_STATIC_ASSERT(c, m) _Static_assert(c, m)
#define RHIFT_ALIGNOF(T) _Alignof(T)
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

/* BEGIN GENERATED layout pins (tools/bindings/abi.py; do not edit): 64-bit targets. */
#if UINTPTR_MAX == 0xFFFFFFFFFFFFFFFFu
RHIFT_STATIC_ASSERT(sizeof(RhiftDevice) == 8 && RHIFT_ALIGNOF(RhiftDevice) == 8, "RhiftDevice layout");
RHIFT_STATIC_ASSERT(offsetof(RhiftDevice, v) == 0 && sizeof(((RhiftDevice *)0)->v) == 8, "RhiftDevice.v");
RHIFT_STATIC_ASSERT(sizeof(RhiftBuffer) == 8 && RHIFT_ALIGNOF(RhiftBuffer) == 8, "RhiftBuffer layout");
RHIFT_STATIC_ASSERT(offsetof(RhiftBuffer, v) == 0 && sizeof(((RhiftBuffer *)0)->v) == 8, "RhiftBuffer.v");
RHIFT_STATIC_ASSERT(sizeof(RhiftCommandList) == 8 && RHIFT_ALIGNOF(RhiftCommandList) == 8, "RhiftCommandList layout");
RHIFT_STATIC_ASSERT(offsetof(RhiftCommandList, v) == 0 && sizeof(((RhiftCommandList *)0)->v) == 8, "RhiftCommandList.v");
RHIFT_STATIC_ASSERT(sizeof(RhiftInstanceDesc) == 40 && RHIFT_ALIGNOF(RhiftInstanceDesc) == 8, "RhiftInstanceDesc layout");
RHIFT_STATIC_ASSERT(offsetof(RhiftInstanceDesc, size) == 0 && sizeof(((RhiftInstanceDesc *)0)->size) == 4, "RhiftInstanceDesc.size");
RHIFT_STATIC_ASSERT(offsetof(RhiftInstanceDesc, flags) == 4 && sizeof(((RhiftInstanceDesc *)0)->flags) == 4, "RhiftInstanceDesc.flags");
RHIFT_STATIC_ASSERT(offsetof(RhiftInstanceDesc, backend) == 8 && sizeof(((RhiftInstanceDesc *)0)->backend) == 4, "RhiftInstanceDesc.backend");
RHIFT_STATIC_ASSERT(offsetof(RhiftInstanceDesc, max_objects) == 12 && sizeof(((RhiftInstanceDesc *)0)->max_objects) == 4, "RhiftInstanceDesc.max_objects");
RHIFT_STATIC_ASSERT(offsetof(RhiftInstanceDesc, alloc_fn) == 16 && sizeof(((RhiftInstanceDesc *)0)->alloc_fn) == 8, "RhiftInstanceDesc.alloc_fn");
RHIFT_STATIC_ASSERT(offsetof(RhiftInstanceDesc, free_fn) == 24 && sizeof(((RhiftInstanceDesc *)0)->free_fn) == 8, "RhiftInstanceDesc.free_fn");
RHIFT_STATIC_ASSERT(offsetof(RhiftInstanceDesc, alloc_user) == 32 && sizeof(((RhiftInstanceDesc *)0)->alloc_user) == 8, "RhiftInstanceDesc.alloc_user");
RHIFT_STATIC_ASSERT(sizeof(RhiftDeviceDesc) == 24 && RHIFT_ALIGNOF(RhiftDeviceDesc) == 8, "RhiftDeviceDesc layout");
RHIFT_STATIC_ASSERT(offsetof(RhiftDeviceDesc, size) == 0 && sizeof(((RhiftDeviceDesc *)0)->size) == 4, "RhiftDeviceDesc.size");
RHIFT_STATIC_ASSERT(offsetof(RhiftDeviceDesc, flags) == 4 && sizeof(((RhiftDeviceDesc *)0)->flags) == 4, "RhiftDeviceDesc.flags");
RHIFT_STATIC_ASSERT(offsetof(RhiftDeviceDesc, features) == 8 && sizeof(((RhiftDeviceDesc *)0)->features) == 8, "RhiftDeviceDesc.features");
RHIFT_STATIC_ASSERT(offsetof(RhiftDeviceDesc, frames_in_flight) == 16 && sizeof(((RhiftDeviceDesc *)0)->frames_in_flight) == 4, "RhiftDeviceDesc.frames_in_flight");
RHIFT_STATIC_ASSERT(offsetof(RhiftDeviceDesc, reserved0) == 20 && sizeof(((RhiftDeviceDesc *)0)->reserved0) == 4, "RhiftDeviceDesc.reserved0");
RHIFT_STATIC_ASSERT(sizeof(RhiftBufferDesc) == 16 && RHIFT_ALIGNOF(RhiftBufferDesc) == 8, "RhiftBufferDesc layout");
RHIFT_STATIC_ASSERT(offsetof(RhiftBufferDesc, size) == 0 && sizeof(((RhiftBufferDesc *)0)->size) == 4, "RhiftBufferDesc.size");
RHIFT_STATIC_ASSERT(offsetof(RhiftBufferDesc, usage) == 4 && sizeof(((RhiftBufferDesc *)0)->usage) == 4, "RhiftBufferDesc.usage");
RHIFT_STATIC_ASSERT(offsetof(RhiftBufferDesc, byte_size) == 8 && sizeof(((RhiftBufferDesc *)0)->byte_size) == 8, "RhiftBufferDesc.byte_size");
RHIFT_STATIC_ASSERT(sizeof(RhiftCommandListDesc) == 8 && RHIFT_ALIGNOF(RhiftCommandListDesc) == 4, "RhiftCommandListDesc layout");
RHIFT_STATIC_ASSERT(offsetof(RhiftCommandListDesc, size) == 0 && sizeof(((RhiftCommandListDesc *)0)->size) == 4, "RhiftCommandListDesc.size");
RHIFT_STATIC_ASSERT(offsetof(RhiftCommandListDesc, flags) == 4 && sizeof(((RhiftCommandListDesc *)0)->flags) == 4, "RhiftCommandListDesc.flags");
RHIFT_STATIC_ASSERT(sizeof(RhiftApiV1) == 96 && RHIFT_ALIGNOF(RhiftApiV1) == 8, "RhiftApiV1 layout");
RHIFT_STATIC_ASSERT(offsetof(RhiftApiV1, size) == 0 && sizeof(((RhiftApiV1 *)0)->size) == 4, "RhiftApiV1.size");
RHIFT_STATIC_ASSERT(offsetof(RhiftApiV1, version) == 4 && sizeof(((RhiftApiV1 *)0)->version) == 4, "RhiftApiV1.version");
RHIFT_STATIC_ASSERT(offsetof(RhiftApiV1, status_name) == 8 && sizeof(((RhiftApiV1 *)0)->status_name) == 8, "RhiftApiV1.status_name");
RHIFT_STATIC_ASSERT(offsetof(RhiftApiV1, instance_create) == 16 && sizeof(((RhiftApiV1 *)0)->instance_create) == 8, "RhiftApiV1.instance_create");
RHIFT_STATIC_ASSERT(offsetof(RhiftApiV1, instance_destroy) == 24 && sizeof(((RhiftApiV1 *)0)->instance_destroy) == 8, "RhiftApiV1.instance_destroy");
RHIFT_STATIC_ASSERT(offsetof(RhiftApiV1, device_create) == 32 && sizeof(((RhiftApiV1 *)0)->device_create) == 8, "RhiftApiV1.device_create");
RHIFT_STATIC_ASSERT(offsetof(RhiftApiV1, device_destroy) == 40 && sizeof(((RhiftApiV1 *)0)->device_destroy) == 8, "RhiftApiV1.device_destroy");
RHIFT_STATIC_ASSERT(offsetof(RhiftApiV1, buffer_create) == 48 && sizeof(((RhiftApiV1 *)0)->buffer_create) == 8, "RhiftApiV1.buffer_create");
RHIFT_STATIC_ASSERT(offsetof(RhiftApiV1, buffer_destroy) == 56 && sizeof(((RhiftApiV1 *)0)->buffer_destroy) == 8, "RhiftApiV1.buffer_destroy");
RHIFT_STATIC_ASSERT(offsetof(RhiftApiV1, buffer_byte_size) == 64 && sizeof(((RhiftApiV1 *)0)->buffer_byte_size) == 8, "RhiftApiV1.buffer_byte_size");
RHIFT_STATIC_ASSERT(offsetof(RhiftApiV1, command_list_begin) == 72 && sizeof(((RhiftApiV1 *)0)->command_list_begin) == 8, "RhiftApiV1.command_list_begin");
RHIFT_STATIC_ASSERT(offsetof(RhiftApiV1, command_list_end) == 80 && sizeof(((RhiftApiV1 *)0)->command_list_end) == 8, "RhiftApiV1.command_list_end");
RHIFT_STATIC_ASSERT(offsetof(RhiftApiV1, command_list_destroy) == 88 && sizeof(((RhiftApiV1 *)0)->command_list_destroy) == 8, "RhiftApiV1.command_list_destroy");
#endif
/* END GENERATED layout pins */

#ifdef __cplusplus
}
#endif
#endif /* RHIFT_H */

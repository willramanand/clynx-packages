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
     recording calls from any other thread -> WRONG_THREAD.
   - Sized out structs (RhiftAdapterInfo, RhiftDeviceCaps): the host sets `size` (>= 4, <= RHIFT_MAX_DESC_SIZE, else
     INVALID_ARG); the library writes min(size, known) bytes, zero-fills the rest and leaves `size` as the host set it.
   - Pre-freeze growth (until end of M2): v1 descs gain tail fields in place; the M0 size stays the accepted minimum
     (InstanceDesc 40, DeviceDesc 24), new fields read as 0 from an older host. */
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
typedef struct RhiftQueue { uint64_t v; } RhiftQueue;
typedef struct RhiftFence { uint64_t v; } RhiftFence;           /* no entry creates one yet (fences land in F) */
typedef struct RhiftSwapchain { uint64_t v; } RhiftSwapchain;   /* no entry creates one yet (presentation: 1.10) */

/* Backends. */
#define RHIFT_BACKEND_NONE 1u   /* no GPU: objects + checks only (tests, fuzzing); one virtual adapter */
#define RHIFT_BACKEND_D3D12 2u  /* Windows only (UNSUPPORTED elsewhere) */
#define RHIFT_BACKEND_VULKAN 3u /* Vulkan 1.3+ (loader at instance_create; UNSUPPORTED without one) */

/* Instance flags. DEBUG: validation layer + its messages through log_fn (D3D12: process-global, enabled before the
   first device; UNSUPPORTED when the layer is not installed). GPU_VALIDATION / GPU_CRASH_INFO: UNSUPPORTED (later).
   TEST_HOOKS: test-only hooks (none yet; accepted). */
#define RHIFT_INSTANCE_FLAG_DEBUG 0x1u
#define RHIFT_INSTANCE_FLAG_GPU_VALIDATION 0x2u
#define RHIFT_INSTANCE_FLAG_GPU_CRASH_INFO 0x4u
#define RHIFT_INSTANCE_FLAG_TEST_HOOKS 0x8u

/* Log levels (log_fn). */
#define RHIFT_LOG_ERROR 1u
#define RHIFT_LOG_WARNING 2u
#define RHIFT_LOG_INFO 3u
#define RHIFT_MAX_LOG_BYTES 512u /* one line incl. its NUL; longer messages are truncated */

/* Host allocator: both callbacks or neither (neither = OS heap). alloc must honour `alignment` (power of two,
   <= 4096) or return NULL. */
typedef void *(*RhiftAllocFn)(void *user, size_t size, size_t alignment);
typedef void (*RhiftFreeFn)(void *user, void *ptr);
/* Diagnostics sink: one line per call, `msg` NUL-terminated UTF-8, `len` bytes without the NUL (< RHIFT_MAX_LOG_BYTES).
   Called from any thread that calls into Rhift (D3D12 debug messages: also from the runtime's callback thread), so it
   must be thread-safe; it must not call back into Rhift. Lines name Rhift / API objects only, never host data. */
typedef void (*RhiftLogFn)(void *user, uint32_t level, const char *msg, size_t len);

typedef struct RhiftInstanceDesc {
    uint32_t size;
    uint32_t flags;       /* RHIFT_INSTANCE_FLAG_* */
    uint32_t backend;     /* RHIFT_BACKEND_* */
    uint32_t max_objects; /* handle table capacity; 0 = 4096, max 1048576 */
    RhiftAllocFn alloc_fn;
    RhiftFreeFn free_fn;
    void *alloc_user;
    RhiftLogFn log_fn;    /* NULL = no diagnostics */
    void *log_user;       /* passed to log_fn; must be NULL without log_fn */
} RhiftInstanceDesc;

/* Adapters: a snapshot taken at instance_create (index = position; best first: high-performance hardware, then
   software rasterizers: D3D12 WARP exactly once; Vulkan 0..n CPU devices). `type` = kind only; whether the adapter
   can open a T0 device is RHIFT_ADAPTER_FLAG_T0 (hosts pick by flag, then type). */
#define RHIFT_ADAPTER_TYPE_UNKNOWN 0u
#define RHIFT_ADAPTER_TYPE_SOFTWARE 1u
#define RHIFT_ADAPTER_TYPE_INTEGRATED 2u
#define RHIFT_ADAPTER_TYPE_DISCRETE 3u
#define RHIFT_ADAPTER_NAME_BYTES 128u
#define RHIFT_ADAPTER_FLAG_T0 0x1u /* T0 requirements met at snapshot: device_create (mode OWN) expected to succeed */
/* T0 caps floor: device_create returns UNSUPPORTED on an adapter below it (every backend). */
#define RHIFT_T0_MIN_TEXTURE_2D 16384u      /* RhiftDeviceCaps.max_texture_2d */
#define RHIFT_T0_MIN_COLOR_ATTACHMENTS 8u   /* RhiftDeviceCaps.max_color_attachments */

typedef struct RhiftAdapterInfo {
    uint32_t size;           /* host: sizeof(RhiftAdapterInfo) */
    uint32_t type;           /* RHIFT_ADAPTER_TYPE_* */
    uint32_t vendor_id;      /* PCI vendor id, or a Khronos vendor id > 0xFFFF (Vulkan, e.g. Mesa 0x10005); 0 = none */
    uint32_t device_id;      /* PCI device (0 = none) */
    uint64_t driver_version; /* backend-specific packing; 0 = unknown */
    uint64_t vram_bytes;     /* device-local bytes (Vulkan UMA / CPU: shared system RAM; D3D12: dedicated, WARP 0) */
    uint8_t luid[8];         /* OS adapter LUID (D3D12 LUID / VkPhysicalDeviceIDProperties::deviceLUID) */
    uint32_t luid_valid;     /* 1 = luid set */
    uint32_t flags;          /* RHIFT_ADAPTER_FLAG_* */
    char name[128];          /* UTF-8, NUL-terminated (RHIFT_ADAPTER_NAME_BYTES) */
    uint8_t uuid[16];        /* Vulkan VkPhysicalDeviceIDProperties::deviceUUID (stable without a LUID); D3D12: 0 */
    uint32_t uuid_valid;     /* 1 = uuid set */
    uint32_t reserved1;      /* 0 */
} RhiftAdapterInfo;

typedef struct RhiftDeviceDesc {
    uint32_t size;
    uint32_t flags;           /* reserved: 0 */
    uint64_t features;        /* feature-tier mask; NONE backend supports none (nonzero -> UNSUPPORTED) */
    uint32_t frames_in_flight; /* 0 = 2, else 1..8 */
    uint32_t reserved0;       /* 0 */
    uint32_t adapter_index;   /* index into the instance's adapter snapshot (adapter_count); 0 = first */
    uint32_t mode;            /* RHIFT_DEVICE_MODE_* */
} RhiftDeviceDesc;

#define RHIFT_DEVICE_MODE_OWN 0u   /* Rhift creates + owns the native device */
#define RHIFT_DEVICE_MODE_ADOPT 1u /* host-provided native device: UNSUPPORTED (later) */

/* Device limits (T0 subset; grows at its end). */
typedef struct RhiftDeviceCaps {
    uint32_t size;                  /* host: sizeof(RhiftDeviceCaps) */
    uint32_t max_texture_2d;        /* max width / height */
    uint32_t max_push_bytes;        /* push-constant block */
    uint32_t uniform_offset_align;  /* uniform buffer binding offset */
    uint32_t copy_row_pitch_align;  /* buffer <-> texture copy row pitch; valid when ALSO a multiple of the format's
                                       texel block size (Vulkan: no fixed rule, reports the optimal hint) */
    uint32_t copy_offset_align;     /* buffer <-> texture copy buffer offset; same texel-block rule */
    uint32_t max_color_attachments;
    uint32_t reserved0;             /* 0 */
} RhiftDeviceCaps;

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

/* Queues + submission serials (M1 1.2). A queue is a device-owned singleton per (type, index): device_queue returns
   the same handle on every call and it dies with its device. T0: GRAPHICS 0 only, every other pair -> UNSUPPORTED
   (an unknown type -> INVALID_ARG). Each queue_submit gets the next serial of ITS queue (1, 2, ...): a monotonic
   timeline that completes in order. queue_wait / queue_serial_completed take the owning device too: a queue of
   another device -> WRONG_DEVICE. */
#define RHIFT_QUEUE_GRAPHICS 0u
#define RHIFT_QUEUE_COMPUTE 1u
#define RHIFT_QUEUE_COPY 2u
#define RHIFT_TIMEOUT_INFINITE 0xFFFFFFFFFFFFFFFFull /* queue_wait timeout_ns: no deadline */

/* Fence wait / signal element (cross-queue sync lands in F; waits / signals must be empty until then). */
typedef struct RhiftFenceOp {
    RhiftFence fence;
    uint64_t value;
    uint64_t reserved0; /* 0 */
} RhiftFenceOp;

/* Counts bound what a host can make the library read: lists <= RHIFT_MAX_SUBMIT_LISTS, waits / signals <=
   RHIFT_MAX_SUBMIT_FENCE_OPS, swapchains <= RHIFT_MAX_SUBMIT_SWAPCHAINS, else INVALID_ARG; a nonzero count with a
   NULL array -> INVALID_ARG. Non-empty lists / waits / signals / swapchains -> UNSUPPORTED until their steps land
   (command lists: 1.8, swapchains: 1.10, fences: F). An empty submit is valid: it only advances the serial.
   TEST_HOLD (needs RHIFT_INSTANCE_FLAG_TEST_HOOKS, else UNSUPPORTED): the submission stays pending until the next
   submit on the queue without TEST_HOLD (or device_wait_idle / device_destroy) lets it complete. */
#define RHIFT_SUBMIT_FLAG_TEST_HOLD 0x1u
#define RHIFT_MAX_SUBMIT_LISTS 256u
#define RHIFT_MAX_SUBMIT_FENCE_OPS 64u
#define RHIFT_MAX_SUBMIT_SWAPCHAINS 16u

typedef struct RhiftSubmitDesc {
    uint32_t size;
    uint32_t flags; /* RHIFT_SUBMIT_FLAG_* */
    const RhiftCommandList *lists;
    const RhiftFenceOp *waits;
    const RhiftFenceOp *signals;
    const RhiftSwapchain *swapchains;
    uint32_t list_count;
    uint32_t wait_count;
    uint32_t signal_count;
    uint32_t swapchain_count;
} RhiftSubmitDesc;

typedef struct RhiftApiV1 {
    uint32_t size;    /* sizeof the table this library ships (>= the host's sizeof(RhiftApiV1)) */
    uint32_t version; /* RHIFT_API_VERSION_1 */
    RhiftStatus (*status_name)(RhiftStatus status, const char **out_name); /* unknown -> INVALID_ARG, "?" */
    RhiftStatus (*instance_create)(const RhiftInstanceDesc *desc, RhiftInstance *out);
    RhiftStatus (*instance_destroy)(RhiftInstance instance); /* destroys every object it still holds */
    RhiftStatus (*device_create)(RhiftInstance instance, const RhiftDeviceDesc *desc, RhiftDevice *out);
    RhiftStatus (*device_destroy)(RhiftInstance instance, RhiftDevice device); /* + its buffers / lists / queues; first waits (bounded) for its submitted work */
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
    /* M1 */
    RhiftStatus (*adapter_count)(RhiftInstance instance, uint32_t *out);
    /* index >= adapter_count -> INVALID_ARG. */
    RhiftStatus (*adapter_info)(RhiftInstance instance, uint32_t index, RhiftAdapterInfo *out);
    RhiftStatus (*device_caps)(RhiftInstance instance, RhiftDevice device, RhiftDeviceCaps *out);
    /* M1 1.2. type RHIFT_QUEUE_*; the same (type, index) returns the same handle. */
    RhiftStatus (*device_queue)(RhiftInstance instance, RhiftDevice device, uint32_t type, uint32_t index,
                                RhiftQueue *out);
    /* `*out_serial` = this submission's serial (0 on failure). Records nothing yet: see RhiftSubmitDesc. */
    RhiftStatus (*queue_submit)(RhiftInstance instance, RhiftQueue queue, const RhiftSubmitDesc *desc,
                                uint64_t *out_serial);
    /* Highest serial completed on the queue (0 = none); LOST once the device is removed (`*out` 0). */
    RhiftStatus (*queue_serial_completed)(RhiftInstance instance, RhiftDevice device, RhiftQueue queue,
                                          uint64_t *out);
    /* OK once `serial` completed; TIMEOUT after timeout_ns (0 = poll; RHIFT_TIMEOUT_INFINITE = no deadline); serial 0
       or past the last submitted -> INVALID_ARG; LOST on a removed device. */
    RhiftStatus (*queue_wait)(RhiftInstance instance, RhiftDevice device, RhiftQueue queue, uint64_t serial,
                              uint64_t timeout_ns);
    /* Blocks until everything submitted on every queue of the device completed (or LOST). */
    RhiftStatus (*device_wait_idle)(RhiftInstance instance, RhiftDevice device);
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
RHIFT_STATIC_ASSERT(sizeof(RhiftQueue) == 8 && RHIFT_ALIGNOF(RhiftQueue) == 8, "RhiftQueue layout");
RHIFT_STATIC_ASSERT(offsetof(RhiftQueue, v) == 0 && sizeof(((RhiftQueue *)0)->v) == 8, "RhiftQueue.v");
RHIFT_STATIC_ASSERT(sizeof(RhiftFence) == 8 && RHIFT_ALIGNOF(RhiftFence) == 8, "RhiftFence layout");
RHIFT_STATIC_ASSERT(offsetof(RhiftFence, v) == 0 && sizeof(((RhiftFence *)0)->v) == 8, "RhiftFence.v");
RHIFT_STATIC_ASSERT(sizeof(RhiftSwapchain) == 8 && RHIFT_ALIGNOF(RhiftSwapchain) == 8, "RhiftSwapchain layout");
RHIFT_STATIC_ASSERT(offsetof(RhiftSwapchain, v) == 0 && sizeof(((RhiftSwapchain *)0)->v) == 8, "RhiftSwapchain.v");
RHIFT_STATIC_ASSERT(sizeof(RhiftInstanceDesc) == 56 && RHIFT_ALIGNOF(RhiftInstanceDesc) == 8, "RhiftInstanceDesc layout");
RHIFT_STATIC_ASSERT(offsetof(RhiftInstanceDesc, size) == 0 && sizeof(((RhiftInstanceDesc *)0)->size) == 4, "RhiftInstanceDesc.size");
RHIFT_STATIC_ASSERT(offsetof(RhiftInstanceDesc, flags) == 4 && sizeof(((RhiftInstanceDesc *)0)->flags) == 4, "RhiftInstanceDesc.flags");
RHIFT_STATIC_ASSERT(offsetof(RhiftInstanceDesc, backend) == 8 && sizeof(((RhiftInstanceDesc *)0)->backend) == 4, "RhiftInstanceDesc.backend");
RHIFT_STATIC_ASSERT(offsetof(RhiftInstanceDesc, max_objects) == 12 && sizeof(((RhiftInstanceDesc *)0)->max_objects) == 4, "RhiftInstanceDesc.max_objects");
RHIFT_STATIC_ASSERT(offsetof(RhiftInstanceDesc, alloc_fn) == 16 && sizeof(((RhiftInstanceDesc *)0)->alloc_fn) == 8, "RhiftInstanceDesc.alloc_fn");
RHIFT_STATIC_ASSERT(offsetof(RhiftInstanceDesc, free_fn) == 24 && sizeof(((RhiftInstanceDesc *)0)->free_fn) == 8, "RhiftInstanceDesc.free_fn");
RHIFT_STATIC_ASSERT(offsetof(RhiftInstanceDesc, alloc_user) == 32 && sizeof(((RhiftInstanceDesc *)0)->alloc_user) == 8, "RhiftInstanceDesc.alloc_user");
RHIFT_STATIC_ASSERT(offsetof(RhiftInstanceDesc, log_fn) == 40 && sizeof(((RhiftInstanceDesc *)0)->log_fn) == 8, "RhiftInstanceDesc.log_fn");
RHIFT_STATIC_ASSERT(offsetof(RhiftInstanceDesc, log_user) == 48 && sizeof(((RhiftInstanceDesc *)0)->log_user) == 8, "RhiftInstanceDesc.log_user");
RHIFT_STATIC_ASSERT(sizeof(RhiftAdapterInfo) == 200 && RHIFT_ALIGNOF(RhiftAdapterInfo) == 8, "RhiftAdapterInfo layout");
RHIFT_STATIC_ASSERT(offsetof(RhiftAdapterInfo, size) == 0 && sizeof(((RhiftAdapterInfo *)0)->size) == 4, "RhiftAdapterInfo.size");
RHIFT_STATIC_ASSERT(offsetof(RhiftAdapterInfo, type) == 4 && sizeof(((RhiftAdapterInfo *)0)->type) == 4, "RhiftAdapterInfo.type");
RHIFT_STATIC_ASSERT(offsetof(RhiftAdapterInfo, vendor_id) == 8 && sizeof(((RhiftAdapterInfo *)0)->vendor_id) == 4, "RhiftAdapterInfo.vendor_id");
RHIFT_STATIC_ASSERT(offsetof(RhiftAdapterInfo, device_id) == 12 && sizeof(((RhiftAdapterInfo *)0)->device_id) == 4, "RhiftAdapterInfo.device_id");
RHIFT_STATIC_ASSERT(offsetof(RhiftAdapterInfo, driver_version) == 16 && sizeof(((RhiftAdapterInfo *)0)->driver_version) == 8, "RhiftAdapterInfo.driver_version");
RHIFT_STATIC_ASSERT(offsetof(RhiftAdapterInfo, vram_bytes) == 24 && sizeof(((RhiftAdapterInfo *)0)->vram_bytes) == 8, "RhiftAdapterInfo.vram_bytes");
RHIFT_STATIC_ASSERT(offsetof(RhiftAdapterInfo, luid) == 32 && sizeof(((RhiftAdapterInfo *)0)->luid) == 8, "RhiftAdapterInfo.luid");
RHIFT_STATIC_ASSERT(offsetof(RhiftAdapterInfo, luid_valid) == 40 && sizeof(((RhiftAdapterInfo *)0)->luid_valid) == 4, "RhiftAdapterInfo.luid_valid");
RHIFT_STATIC_ASSERT(offsetof(RhiftAdapterInfo, flags) == 44 && sizeof(((RhiftAdapterInfo *)0)->flags) == 4, "RhiftAdapterInfo.flags");
RHIFT_STATIC_ASSERT(offsetof(RhiftAdapterInfo, name) == 48 && sizeof(((RhiftAdapterInfo *)0)->name) == 128, "RhiftAdapterInfo.name");
RHIFT_STATIC_ASSERT(offsetof(RhiftAdapterInfo, uuid) == 176 && sizeof(((RhiftAdapterInfo *)0)->uuid) == 16, "RhiftAdapterInfo.uuid");
RHIFT_STATIC_ASSERT(offsetof(RhiftAdapterInfo, uuid_valid) == 192 && sizeof(((RhiftAdapterInfo *)0)->uuid_valid) == 4, "RhiftAdapterInfo.uuid_valid");
RHIFT_STATIC_ASSERT(offsetof(RhiftAdapterInfo, reserved1) == 196 && sizeof(((RhiftAdapterInfo *)0)->reserved1) == 4, "RhiftAdapterInfo.reserved1");
RHIFT_STATIC_ASSERT(sizeof(RhiftDeviceDesc) == 32 && RHIFT_ALIGNOF(RhiftDeviceDesc) == 8, "RhiftDeviceDesc layout");
RHIFT_STATIC_ASSERT(offsetof(RhiftDeviceDesc, size) == 0 && sizeof(((RhiftDeviceDesc *)0)->size) == 4, "RhiftDeviceDesc.size");
RHIFT_STATIC_ASSERT(offsetof(RhiftDeviceDesc, flags) == 4 && sizeof(((RhiftDeviceDesc *)0)->flags) == 4, "RhiftDeviceDesc.flags");
RHIFT_STATIC_ASSERT(offsetof(RhiftDeviceDesc, features) == 8 && sizeof(((RhiftDeviceDesc *)0)->features) == 8, "RhiftDeviceDesc.features");
RHIFT_STATIC_ASSERT(offsetof(RhiftDeviceDesc, frames_in_flight) == 16 && sizeof(((RhiftDeviceDesc *)0)->frames_in_flight) == 4, "RhiftDeviceDesc.frames_in_flight");
RHIFT_STATIC_ASSERT(offsetof(RhiftDeviceDesc, reserved0) == 20 && sizeof(((RhiftDeviceDesc *)0)->reserved0) == 4, "RhiftDeviceDesc.reserved0");
RHIFT_STATIC_ASSERT(offsetof(RhiftDeviceDesc, adapter_index) == 24 && sizeof(((RhiftDeviceDesc *)0)->adapter_index) == 4, "RhiftDeviceDesc.adapter_index");
RHIFT_STATIC_ASSERT(offsetof(RhiftDeviceDesc, mode) == 28 && sizeof(((RhiftDeviceDesc *)0)->mode) == 4, "RhiftDeviceDesc.mode");
RHIFT_STATIC_ASSERT(sizeof(RhiftDeviceCaps) == 32 && RHIFT_ALIGNOF(RhiftDeviceCaps) == 4, "RhiftDeviceCaps layout");
RHIFT_STATIC_ASSERT(offsetof(RhiftDeviceCaps, size) == 0 && sizeof(((RhiftDeviceCaps *)0)->size) == 4, "RhiftDeviceCaps.size");
RHIFT_STATIC_ASSERT(offsetof(RhiftDeviceCaps, max_texture_2d) == 4 && sizeof(((RhiftDeviceCaps *)0)->max_texture_2d) == 4, "RhiftDeviceCaps.max_texture_2d");
RHIFT_STATIC_ASSERT(offsetof(RhiftDeviceCaps, max_push_bytes) == 8 && sizeof(((RhiftDeviceCaps *)0)->max_push_bytes) == 4, "RhiftDeviceCaps.max_push_bytes");
RHIFT_STATIC_ASSERT(offsetof(RhiftDeviceCaps, uniform_offset_align) == 12 && sizeof(((RhiftDeviceCaps *)0)->uniform_offset_align) == 4, "RhiftDeviceCaps.uniform_offset_align");
RHIFT_STATIC_ASSERT(offsetof(RhiftDeviceCaps, copy_row_pitch_align) == 16 && sizeof(((RhiftDeviceCaps *)0)->copy_row_pitch_align) == 4, "RhiftDeviceCaps.copy_row_pitch_align");
RHIFT_STATIC_ASSERT(offsetof(RhiftDeviceCaps, copy_offset_align) == 20 && sizeof(((RhiftDeviceCaps *)0)->copy_offset_align) == 4, "RhiftDeviceCaps.copy_offset_align");
RHIFT_STATIC_ASSERT(offsetof(RhiftDeviceCaps, max_color_attachments) == 24 && sizeof(((RhiftDeviceCaps *)0)->max_color_attachments) == 4, "RhiftDeviceCaps.max_color_attachments");
RHIFT_STATIC_ASSERT(offsetof(RhiftDeviceCaps, reserved0) == 28 && sizeof(((RhiftDeviceCaps *)0)->reserved0) == 4, "RhiftDeviceCaps.reserved0");
RHIFT_STATIC_ASSERT(sizeof(RhiftBufferDesc) == 16 && RHIFT_ALIGNOF(RhiftBufferDesc) == 8, "RhiftBufferDesc layout");
RHIFT_STATIC_ASSERT(offsetof(RhiftBufferDesc, size) == 0 && sizeof(((RhiftBufferDesc *)0)->size) == 4, "RhiftBufferDesc.size");
RHIFT_STATIC_ASSERT(offsetof(RhiftBufferDesc, usage) == 4 && sizeof(((RhiftBufferDesc *)0)->usage) == 4, "RhiftBufferDesc.usage");
RHIFT_STATIC_ASSERT(offsetof(RhiftBufferDesc, byte_size) == 8 && sizeof(((RhiftBufferDesc *)0)->byte_size) == 8, "RhiftBufferDesc.byte_size");
RHIFT_STATIC_ASSERT(sizeof(RhiftCommandListDesc) == 8 && RHIFT_ALIGNOF(RhiftCommandListDesc) == 4, "RhiftCommandListDesc layout");
RHIFT_STATIC_ASSERT(offsetof(RhiftCommandListDesc, size) == 0 && sizeof(((RhiftCommandListDesc *)0)->size) == 4, "RhiftCommandListDesc.size");
RHIFT_STATIC_ASSERT(offsetof(RhiftCommandListDesc, flags) == 4 && sizeof(((RhiftCommandListDesc *)0)->flags) == 4, "RhiftCommandListDesc.flags");
RHIFT_STATIC_ASSERT(sizeof(RhiftFenceOp) == 24 && RHIFT_ALIGNOF(RhiftFenceOp) == 8, "RhiftFenceOp layout");
RHIFT_STATIC_ASSERT(offsetof(RhiftFenceOp, fence) == 0 && sizeof(((RhiftFenceOp *)0)->fence) == 8, "RhiftFenceOp.fence");
RHIFT_STATIC_ASSERT(offsetof(RhiftFenceOp, value) == 8 && sizeof(((RhiftFenceOp *)0)->value) == 8, "RhiftFenceOp.value");
RHIFT_STATIC_ASSERT(offsetof(RhiftFenceOp, reserved0) == 16 && sizeof(((RhiftFenceOp *)0)->reserved0) == 8, "RhiftFenceOp.reserved0");
RHIFT_STATIC_ASSERT(sizeof(RhiftSubmitDesc) == 56 && RHIFT_ALIGNOF(RhiftSubmitDesc) == 8, "RhiftSubmitDesc layout");
RHIFT_STATIC_ASSERT(offsetof(RhiftSubmitDesc, size) == 0 && sizeof(((RhiftSubmitDesc *)0)->size) == 4, "RhiftSubmitDesc.size");
RHIFT_STATIC_ASSERT(offsetof(RhiftSubmitDesc, flags) == 4 && sizeof(((RhiftSubmitDesc *)0)->flags) == 4, "RhiftSubmitDesc.flags");
RHIFT_STATIC_ASSERT(offsetof(RhiftSubmitDesc, lists) == 8 && sizeof(((RhiftSubmitDesc *)0)->lists) == 8, "RhiftSubmitDesc.lists");
RHIFT_STATIC_ASSERT(offsetof(RhiftSubmitDesc, waits) == 16 && sizeof(((RhiftSubmitDesc *)0)->waits) == 8, "RhiftSubmitDesc.waits");
RHIFT_STATIC_ASSERT(offsetof(RhiftSubmitDesc, signals) == 24 && sizeof(((RhiftSubmitDesc *)0)->signals) == 8, "RhiftSubmitDesc.signals");
RHIFT_STATIC_ASSERT(offsetof(RhiftSubmitDesc, swapchains) == 32 && sizeof(((RhiftSubmitDesc *)0)->swapchains) == 8, "RhiftSubmitDesc.swapchains");
RHIFT_STATIC_ASSERT(offsetof(RhiftSubmitDesc, list_count) == 40 && sizeof(((RhiftSubmitDesc *)0)->list_count) == 4, "RhiftSubmitDesc.list_count");
RHIFT_STATIC_ASSERT(offsetof(RhiftSubmitDesc, wait_count) == 44 && sizeof(((RhiftSubmitDesc *)0)->wait_count) == 4, "RhiftSubmitDesc.wait_count");
RHIFT_STATIC_ASSERT(offsetof(RhiftSubmitDesc, signal_count) == 48 && sizeof(((RhiftSubmitDesc *)0)->signal_count) == 4, "RhiftSubmitDesc.signal_count");
RHIFT_STATIC_ASSERT(offsetof(RhiftSubmitDesc, swapchain_count) == 52 && sizeof(((RhiftSubmitDesc *)0)->swapchain_count) == 4, "RhiftSubmitDesc.swapchain_count");
RHIFT_STATIC_ASSERT(sizeof(RhiftApiV1) == 160 && RHIFT_ALIGNOF(RhiftApiV1) == 8, "RhiftApiV1 layout");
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
RHIFT_STATIC_ASSERT(offsetof(RhiftApiV1, adapter_count) == 96 && sizeof(((RhiftApiV1 *)0)->adapter_count) == 8, "RhiftApiV1.adapter_count");
RHIFT_STATIC_ASSERT(offsetof(RhiftApiV1, adapter_info) == 104 && sizeof(((RhiftApiV1 *)0)->adapter_info) == 8, "RhiftApiV1.adapter_info");
RHIFT_STATIC_ASSERT(offsetof(RhiftApiV1, device_caps) == 112 && sizeof(((RhiftApiV1 *)0)->device_caps) == 8, "RhiftApiV1.device_caps");
RHIFT_STATIC_ASSERT(offsetof(RhiftApiV1, device_queue) == 120 && sizeof(((RhiftApiV1 *)0)->device_queue) == 8, "RhiftApiV1.device_queue");
RHIFT_STATIC_ASSERT(offsetof(RhiftApiV1, queue_submit) == 128 && sizeof(((RhiftApiV1 *)0)->queue_submit) == 8, "RhiftApiV1.queue_submit");
RHIFT_STATIC_ASSERT(offsetof(RhiftApiV1, queue_serial_completed) == 136 && sizeof(((RhiftApiV1 *)0)->queue_serial_completed) == 8, "RhiftApiV1.queue_serial_completed");
RHIFT_STATIC_ASSERT(offsetof(RhiftApiV1, queue_wait) == 144 && sizeof(((RhiftApiV1 *)0)->queue_wait) == 8, "RhiftApiV1.queue_wait");
RHIFT_STATIC_ASSERT(offsetof(RhiftApiV1, device_wait_idle) == 152 && sizeof(((RhiftApiV1 *)0)->device_wait_idle) == 8, "RhiftApiV1.device_wait_idle");
#endif
/* END GENERATED layout pins */

#ifdef __cplusplus
}
#endif
#endif /* RHIFT_H */

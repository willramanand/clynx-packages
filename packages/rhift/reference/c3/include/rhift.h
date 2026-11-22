/* rhift.h: Rhift C ABI (C11). Hand-written ground truth (M0-OC2); C3 mirror = src/rhift/abi.c3. tools/bindings/abi.py
   parses this header and generates the layout pins at the end, the C3 consts + mirror checks
   (src/rhift/abi_layout.c3) and tests/c/layout_abi.c.

   Rules (docs/architecture/m0-foundation.md §Step 0.3):
   - One export: rhift_get_api(version, &table). Every table entry returns RhiftStatus; results via out-params only,
     zeroed before validation.
   - Descs start with `uint32_t size` (= sizeof the struct the host compiled against). Smaller than v1 or above
     RHIFT_MAX_DESC_SIZE -> INVALID_ARG; larger than this library knows -> accepted only if the unknown tail is all
     zero, else UNSUPPORTED (never silently ignore a field the host set). Reserved / unknown flag bits -> UNSUPPORTED;
     an unknown enum value -> INVALID_ARG (fixed: a host checks a feature / caps bit before using a newer value);
     exception: an unassigned InstanceDesc.backend id -> UNSUPPORTED (a newer header may name a backend this library
     lacks; same answer as D3D12 off Windows).
     Test-only flags (RHIFT_*_FLAG_TEST_*: TEST_HOOKS, TEST_HOLD, TEST_SUBOPTIMAL) are bit 31 of their field (H.2b OC7);
     TEST_HOLD / TEST_SUBOPTIMAL need RHIFT_INSTANCE_FLAG_TEST_HOOKS (else UNSUPPORTED).
   - RhiftInstance is the only pointer; its lifetime is a host contract (like FILE*): instance_destroy waits (<= 10 s)
     for calls already inside the library; a call that has not entered yet when it starts is the host's to prevent
     (the pointer is freed on OK: any later use of it is the host's use-after-free). While it waits, calls on the
     instance's devices -> STALE_HANDLE, device_create and a second instance_destroy -> INVALID_ARG; on timeout it
     returns TIMEOUT + an ERROR line and the instance stays alive and usable (H.2a).
     Every other object is a checked 64-bit handle in the instance's table: index 24 | generation 24 | type tag 16;
     0 is never valid. Zero / wrong type -> INVALID_ARG, destroyed or never-issued -> STALE_HANDLE, other device's ->
     WRONG_DEVICE. Never a crash, in every build mode. Handles from another instance are not detected (no global
     state): one that happens to match a live handle of this instance names that object (a host bug, never a crash).
   - Threading (frozen at M2 2.4g, F15): creation / destruction thread-safe (instance_destroy: above). A command list
     is recorded on the thread that began it; recording calls from any other thread -> WRONG_THREAD. Lists of
     different pools may record on different threads at once (today recording serializes inside the library; the split is internal, M4 4.1).
     Destroying an object while another thread records a list that references it: that recording call or the submit
     returns STALE_HANDLE (or OK if it already completed its use), never UB. device_destroy racing calls on that
     device from other threads (device_wait_idle, queue_wait, ...): calls that already looked the device up finish first
     (destroy waits for them, bounded: 10 s, then TIMEOUT and the device stays alive); later ones -> STALE_HANDLE (H.1).
     queue_submit / swapchain_present on one queue are host-synchronized (one thread per queue at a time). The library
     owns no threads. The host allocator callbacks (RhiftAllocFn / RhiftFreeFn) are called from any thread that calls
     into Rhift, also outside any library lock, so they must be thread-safe.
   - Lifetime (F14): objects reached without a checked reference (later: bindless array slots, heap indices and
     device addresses) are kept alive by the host until every submission using them completed; the
     library retires their memory + heap index by serial (M2 1.3), never reuses them earlier; under ROBUST a stale
     slot reads the null descriptor.
   - Blocking destroys (marked "may wait (bounded)"): until deferred retire (M2 1.3) such a destroy waits for the
     device's submitted work, at most 10 s per queue; past that bound it logs an ERROR and releases anyway (a hung GPU
     is the device-lost path, not a knob). 1.3 removes the wait without a contract change.
   - Sized out structs (RhiftAdapterInfo, RhiftDeviceCaps): the host sets `size` (>= 4, <= RHIFT_MAX_DESC_SIZE, else
     INVALID_ARG); the library writes min(size, known) bytes, zero-fills the rest and leaves `size` as the host set it.
   - Alignment (H.1): every host input the library reads (descs, sized out structs' `size`, arrays, shader blobs, push
     constant / buffer_write bytes) may sit at any address; it is copied / read byte-wise, never trapped on. A
     misaligned shader blob reaches the driver as an aligned copy. Out-params the library writes (handles, serials,
     counts) follow their C type's alignment.
   - Pre-freeze growth (until end of M2): v1 descs gain tail fields in place; the M0 size stays the accepted minimum
     (InstanceDesc 40, DeviceDesc 24, BufferDesc 16), new fields read as 0 from an older host. */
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

/* Status (int32). Append-only: numbers never change or get reused.
   Universal set (H.2b): any entry may return these where they apply; per-entry comments name only the other
   (extra) statuses an entry returns, plus details (out values, what stays valid).
     INVALID_ARG    a NULL / malformed argument or desc, a zero / wrong-type handle, a broken rule.
     STALE_HANDLE   a destroyed or never-issued handle (entries taking handles).
     WRONG_DEVICE   an object of another device than the one passed / the list's (entries taking 2+ handles).
     WRONG_THREAD   recording calls off the list's thread; command_list_begin off the pool's thread.
     OUT_OF_MEMORY  host allocator, object table or driver memory exhausted, on entries that allocate or call the
                    driver (e.g. a recording call adding a list object past max_list_objects).
     INTERNAL       a broken internal invariant, or a driver failure (below), on entries that reach a backend; the
                    objects passed stay valid unless the entry says otherwise.
     LOST           the device was removed (hang / reset / driver update): any later call on that device or its
                    objects that reaches the driver.
   A driver failure maps to OUT_OF_MEMORY, LOST, UNSUPPORTED (the driver or the device's capabilities / format features
   do not support it), else INTERNAL, usually with an ERROR line (an out-of-memory result may come without one); on
   swapchain entries also OUT_OF_DATE (surface lost) and INVALID_ARG (the window is in use by another swapchain / API;
   D3D12 E_ACCESSDENIED), those two with a WARNING line, not ERROR; on graphics_pipeline_create also INVALID_ARG (D3D12:
   the runtime refuses the desc, e.g. a shader / layout mismatch the core cannot prove). Apart from that mapping and the
   desc rules above (unknown flag bits, nonzero unknown tail, reserved fields, unassigned backend id), UNSUPPORTED,
   OUT_OF_DATE, NOT_READY and TIMEOUT come only where an entry or desc names them. */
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
typedef struct RhiftSwapchain { uint64_t v; } RhiftSwapchain;   /* swapchain_create (presentation: 1.10) */
typedef struct RhiftTexture { uint64_t v; } RhiftTexture;
typedef struct RhiftTextureView { uint64_t v; } RhiftTextureView;
typedef struct RhiftPipelineLayout { uint64_t v; } RhiftPipelineLayout;
typedef struct RhiftPipeline { uint64_t v; } RhiftPipeline;
typedef struct RhiftCommandPool { uint64_t v; } RhiftCommandPool;
typedef struct RhiftSampler { uint64_t v; } RhiftSampler;         /* sampler_create (M1 1.7b) */
typedef struct RhiftBindGroup { uint64_t v; } RhiftBindGroup;     /* bind_group_create (M1 1.7b) */

/* Backends. 0 -> INVALID_ARG; any other unassigned id -> UNSUPPORTED (not INVALID_ARG: forward compat, see the
   enum rule above). */
#define RHIFT_BACKEND_NONE 1u   /* no GPU: objects + checks only (tests, fuzzing); one virtual adapter */
#define RHIFT_BACKEND_D3D12 2u  /* Windows only (UNSUPPORTED elsewhere) */
#define RHIFT_BACKEND_VULKAN 3u /* Vulkan 1.3+ (loader at instance_create; UNSUPPORTED without one) */

/* Instance flags. Unknown bits -> UNSUPPORTED; GPU_VALIDATION or SYNC_VALIDATION without DEBUG -> INVALID_ARG (a host
   bug on every machine, never the "tool not installed, retry without" answer). NONE backend: every known flag
   accepted, no effect (the DEBUG rule still applies).
   - DEBUG: validation layer + its messages through log_fn (UNSUPPORTED when the layer is not installed).
   - GPU_VALIDATION (needs DEBUG; slow): D3D12 GPU-based validation (ID3D12Debug1), Vulkan GPU-AV (validation layer
     setting gpuav_enable via VK_EXT_layer_settings). UNSUPPORTED when the layer cannot do it.
   - GPU_CRASH_INFO: D3D12 DRED auto-breadcrumbs + page-fault reporting (no layer needed). Vulkan VK_EXT_device_fault,
     a per-adapter extension: instance_create accepts the flag, device_create is UNSUPPORTED on an adapter without
     it. Fault payload reporting (log_fn) arrives with the device-lost path (M1 1.12); today enablement only.
   - TEST_HOOKS: test-only hooks (RHIFT_SUBMIT_FLAG_TEST_HOLD, RHIFT_SWAPCHAIN_FLAG_TEST_SUBOPTIMAL).
   - SYNC_VALIDATION (needs DEBUG; Vulkan only): synchronization validation (validation layer setting validate_sync via
     VK_EXT_layer_settings). D3D12: UNSUPPORTED (no equivalent). UNSUPPORTED when the layer cannot do it.
   D3D12: the debug layer, GPU-based validation and DRED are process-global (M1-OC11) and stay on until the last
   Rhift instance is destroyed and d3d12.dll unloads (a later instance then starts fresh; while the host keeps
   d3d12.dll loaded they stay on; a host that holds d3d12.dll past the last Rhift instance, then frees it and loads it
   again before the next one, loses the tools unseen: the next DEBUG instance takes them as on, so its device logs WARNING "no ID3D12InfoQueue" and skips the
   live-object check, and a GPU_CRASH_INFO device runs without DRED though it logs it on): set before the
   instance's first device, they apply to every later D3D12 device in the process, also ones from other instances
   without the flag; a device already alive on an adapter is shared as is (D3D12CreateDevice returns it). Switching
   the debug layer on removes every live D3D12 device, so a DEBUG or GPU_VALIDATION instance_create while any device
   of another Rhift instance is alive is UNSUPPORTED + WARNING when the tool is not already on (create debug instances
   first; Rhift cannot see devices the host made itself). GPU_CRASH_INFO: device_create is UNSUPPORTED + WARNING when
   the adapter's device is shared with a live instance and was created before DRED was on. While instances share a
   debug device, each debug-layer message reaches every DEBUG sharer's log_fn, and the live-object check runs only
   when the last sharer destroys its device (skipped when that one is not a DEBUG instance). Vulkan: all per instance / device. */
#define RHIFT_INSTANCE_FLAG_DEBUG 0x1u
#define RHIFT_INSTANCE_FLAG_GPU_VALIDATION 0x2u
#define RHIFT_INSTANCE_FLAG_GPU_CRASH_INFO 0x4u
#define RHIFT_INSTANCE_FLAG_TEST_HOOKS 0x80000000u /* test-only; 0x8 until H.2b (0x8 now unassigned) */
#define RHIFT_INSTANCE_FLAG_SYNC_VALIDATION 0x10u

/* Log levels (log_fn). */
#define RHIFT_LOG_ERROR 1u
#define RHIFT_LOG_WARNING 2u
#define RHIFT_LOG_INFO 3u
#define RHIFT_MAX_LOG_BYTES 512u /* one line incl. its NUL; longer messages are truncated */

/* Host allocator: both callbacks or neither (neither = OS heap). alloc must honour `alignment` (power of two,
   <= 4096) or return NULL. Both must be thread-safe: called from any thread that calls into Rhift, also outside any
   library lock (e.g. queue_wait growing its wait pool). */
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

/* Device flags (RhiftDeviceDesc.flags; unknown bits -> UNSUPPORTED).
   - NO_ROBUST (reserved, F17; UNSUPPORTED until bindless lands): BINDLESS / DESCRIPTOR_HEAP features imply the
     ROBUST feature (bit 15) unless this flag opts out.
   - LEGACY_BARRIERS: D3D12 records barriers with legacy ResourceBarrier even where enhanced barriers
     (ID3D12GraphicsCommandList7::Barrier, OPTIONS12.EnhancedBarriersSupported) exist; without it D3D12 picks enhanced
     when the device has them (RHIFT_CAPS_FLAG_ENHANCED_BARRIERS says which model is in use). Same results either way.
     D3D12 shares one native device per adapter per instance: a device asking for the other model than a live device
     of the same instance + adapter already uses -> UNSUPPORTED (+ WARNING). Vulkan / NONE: accepted, no effect. */
#define RHIFT_DEVICE_FLAG_NO_ROBUST 0x1u
#define RHIFT_DEVICE_FLAG_LEGACY_BARRIERS 0x2u

/* RhiftDeviceDesc.features (M2 2.4g, F8): one bit per optional feature; a feature is usable only when its bit was
   enabled at device_create (bit off -> the feature's desc values / entries are refused). Ranges by tier: T1 bits 0-15
   (ROBUST = bit 15), T2 16-31 (21 reserved), T3 32-47, T4 48-62; bit 63 reserved. No bit is defined yet: every
   nonzero mask -> UNSUPPORTED on every backend. A bit asked for that the adapter lacks -> UNSUPPORTED (availability
   before open: an adapter_features entry, M3 3.1). */

typedef struct RhiftDeviceDesc {
    uint32_t size;
    uint32_t flags;           /* RHIFT_DEVICE_FLAG_* (unknown bits and reserved NO_ROBUST -> UNSUPPORTED) */
    uint64_t features;        /* feature bit mask (ranges above); none defined yet: nonzero -> UNSUPPORTED */
    uint32_t frames_in_flight; /* 0 = 2, else 1..8 (else INVALID_ARG); stored, no effect until frame_begin (M1 1.2F) */
    uint32_t reserved0;       /* 0 */
    uint32_t adapter_index;   /* index into the instance's adapter snapshot (adapter_count); 0 = first */
    uint32_t mode;            /* RHIFT_DEVICE_MODE_* */
    uint32_t memory_strategy; /* RHIFT_MEMORY_STRATEGY_* (M1 1.4) */
    uint32_t reserved1;       /* 0 */
    /* M1 1.7b (tail: a 40-byte desc reads as 0 = defaults). Bind group descriptor budget of the device, fixed at
       create: CBV / SRV / UAV-class descriptors (0 = RHIFT_DEFAULT_DESCRIPTOR_CAPACITY, else 1 ..
       RHIFT_MAX_DESCRIPTOR_CAPACITY) and dynamic samplers (0 = RHIFT_DEFAULT_SAMPLER_CAPACITY, else 1 ..
       RHIFT_MAX_SAMPLER_CAPACITY); above -> INVALID_ARG. One shader-visible heap pair (CBV / SRV / UAV + sampler) per
       native device, shared by its bind groups (later: bindless arrays and heap indices draw from it too, F13).
       D3D12: one native device per adapter per instance, so the pair is per adapter: the first opener sizes it, every
       later RhiftDevice of that instance + adapter shares it (one asking more gets a debug WARNING once). Vulkan: per
       RhiftDevice. RhiftDeviceCaps.descriptor_capacity / sampler_capacity report what was granted. A bind group
       charges one descriptor_capacity slot per binding that is neither a sampler nor
       RHIFT_BINDING_FLAG_DYNAMIC_OFFSET, at least one per group, and one sampler_capacity slot per dynamic
       (non-static) sampler; a group that does not fit -> OUT_OF_MEMORY + a WARNING line, at the same count per budget
       on both backends (D3D12 budget = heap pair shared per instance + adapter; Vulkan = per device). Either can
       refuse earlier: D3D12 takes contiguous ranges (fragmentation); Vulkan pool per-type sizes refuse sooner when
       groups hold on average more than one dynamic-offset buffer or static sampler per group. D3D12 also hands out one ID3D12Device per adapter
       per process: two instances on one adapter share it (removal is seen by both: LOST), each with its own heap
       pair, queues and objects. */
    uint32_t descriptor_capacity;
    uint32_t sampler_capacity;
} RhiftDeviceDesc;

#define RHIFT_DEFAULT_DESCRIPTOR_CAPACITY 4096u
#define RHIFT_MAX_DESCRIPTOR_CAPACITY 1000000u /* D3D12 resource binding tier 1 shader-visible heap */
#define RHIFT_DEFAULT_SAMPLER_CAPACITY 256u
#define RHIFT_MAX_SAMPLER_CAPACITY 2048u      /* D3D12 shader-visible sampler heap */

#define RHIFT_DEVICE_MODE_OWN 0u   /* Rhift creates + owns the native device */
#define RHIFT_DEVICE_MODE_ADOPT 1u /* host-provided native device: UNSUPPORTED (later) */
/* COMMITTED: one dedicated allocation per buffer / texture. SUBALLOC (placed in library heaps): UNSUPPORTED (later);
   unknown -> INVALID_ARG. */
#define RHIFT_MEMORY_STRATEGY_COMMITTED 0u
#define RHIFT_MEMORY_STRATEGY_SUBALLOC 1u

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
    uint32_t storage_offset_align;  /* storage buffer bind entry offset (M1 1.7b; plus % 4 raw / % stride) */
    /* M2 2.4a tail (32 -> 64 B; a 32-byte host gets the first 8 fields only). */
    uint32_t flags;                       /* RHIFT_CAPS_FLAG_* (the rest 0) */
    uint32_t max_dynamic_uniform_buffers; /* dynamic UNIFORM_BUFFER bindings per pipeline layout, 1 ..
                                             RHIFT_MAX_DYNAMIC_OFFSETS (D3D12 32; Vulkan min(limit, 32)) */
    uint32_t max_memory_allocations;      /* live native allocations (COMMITTED: one per buffer / texture);
                                             0xFFFFFFFF = no fixed limit (D3D12) */
    uint32_t descriptor_capacity;         /* granted bind group CBV / SRV / UAV-class budget (RhiftDeviceDesc) */
    uint32_t sampler_capacity;            /* granted dynamic sampler budget (RhiftDeviceDesc) */
    uint32_t max_pool_lists;              /* largest RhiftCommandPoolDesc.max_lists (>= RHIFT_MAX_POOL_LISTS) */
    uint32_t max_list_objects;            /* largest RhiftCommandPoolDesc.max_list_objects
                                             (>= RHIFT_MAX_LIST_OBJECTS) */
    uint32_t reserved0;                   /* 0 */
} RhiftDeviceCaps;

/* RhiftDeviceCaps.flags: optional features the device has (bit 0 -> the matching desc value is UNSUPPORTED). */
#define RHIFT_CAPS_FLAG_WIREFRAME 0x1u         /* RHIFT_FILL_WIREFRAME */
#define RHIFT_CAPS_FLAG_INDEPENDENT_BLEND 0x2u /* color targets with different blend states */
#define RHIFT_CAPS_FLAG_POINT_LIST 0x4u        /* RHIFT_TOPOLOGY_POINT_LIST */
#define RHIFT_CAPS_FLAG_READBACK_CACHED 0x8u   /* READBACK memory is CPU-cached (0: CPU reads are slow) */
#define RHIFT_CAPS_FLAG_ENHANCED_BARRIERS 0x10u /* D3D12 enhanced barriers in use (RHIFT_DEVICE_FLAG_LEGACY_BARRIERS) */

#define RHIFT_BUFFER_USAGE_VERTEX 0x01u
#define RHIFT_BUFFER_USAGE_INDEX 0x02u
#define RHIFT_BUFFER_USAGE_UNIFORM 0x04u
#define RHIFT_BUFFER_USAGE_STORAGE 0x08u
#define RHIFT_BUFFER_USAGE_INDIRECT 0x10u
#define RHIFT_BUFFER_USAGE_COPY_SRC 0x20u
#define RHIFT_BUFFER_USAGE_COPY_DST 0x40u
#define RHIFT_MAX_BUFFER_SIZE (1ull << 40)

/* Memory (M1 1.4), on buffer + texture descs. DEVICE: GPU-local, no CPU access. UPLOAD: CPU-write / GPU-read; usage
   must not include STORAGE or COPY_DST. READBACK: GPU-write (copy) / CPU-read; usage must be exactly COPY_DST. A usage
   outside those sets -> INVALID_ARG. UPLOAD + READBACK buffers are mapped for their whole life (buffer_map); textures
   are DEVICE only (UPLOAD / READBACK textures -> UNSUPPORTED). Unknown value -> INVALID_ARG. */
#define RHIFT_MEMORY_DEVICE 0u
#define RHIFT_MEMORY_UPLOAD 1u
#define RHIFT_MEMORY_READBACK 2u

/* Buffer / texture flags reserved for M4 (F6; same bits on RhiftBufferDesc.flags and RhiftTextureDesc.flags), each
   UNSUPPORTED until it lands: CONCURRENT = usable by several queue types without ownership transfers (Vulkan
   SHARING_MODE_CONCURRENT; D3D12 needs nothing); DEDICATED = own native allocation even under a suballocating memory
   strategy. */
#define RHIFT_BUFFER_FLAG_CONCURRENT 0x1u /* reserved: UNSUPPORTED */
#define RHIFT_BUFFER_FLAG_DEDICATED 0x2u  /* reserved: UNSUPPORTED */

typedef struct RhiftBufferDesc {
    uint32_t size;
    uint32_t usage;     /* RHIFT_BUFFER_USAGE_*, nonzero */
    uint64_t byte_size; /* 1 .. RHIFT_MAX_BUFFER_SIZE */
    uint32_t memory;    /* RHIFT_MEMORY_* (M1 1.4; 0 = DEVICE) */
    uint32_t flags;     /* RHIFT_BUFFER_FLAG_* (M2 2.4g; all reserved: nonzero -> UNSUPPORTED) */
} RhiftBufferDesc;

/* Texel formats (M1 1.5). 0 = UNDEFINED (never valid where a format is required). Depth formats: T1. */
#define RHIFT_FORMAT_UNDEFINED 0u
#define RHIFT_FORMAT_RGBA8_UNORM 1u
#define RHIFT_FORMAT_RGBA8_SRGB 2u
#define RHIFT_FORMAT_BGRA8_UNORM 3u
#define RHIFT_FORMAT_BGRA8_SRGB 4u
#define RHIFT_FORMAT_R8_UNORM 5u
#define RHIFT_FORMAT_RG8_UNORM 6u
#define RHIFT_FORMAT_RGBA16_FLOAT 7u
#define RHIFT_FORMAT_R32_FLOAT 8u
#define RHIFT_FORMAT_R32_UINT 9u
#define RHIFT_FORMAT_RGBA32_FLOAT 10u

/* Texture dimension: 2D only in T0 (1D / 3D / CUBE -> UNSUPPORTED; unknown -> INVALID_ARG). */
#define RHIFT_TEXTURE_DIM_2D 0u
#define RHIFT_TEXTURE_DIM_1D 1u
#define RHIFT_TEXTURE_DIM_3D 2u
#define RHIFT_TEXTURE_DIM_CUBE 3u

#define RHIFT_TEXTURE_USAGE_SAMPLED 0x01u
#define RHIFT_TEXTURE_USAGE_COLOR_ATTACHMENT 0x02u
#define RHIFT_TEXTURE_USAGE_COPY_SRC 0x04u
#define RHIFT_TEXTURE_USAGE_COPY_DST 0x08u
#define RHIFT_MAX_VIEW_FORMATS 4u
/* RhiftTextureDesc.flags; any bit not defined here -> UNSUPPORTED. CONCURRENT / DEDICATED: as the buffer flags. */
#define RHIFT_TEXTURE_FLAG_CONCURRENT 0x1u /* reserved: UNSUPPORTED */
#define RHIFT_TEXTURE_FLAG_DEDICATED 0x2u  /* reserved: UNSUPPORTED */
#define RHIFT_TEXTURE_FLAG_CLEAR_VALUE 0x4u /* clear_color / clear_depth / clear_stencil hold the optimized clear */

/* Textures start UNDEFINED (contents + state; barriers: 1.9). width / height 1 .. RhiftDeviceCaps.max_texture_2d,
   else INVALID_ARG. depth_or_layers / sample_count: 0 or 1 (= 1) in T0, more -> UNSUPPORTED. mip_count (0 = 1) <=
   1 + floor(log2(max(width, height))) else INVALID_ARG; > 1 with COLOR_ATTACHMENT -> UNSUPPORTED (2.4b).
   view_formats: extra formats views may use (0 = unused entry); each must be a known format of the same texel class
   as `format` (RGBA8 UNORM / SRGB, BGRA8 UNORM / SRGB; every other format is its own class), else INVALID_ARG.
   Listing a format other than `format` makes the texture castable: views may then use `format` or any listed one
   (e.g. an sRGB view of an RGBA8_UNORM texture: writes encode, reads decode; the bytes stay the texture's). D3D12
   creates such a texture TYPELESS, Vulkan MUTABLE_FORMAT + a format list (castable textures may be slower).
   TEXTURE_FLAG_CLEAR_VALUE: clear_color (color formats; clear_depth / clear_stencil for depth formats, none yet) is
   the value the texture is expected to be cleared with (D3D12 optimized clear value, in `format`; Vulkan has no such
   hint and drops it after the checks). A hint only: clearing with any other value is legal (D3D12: may be slower,
   debug layer WARNING). The flag needs COLOR_ATTACHMENT usage; without the flag every clear_* field must be 0, with
   it the fields the format does not use (color: clear_depth / clear_stencil) must be 0; compared as bytes (-0.0 is
   set); else INVALID_ARG (H.2b OC3).
   Size-first tail: a host desc of 64 bytes (no clear_* fields) stays valid (= no clear value). */
typedef struct RhiftTextureDesc {
    uint32_t size;
    uint32_t flags;           /* RHIFT_TEXTURE_FLAG_* */
    uint32_t dim;             /* RHIFT_TEXTURE_DIM_* */
    uint32_t format;          /* RHIFT_FORMAT_*, not UNDEFINED */
    uint32_t usage;           /* RHIFT_TEXTURE_USAGE_*, nonzero */
    uint32_t width;
    uint32_t height;
    uint32_t depth_or_layers; /* 0 = 1 */
    uint32_t mip_count;       /* 0 = 1 */
    uint32_t sample_count;    /* 0 = 1 */
    uint32_t memory;          /* RHIFT_MEMORY_*: DEVICE */
    uint32_t reserved0;       /* 0 */
    uint32_t view_formats[4]; /* RHIFT_MAX_VIEW_FORMATS */
    float clear_color[4];     /* RGBA, as RhiftColorAttachment.clear */
    float clear_depth;
    uint32_t clear_stencil;
} RhiftTextureDesc;

/* A view of one texture: usable as a sampled image (texture usage SAMPLED) and / or a color attachment
   (COLOR_ATTACHMENT); a texture with neither -> INVALID_ARG. format 0 = the texture's format; any other format must be
   the texture's or listed in its view_formats, else INVALID_ARG. Mips [mip_base, mip_base + mip_count) must lie in the
   texture (mip_count 0 = to the last mip), else INVALID_ARG. A view dies with its texture (texture_destroy makes its
   views' handles stale) and with its device. */
typedef struct RhiftTextureViewDesc {
    uint32_t size;
    uint32_t flags;     /* reserved: 0 */
    uint32_t format;    /* RHIFT_FORMAT_*; 0 = the texture's */
    uint32_t mip_base;
    uint32_t mip_count; /* 0 = the rest */
    uint32_t reserved0; /* 0 */
} RhiftTextureViewDesc;

/* M2 2.4c: command pool desc (see the RhiftCommandPool rules). max_lists = lists of the pool recording or in flight
   at once (0 = RHIFT_MAX_POOL_LISTS, <= caps max_pool_lists, else INVALID_ARG); max_list_objects = distinct objects
   one list may reference (0 = RHIFT_MAX_LIST_OBJECTS, <= caps max_list_objects, else INVALID_ARG). Per-list storage
   is made when a list slot is first used, not at pool create. */
typedef struct RhiftCommandPoolDesc {
    uint32_t size;
    uint32_t flags;            /* reserved: 0 (else UNSUPPORTED) */
    uint32_t queue_type;       /* RHIFT_QUEUE_* */
    uint32_t max_lists;        /* 0 = RHIFT_MAX_POOL_LISTS */
    uint32_t max_list_objects; /* 0 = RHIFT_MAX_LIST_OBJECTS */
} RhiftCommandPoolDesc;

typedef struct RhiftCommandListDesc {
    uint32_t size;
    uint32_t flags; /* reserved: 0 */
} RhiftCommandListDesc;

/* Queues + submission serials (M1 1.2). A queue is a device-owned singleton per (type, index): device_queue returns
   the same handle on every call and it dies with its device. A (type, index) exists iff it was requested at
   device_create (F1); the default (and, until the per-type count tail lands, the only) request is {GRAPHICS: 1}, so
   GRAPHICS 0 is the only queue: every other pair -> UNSUPPORTED (an unknown type -> INVALID_ARG). Each queue_submit
   gets the next serial of ITS queue (1, 2, ...): a monotonic timeline that completes in order. That serial timeline
   is a fence (F3; queue_fence, M4 4.3): other queues and the host may wait on it, nothing else ever signals it (a
   host or submit signal on it -> INVALID_ARG). queue_wait / queue_serial_completed take the owning device too: a
   queue of another device -> WRONG_DEVICE. */
#define RHIFT_QUEUE_GRAPHICS 0u
#define RHIFT_QUEUE_COMPUTE 1u
#define RHIFT_QUEUE_COPY 2u
#define RHIFT_TIMEOUT_INFINITE 0xFFFFFFFFFFFFFFFFull /* queue_wait timeout_ns: no deadline */

/* Fence wait / signal element (cross-queue sync lands in F; waits / signals must be empty until then: non-empty ->
   UNSUPPORTED). `stages` (M2 2.4g, F2): pipeline stages a wait blocks (0 = all commands; D3D12 always waits for the
   whole queue); its pipeline-stage bits are defined with fences (M4 4.3; not the RHIFT_STAGE_* shader stages), every
   nonzero value -> UNSUPPORTED until then. On a
   signal `stages` must be 0.
   Timeline rules (M2 2.4g, F4; enforced when fences land, all INVALID_ARG): a fence is a monotonic u64 timeline; a
   signal value must exceed the fence's highest pending or host signal; value - completed must not exceed the device's
   max timeline delta (caps tail at M4 4.3: D3D12 2^63, Vulkan maxTimelineSemaphoreValueDifference); the same fence
   waited >= a value it signals in one submit is refused. A wait never satisfied is a host bug: the GPU hangs, the
   device is removed (TDR) and calls return LOST, never UB. fence_create (M4 4.3) takes a size-first RhiftFenceDesc
   {size, flags (EXPORTABLE reserved), initial_value}. */
typedef struct RhiftFenceOp {
    RhiftFence fence;
    uint64_t value;
    uint32_t stages;    /* 0 = all commands (only value until M4 4.3; nonzero -> UNSUPPORTED) */
    uint32_t reserved0; /* 0 */
} RhiftFenceOp;

/* Counts bound what a host can make the library read: lists <= RHIFT_MAX_SUBMIT_LISTS, waits / signals <=
   RHIFT_MAX_SUBMIT_FENCE_OPS, swapchains <= RHIFT_MAX_SUBMIT_SWAPCHAINS, else INVALID_ARG; a nonzero count with a
   NULL array -> INVALID_ARG. Lists (1.8): each ended (recording -> INVALID_ARG), at most once per submit (else
   INVALID_ARG), from a pool of the queue's type (else INVALID_ARG) and device (else WRONG_DEVICE); every object they
   reference still alive (else STALE_HANDLE); then all are consumed (handles stale) and run in order. Once validation
   passed, the lists are consumed even when the submit itself then fails (LOST / OUT_OF_MEMORY / INTERNAL): their
   handles are stale and must not be resubmitted; the pool reuses their slots once the queue's next serial
   completes. Swapchains (1.10): the ones whose acquired image these lists write (each live, of the queue's device
   else WRONG_DEVICE; made on THIS queue, holding an acquired image, listed once, else INVALID_ARG); D3D12 needs
   nothing more, Vulkan waits on the acquire + signals the present semaphore. Non-empty waits / signals -> UNSUPPORTED until fences land (F). An empty
   submit is valid: it only advances the serial.
   TEST_HOLD (needs RHIFT_INSTANCE_FLAG_TEST_HOOKS, else UNSUPPORTED): the submission stays pending until the next
   submit on the queue without TEST_HOLD (or device_wait_idle / device_destroy) lets it complete. */
#define RHIFT_SUBMIT_FLAG_TEST_HOLD 0x80000000u /* test-only (TEST_HOOKS); bit 0 until H.2b */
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

/* Pipeline layouts (M1 1.7) = the lane S manifest `layouts` schema 1 (tools/shaders/rhift_shaders/layout.py): an
   optional push-constant block + up to RHIFT_MAX_LAYOUT_SETS sets of typed bindings. Slot identity (set, binding):
   Vulkan descriptor set / binding; D3D12 register space `set`, register `<class><binding>` (class by kind: uniform
   buffer b, texture + read storage buffer t, storage texture + read_write storage buffer u, sampler s). Push block:
   Vulkan range [0, size) for all stages; D3D12 root constants at register(b<d3d_register>, space<d3d_space>), which
   must not be a declared (set, binding) (M1-OC3; Vulkan ignores the D3D fields but they are checked everywhere).
   Rules (else INVALID_ARG): set numbers < RHIFT_MAX_LAYOUT_SETS, unique; bindings per set <= RHIFT_MAX_SET_BINDINGS,
   binding numbers <= RHIFT_MAX_BINDING_INDEX, unique within a set; a field a kind does not use must be 0; nonzero
   count with a NULL array. Slots are intervals per register class: a binding of `count` N takes registers
   binding .. binding + N - 1 of its class in its set, intervals must not overlap, and a runtime array
   (RHIFT_BINDING_COUNT_RUNTIME) is the highest binding of its class in its set (Vulkan: the highest binding number
   of the set). T0: count 0 / 1 only, so intervals are single registers. Not yet supported (UNSUPPORTED; per binding
   after that binding's own INVALID_ARG field rules; layout flags before everything, set flags before any binding):
   count > 1 or RUNTIME (binding arrays, T2), flags PARTIALLY_BOUND /
   UPDATE_AFTER_BIND, shapes 2D_MS / 2D_MS_ARRAY (M3 MSAA), compare != 0, max_anisotropy > 1, a READ_WRITE storage
   buffer or any STORAGE_TEXTURE (both need the STORAGE_RW device feature, B9; no device enables features yet), set
   flags (UPDATE_AFTER_BIND) and layout flags (DESCRIPTOR_HEAP). Contract for when they land: no DYNAMIC_OFFSET uniform
   buffer in an UPDATE_AFTER_BIND set or in a DESCRIPTOR_HEAP layout. `stages` (RHIFT_STAGE_* mask, 0 = all stages;
   other bits -> INVALID_ARG) = the shader stages that read the binding: Vulkan stageFlags; D3D12 root parameter
   visibility (the union of the bindings a parameter covers; VERTEX only -> VERTEX, FRAGMENT only -> PIXEL, else ALL).
   A shader stage reading a binding its `stages` leaves out = host error (driver validation). Portable root budget (every backend, = the D3D12 root signature it maps to): push size / 4
   + 2 per dynamic-offset uniform buffer + 1 per set with any other non-sampler binding + 1 per set with a dynamic
   (non-static) sampler <= RHIFT_MAX_ROOT_DWORDS, else UNSUPPORTED (+ a WARNING line naming the count). Destroying a
   layout while pipelines made from it live is fine: they keep what they need. */
#define RHIFT_MAX_LAYOUT_SETS 8u
#define RHIFT_MAX_SET_BINDINGS 64u
#define RHIFT_MAX_BINDING_INDEX 63u
#define RHIFT_MAX_PUSH_BYTES 128u     /* push size: 4 .. 128, multiple of 4 */
#define RHIFT_MAX_STORAGE_STRIDE 2048u
#define RHIFT_MAX_ROOT_DWORDS 64u

#define RHIFT_BINDING_KIND_UNIFORM_BUFFER 1u  /* flags: DYNAMIC_OFFSET */
#define RHIFT_BINDING_KIND_TEXTURE 2u         /* shape, texel, texel_components */
#define RHIFT_BINDING_KIND_STORAGE_TEXTURE 3u /* shape, texel, texel_components, format (read-write) */
#define RHIFT_BINDING_KIND_STORAGE_BUFFER 4u  /* access, stride (multiple of 4, <= MAX_STORAGE_STRIDE; 0 = byte-address) */
#define RHIFT_BINDING_KIND_SAMPLER 5u         /* flags: STATIC_SAMPLER (+ filter, address, compare, max_anisotropy);
                                                 else bound at draw (1.7b) */
#define RHIFT_BINDING_FLAG_DYNAMIC_OFFSET 0x1u
#define RHIFT_BINDING_FLAG_STATIC_SAMPLER 0x2u
#define RHIFT_BINDING_FLAG_PARTIALLY_BOUND 0x4u   /* reserved (binding arrays): UNSUPPORTED */
#define RHIFT_BINDING_FLAG_UPDATE_AFTER_BIND 0x8u /* reserved: UNSUPPORTED */
#define RHIFT_BINDING_COUNT_RUNTIME 0xFFFFFFFFu   /* reserved: runtime-sized array (count); UNSUPPORTED */
#define RHIFT_SET_FLAG_UPDATE_AFTER_BIND 0x1u     /* RhiftLayoutSet.flags, reserved: UNSUPPORTED */
#define RHIFT_LAYOUT_FLAG_DESCRIPTOR_HEAP 0x1u    /* RhiftPipelineLayoutDesc.flags, reserved: UNSUPPORTED */
#define RHIFT_SHAPE_1D 1u
#define RHIFT_SHAPE_2D 2u
#define RHIFT_SHAPE_2D_ARRAY 3u
#define RHIFT_SHAPE_3D 4u
#define RHIFT_SHAPE_CUBE 5u
#define RHIFT_SHAPE_CUBE_ARRAY 6u
#define RHIFT_SHAPE_2D_MS 7u       /* reserved (M3 MSAA): UNSUPPORTED */
#define RHIFT_SHAPE_2D_MS_ARRAY 8u /* reserved (M3 MSAA): UNSUPPORTED */
#define RHIFT_TEXEL_FLOAT 1u
#define RHIFT_TEXEL_HALF 2u
#define RHIFT_TEXEL_INT 3u
#define RHIFT_TEXEL_UINT 4u
#define RHIFT_ACCESS_READ 1u
#define RHIFT_ACCESS_READ_WRITE 2u
#define RHIFT_FILTER_NEAREST 0u
#define RHIFT_FILTER_LINEAR 1u
#define RHIFT_ADDRESS_CLAMP 0u
#define RHIFT_ADDRESS_WRAP 1u
#define RHIFT_ADDRESS_MIRROR 2u

typedef struct RhiftLayoutBinding {
    uint32_t binding;          /* 0 .. RHIFT_MAX_BINDING_INDEX */
    uint32_t kind;             /* RHIFT_BINDING_KIND_* */
    uint32_t flags;            /* RHIFT_BINDING_FLAG_* (per kind) */
    uint32_t shape;            /* RHIFT_SHAPE_*: textures */
    uint32_t texel;            /* RHIFT_TEXEL_*: textures */
    uint32_t texel_components; /* textures: 0 or 1 = scalar, 2 .. 4 */
    uint32_t access;           /* RHIFT_ACCESS_*: storage buffers */
    uint32_t stride;           /* storage buffers */
    uint32_t filter;           /* RHIFT_FILTER_*: static samplers */
    uint32_t address;          /* RHIFT_ADDRESS_*: static samplers */
    uint32_t format;           /* RHIFT_FORMAT_*: storage textures (0 = without-format access) */
    uint32_t compare;          /* static samplers: comparison function, 0 = none (nonzero UNSUPPORTED until M3) */
    uint32_t max_anisotropy;   /* static samplers: 0 / 1 = off, <= 16 (> 1 UNSUPPORTED until M3) */
    uint32_t count;            /* array size: 0 = 1; > 1 / RHIFT_BINDING_COUNT_RUNTIME UNSUPPORTED until T2 */
    uint32_t stages;           /* RHIFT_STAGE_* mask of the reading stages; 0 = all */
    uint32_t reserved0;        /* 0 */
} RhiftLayoutBinding;

typedef struct RhiftLayoutSet {
    uint32_t set;           /* 0 .. RHIFT_MAX_LAYOUT_SETS - 1 */
    uint32_t binding_count; /* <= RHIFT_MAX_SET_BINDINGS */
    const RhiftLayoutBinding *bindings;
    uint32_t flags;         /* RHIFT_SET_FLAG_* (reserved: 0) */
    uint32_t reserved0;     /* 0 */
} RhiftLayoutSet;

typedef struct RhiftPushConstantsDesc {
    uint32_t size;         /* bytes: 4 .. RHIFT_MAX_PUSH_BYTES, multiple of 4 (the declared size: uploads use it) */
    uint32_t d3d_space;    /* 0 .. 63 */
    uint32_t d3d_register; /* 0 .. 63 */
    uint32_t reserved0;    /* 0 */
} RhiftPushConstantsDesc;

typedef struct RhiftPipelineLayoutDesc {
    uint32_t size;
    uint32_t flags;                     /* RHIFT_LAYOUT_FLAG_* (reserved: 0) */
    const RhiftPushConstantsDesc *push; /* NULL = no push block */
    const RhiftLayoutSet *sets;
    uint32_t set_count;                 /* <= RHIFT_MAX_LAYOUT_SETS */
    uint32_t reserved0;                 /* 0 */
} RhiftPipelineLayoutDesc;

/* Samplers + bind groups (M1 1.7b). A sampler = a dynamic sampler for a layout's non-static SAMPLER binding:
   filters RHIFT_FILTER_*, addresses RHIFT_ADDRESS_* (else INVALID_ARG); flags 0 (else UNSUPPORTED). Anisotropy, LOD
   clamps + compare (T1) grow at the tail. */
typedef struct RhiftSamplerDesc {
    uint32_t size;
    uint32_t flags; /* reserved: 0 */
    uint32_t mag_filter;
    uint32_t min_filter;
    uint32_t mip_filter;
    uint32_t address_u;
    uint32_t address_v;
    uint32_t address_w;
} RhiftSamplerDesc;

/* A bind group = the resources of one set of a pipeline layout, immutable after create; bound per draw with
   cmd_bind_group (bind-point agnostic). Entries: exactly one per binding of the set that is not a static sampler (any
   order; binding unknown / repeated / missing -> INVALID_ARG); a set of static samplers only takes 0 entries.
   `handle` by the binding's kind:
   - UNIFORM_BUFFER: a UNIFORM buffer; offset % RhiftDeviceCaps.uniform_offset_align; range 1 ..
     RHIFT_MAX_UNIFORM_RANGE (0 = min(to the end of the buffer, RHIFT_MAX_UNIFORM_RANGE); DYNAMIC_OFFSET bindings need
     an explicit range);
     offset + range <= byte size (overflow-checked). Host contract: shaders read inside `range`. D3D12 rounds UNIFORM
     buffer + CBV sizes up to 256 B, so a read past `range` up to that block end stays inside the buffer (values
     unspecified, not out of bounds); on other backends a read past `range` is out of bounds (ROBUST, bit 15, later).
   - STORAGE_BUFFER (access READ): a STORAGE buffer; offset % storage_offset_align and % 4 (stride 0) or % stride;
     range 1 .. RHIFT_MAX_STORAGE_RANGE (0 = to the end), % 4 or % stride. access READ_WRITE: refused at layout create (B9).
   - TEXTURE: a texture view of a SAMPLED texture; shape 2D (else UNSUPPORTED); texel FLOAT / HALF for the T0
     (unorm / float) formats (else INVALID_ARG); the view's format must be of that texel type (an integer format such
     as R32_UINT -> INVALID_ARG). STORAGE_TEXTURE: refused at layout create (B9).
   - SAMPLER (non-static): a sampler. offset / range 0.
   array_index: reserved for binding arrays (0, else UNSUPPORTED). Objects of another device -> WRONG_DEVICE. The
   group keeps its layout alive; the resources it names must outlive its use (a draw / submit whose group names a
   destroyed object -> STALE_HANDLE). A group fits a pipeline when made from the pipeline layout itself, or (sets
   without static samplers) from a layout whose set has the identical binding list. Out of the descriptor budget of
   the device (RhiftDeviceDesc) -> OUT_OF_MEMORY + a WARNING line. flags: reserved 0 (else UNSUPPORTED). */
#define RHIFT_MAX_UNIFORM_RANGE 65536u
#define RHIFT_MAX_STORAGE_RANGE (1u << 27)
#define RHIFT_MAX_DYNAMIC_OFFSETS 32u /* per cmd_bind_group (<= the portable root budget) */

typedef struct RhiftBindEntry {
    uint32_t binding;     /* binding number in the set */
    uint32_t array_index; /* reserved: 0 */
    uint64_t handle;      /* RhiftBuffer / RhiftTextureView / RhiftSampler .v, by the binding's kind */
    uint64_t offset;      /* buffers: byte offset; else 0 */
    uint64_t range;       /* buffers: bytes, 0 = to the end (UNIFORM: at most RHIFT_MAX_UNIFORM_RANGE); else 0 */
    uint32_t reserved0;   /* 0 */
    uint32_t reserved1;   /* 0 */
} RhiftBindEntry;

typedef struct RhiftBindGroupDesc {
    uint32_t size;
    uint32_t flags; /* reserved: 0 */
    RhiftPipelineLayout layout;
    uint32_t set;   /* a set number the layout declares */
    uint32_t entry_count;
    const RhiftBindEntry *entries;
    uint64_t reserved0; /* 0 */
} RhiftBindGroupDesc;

/* Graphics pipelines (M1 1.7). Shader blobs: the instance backend's container (D3D12: signed DXIL `DXBC` container
   whose header size == byte_size and whose chunk table lies inside it; Vulkan: SPIR-V, magic 0x07230203, size % 4;
   NONE: either), 1 .. RHIFT_MAX_SHADER_BLOB_BYTES, else INVALID_ARG before any driver sees it. `entry` = the entry
   point (NUL-terminated, 1 .. 255 bytes; Vulkan uses it, D3D12 ignores it but it is checked). Host contract: blob
   bytes stay unchanged during the call. Feature rule (B8, every pipeline create, all tiers): a blob whose required
   features (wave ops, 16-bit / 64-bit types, typeless storage, ...) are not all enabled device features ->
   UNSUPPORTED + a WARNING naming the feature, never driver UB; NONE applies the same scan. The scan lands with the
   T1 features (M3 3.2); until then only the container is checked. Fragment blob all zero (bytes NULL, byte_size 0, entry NULL) = no fragment
   stage. Vertex input: streams[stream_count] (per-stream stride: also what draws use, 1.8), attrs[attr_count] with
   unique locations < RHIFT_MAX_VERTEX_ATTRS, stream < stream_count, offset % 4 == 0, offset + format size <= stride
   (stride 0: <= RHIFT_MAX_VERTEX_STRIDE); semantic = D3D12 semantic name (identifier, 1 .. 63 bytes, no trailing
   digit: the index is semantic_index; Vulkan ignores it, checked everywhere). Color targets: colors[0 .. color_count)
   each a format (not UNDEFINED); blend needs a UNORM / SRGB / RGBA16_FLOAT format; unused entries all 0 (reserved0
   nonzero -> UNSUPPORTED on any entry, checked first within the entry; any other nonzero field of an unused entry ->
   INVALID_ARG). T0: depth (depth_format != 0) and MSAA (sample_count > 1) -> UNSUPPORTED. Rasterizer zero = cull
   NONE, front face CCW, fill SOLID. A pipeline keeps its layout alive (the layout's handle may be destroyed first). */
#define RHIFT_MAX_SHADER_BLOB_BYTES (16u << 20)
#define RHIFT_MAX_SHADER_ENTRY_BYTES 256u /* entry incl. its NUL */
#define RHIFT_MAX_SEMANTIC_BYTES 64u      /* semantic incl. its NUL */
#define RHIFT_MAX_VERTEX_STREAMS 8u
#define RHIFT_MAX_VERTEX_ATTRS 16u
#define RHIFT_MAX_VERTEX_STRIDE 2048u
#define RHIFT_MAX_COLOR_TARGETS 8u

#define RHIFT_VERTEX_FORMAT_FLOAT32 1u
#define RHIFT_VERTEX_FORMAT_FLOAT32X2 2u
#define RHIFT_VERTEX_FORMAT_FLOAT32X3 3u
#define RHIFT_VERTEX_FORMAT_FLOAT32X4 4u
#define RHIFT_VERTEX_FORMAT_UINT32 5u
#define RHIFT_VERTEX_FORMAT_UINT32X2 6u
#define RHIFT_VERTEX_FORMAT_UINT32X3 7u
#define RHIFT_VERTEX_FORMAT_UINT32X4 8u
#define RHIFT_VERTEX_FORMAT_SINT32 9u
#define RHIFT_VERTEX_FORMAT_SINT32X2 10u
#define RHIFT_VERTEX_FORMAT_SINT32X3 11u
#define RHIFT_VERTEX_FORMAT_SINT32X4 12u
#define RHIFT_VERTEX_FORMAT_UNORM8X4 13u

#define RHIFT_TOPOLOGY_TRIANGLE_LIST 0u
#define RHIFT_TOPOLOGY_TRIANGLE_STRIP 1u
#define RHIFT_TOPOLOGY_LINE_LIST 2u
#define RHIFT_TOPOLOGY_LINE_STRIP 3u
#define RHIFT_TOPOLOGY_POINT_LIST 4u
#define RHIFT_CULL_NONE 0u
#define RHIFT_CULL_FRONT 1u
#define RHIFT_CULL_BACK 2u
#define RHIFT_FRONT_FACE_CCW 0u
#define RHIFT_FRONT_FACE_CW 1u
#define RHIFT_FILL_SOLID 0u
#define RHIFT_FILL_WIREFRAME 1u
/* RhiftColorTarget.blend. A preset (NONE / PREMULTIPLIED / ALPHA) leaves the six factor / op fields 0 (else
   INVALID_ARG); CUSTOM (M2 2.4f) sets all six, each nonzero. Blend other than NONE needs a blendable format. */
#define RHIFT_BLEND_NONE 0u
#define RHIFT_BLEND_PREMULTIPLIED 1u /* color + alpha: ONE, ONE_MINUS_SRC_ALPHA, ADD */
#define RHIFT_BLEND_ALPHA 2u         /* color: SRC_ALPHA, ONE_MINUS_SRC_ALPHA; alpha: ONE, ONE_MINUS_SRC_ALPHA */
#define RHIFT_BLEND_CUSTOM 3u        /* src_color .. alpha_op below */
/* Blend factors (portable: D3D12 and Vulkan core). 0 / above the last -> INVALID_ARG under CUSTOM. *_COLOR factors
   in an alpha slot (src_alpha / dst_alpha) -> INVALID_ARG (D3D12 refuses them). Reserved values -> UNSUPPORTED:
   constant factors (no set-blend-constant command yet) and dual-source factors (SRC1: feature + 1 target). */
#define RHIFT_BLEND_FACTOR_ZERO 1u
#define RHIFT_BLEND_FACTOR_ONE 2u
#define RHIFT_BLEND_FACTOR_SRC_COLOR 3u
#define RHIFT_BLEND_FACTOR_ONE_MINUS_SRC_COLOR 4u
#define RHIFT_BLEND_FACTOR_DST_COLOR 5u
#define RHIFT_BLEND_FACTOR_ONE_MINUS_DST_COLOR 6u
#define RHIFT_BLEND_FACTOR_SRC_ALPHA 7u
#define RHIFT_BLEND_FACTOR_ONE_MINUS_SRC_ALPHA 8u
#define RHIFT_BLEND_FACTOR_DST_ALPHA 9u
#define RHIFT_BLEND_FACTOR_ONE_MINUS_DST_ALPHA 10u
#define RHIFT_BLEND_FACTOR_SRC_ALPHA_SATURATE 11u
#define RHIFT_BLEND_FACTOR_CONSTANT 12u           /* reserved: UNSUPPORTED */
#define RHIFT_BLEND_FACTOR_ONE_MINUS_CONSTANT 13u /* reserved: UNSUPPORTED */
#define RHIFT_BLEND_FACTOR_SRC1_COLOR 14u           /* reserved (dual source): UNSUPPORTED */
#define RHIFT_BLEND_FACTOR_ONE_MINUS_SRC1_COLOR 15u /* reserved (dual source): UNSUPPORTED */
#define RHIFT_BLEND_FACTOR_SRC1_ALPHA 16u           /* reserved (dual source): UNSUPPORTED */
#define RHIFT_BLEND_FACTOR_ONE_MINUS_SRC1_ALPHA 17u /* reserved (dual source): UNSUPPORTED */
/* Blend ops. 0 / above MAX -> INVALID_ARG under CUSTOM. MIN / MAX do not use the factors (both APIs define it so);
   the factors are still checked. */
#define RHIFT_BLEND_OP_ADD 1u
#define RHIFT_BLEND_OP_SUBTRACT 2u         /* src - dst */
#define RHIFT_BLEND_OP_REVERSE_SUBTRACT 3u /* dst - src */
#define RHIFT_BLEND_OP_MIN 4u
#define RHIFT_BLEND_OP_MAX 5u
/* RhiftColorTarget.write_disable: channels NOT written (0 = all written; any blend mode). Other bits -> UNSUPPORTED. */
#define RHIFT_WRITE_DISABLE_R 0x1u
#define RHIFT_WRITE_DISABLE_G 0x2u
#define RHIFT_WRITE_DISABLE_B 0x4u
#define RHIFT_WRITE_DISABLE_A 0x8u

typedef struct RhiftShaderBlob {
    const void *bytes;
    uint64_t byte_size;
    const char *entry;
} RhiftShaderBlob;

typedef struct RhiftVertexStream {
    uint32_t stride;       /* bytes, <= RHIFT_MAX_VERTEX_STRIDE */
    uint32_t per_instance; /* 0 = per vertex, 1 = per instance (step 1) */
    uint32_t reserved0;    /* 0 */
} RhiftVertexStream;

typedef struct RhiftVertexAttr {
    uint32_t location;
    uint32_t semantic_index;
    const char *semantic;
    uint32_t format; /* RHIFT_VERTEX_FORMAT_* */
    uint32_t offset;
    uint32_t stream;
    uint32_t reserved0; /* 0 */
} RhiftVertexAttr;

/* 40 B (M2 2.4f). reserved0 nonzero -> UNSUPPORTED on every entry, used or unused (H.2b). Check order per used
   target: reserved0 / unknown write_disable bit -> UNSUPPORTED; format, blend
   enum, blendable format, factor / op rules -> INVALID_ARG; reserved factor -> UNSUPPORTED. Targets with different
   blend state (blend, factors, ops, write_disable) need caps RHIFT_CAPS_FLAG_INDEPENDENT_BLEND, else UNSUPPORTED. */
typedef struct RhiftColorTarget {
    uint32_t format;        /* RHIFT_FORMAT_* */
    uint32_t blend;         /* RHIFT_BLEND_* */
    uint32_t src_color;     /* RHIFT_BLEND_FACTOR_*: CUSTOM only, else 0 */
    uint32_t dst_color;     /* RHIFT_BLEND_FACTOR_*: CUSTOM only, else 0 */
    uint32_t color_op;      /* RHIFT_BLEND_OP_*: CUSTOM only, else 0 */
    uint32_t src_alpha;     /* RHIFT_BLEND_FACTOR_* (no *_COLOR): CUSTOM only, else 0 */
    uint32_t dst_alpha;     /* RHIFT_BLEND_FACTOR_* (no *_COLOR): CUSTOM only, else 0 */
    uint32_t alpha_op;      /* RHIFT_BLEND_OP_*: CUSTOM only, else 0 */
    uint32_t write_disable; /* RHIFT_WRITE_DISABLE_* bits */
    uint32_t reserved0;     /* 0 */
} RhiftColorTarget;

typedef struct RhiftGraphicsPipelineDesc {
    uint32_t size;
    uint32_t flags; /* reserved: 0 */
    RhiftPipelineLayout layout;
    RhiftShaderBlob vertex;
    RhiftShaderBlob fragment;
    const RhiftVertexStream *streams;
    const RhiftVertexAttr *attrs;
    uint32_t stream_count; /* <= RHIFT_MAX_VERTEX_STREAMS */
    uint32_t attr_count;   /* <= RHIFT_MAX_VERTEX_ATTRS */
    uint32_t topology;     /* RHIFT_TOPOLOGY_* */
    uint32_t cull_mode;    /* RHIFT_CULL_* */
    uint32_t front_face;   /* RHIFT_FRONT_FACE_* */
    uint32_t fill_mode;    /* RHIFT_FILL_* */
    uint32_t color_count;  /* <= RHIFT_MAX_COLOR_TARGETS */
    uint32_t depth_format; /* T0: RHIFT_FORMAT_UNDEFINED */
    RhiftColorTarget colors[8]; /* RHIFT_MAX_COLOR_TARGETS */
    uint32_t sample_count; /* 0 or 1 */
    uint32_t reserved0;    /* 0 */
} RhiftGraphicsPipelineDesc;

/* Command pools + lists (M1 1.8). A pool belongs to one device + queue type (T0: RHIFT_QUEUE_GRAPHICS; others ->
   UNSUPPORTED) and to the thread that created it: command_list_begin on any other thread -> WRONG_THREAD; its lists
   record on that thread only. At most max_lists (RhiftCommandPoolDesc) lists of a pool are recording or in flight at
   once; more -> OUT_OF_MEMORY (a submitted list's slot is reused once its serial completed). queue_submit consumes
   its lists (handles stale after; one-shot, M1-OC6; fixed for T0-T2: no re-submit, no bundles / secondary lists). Host contract: objects a list references (views, pipelines, buffers,
   textures) live until its submission completed; destroying one before submit makes that submit STALE_HANDLE.
   Recording rules (else INVALID_ARG; none of them is backend-specific): draws only inside begin / end_rendering with
   a pipeline set whose color formats equal the attachments' and every pipeline stream bound with enough bytes;
   barriers, copies and command_list_end only outside rendering; push constants need a pipeline (ranges inside its
   layout's declared push size; set again after every cmd_set_pipeline); viewport + scissor only inside rendering
   (begin_rendering sets both to the render area). Bind points: cmd_push_constants and cmd_bind_group take no
   bind-point parameter; they target the bind point (graphics / compute) of the last cmd_set_pipeline. Push state is
   invalid after any cmd_set_pipeline; a bound group survives every pipeline switch and applies at a draw / dispatch
   when it fits that pipeline's layout (RhiftBindGroupDesc), else the draw refuses (T0: graphics only). Objects must belong to the list's device, else WRONG_DEVICE. */
/* Pool desc defaults + guaranteed minimums of the caps (M2 2.4c: the real limit is caps max_pool_lists /
   max_list_objects). More distinct objects in one list than its pool's max_list_objects -> OUT_OF_MEMORY. */
#define RHIFT_MAX_POOL_LISTS 64u
#define RHIFT_MAX_LIST_OBJECTS 256u

typedef struct RhiftRect2D {
    uint32_t x;
    uint32_t y;
    uint32_t width;
    uint32_t height;
} RhiftRect2D;

/* D3D convention (y down from the top-left, depth 0..1); width / height in (0, 16384] (RHIFT_T0_MIN_TEXTURE_2D: the
   viewport size every backend takes, H.2b), min_depth <= max_depth in [0, 1]; every value finite, x, y, x + width,
   y + height in [-32768, 32767] (else INVALID_ARG). */
typedef struct RhiftViewport {
    float x;
    float y;
    float width;
    float height;
    float min_depth;
    float max_depth;
} RhiftViewport;

/* One buffer <-> texture copy region (cmd_copy_texture_to_buffer / cmd_copy_buffer_to_texture), size-first.
   Region: mip `mip`, layers [layer_base, layer_base + layer_count), texels [x, x + width) x [y, y + height) x
   [z, z + depth) of that mip's extent; width / height / depth 0 = to the edge (extent - x / y / z), layer_count 0 = to
   the last layer, so a zeroed region = the whole mip. Buffer side: rows `row_pitch` bytes apart starting at `offset`,
   each layer / depth slice `rows_per_layer` rows apart (0 = height; nonzero must be >= height).
   Checks, in order (each else the status named):
   - size >= 80, bytes past 80 zero (else UNSUPPORTED); flags 0 (UNSUPPORTED); aspect 0 = the format's only aspect
     (nonzero UNSUPPORTED until depth formats); usages (texture COPY_SRC / buffer COPY_DST for texture -> buffer, the
     reverse for buffer -> texture) and mip < mip count, else INVALID_ARG.
   - Resolved width / height / depth / layer_count nonzero; footprint = row_pitch x rows_per_layer x (layer_count x
     depth - 1) + row_pitch x (height - 1) + width x texel bytes fits 64 bits, else INVALID_ARG.
   - layer_count > 1 or depth > 1: UNSUPPORTED (P: 2D textures of one layer; layers / 3D land with M3).
   - Region inside the texture (layers + that mip's extent), row_pitch % copy_row_pitch_align, offset %
     copy_offset_align (both also texel-size multiples), row_pitch >= width x texel bytes, offset + footprint <= the
     buffer's size (64-bit, never wrapping), else INVALID_ARG. */
typedef struct RhiftBufferTextureCopy {
    uint32_t size;
    uint32_t flags; /* reserved: 0 */
    RhiftTexture texture;
    uint32_t mip;
    uint32_t layer_base;
    uint32_t layer_count; /* 0 = to the last layer */
    uint32_t aspect;      /* 0 = the format's only aspect */
    uint32_t x;
    uint32_t y;
    uint32_t z;
    uint32_t width;  /* 0 = to the edge */
    uint32_t height; /* 0 = to the edge */
    uint32_t depth;  /* 0 = to the edge */
    RhiftBuffer buffer;
    uint64_t offset;
    uint32_t row_pitch;
    uint32_t rows_per_layer; /* 0 = height */
} RhiftBufferTextureCopy;

#define RHIFT_LOAD_OP_LOAD 0u
#define RHIFT_LOAD_OP_CLEAR 1u
#define RHIFT_LOAD_OP_DONT_CARE 2u  /* render area undefined at begin (D3D12: DiscardResource of the area) */
#define RHIFT_STORE_OP_STORE 0u
#define RHIFT_STORE_OP_DONT_CARE 1u /* contents after end undefined (D3D12 P: kept) */

/* One color attachment: a view of a COLOR_ATTACHMENT texture (barrier it to RHIFT_ACCESS_BIT_COLOR_ATTACHMENT first).
   CLEAR clears the render area to `clear` (rgba, the view's format). Integer formats (R32_UINT) take each component
   truncated toward zero, NaN / negative -> 0, saturated at 4294967040 (the largest float below 2^32: D3D12 clears
   through floats, so 2^32 - 1 is not reachable); TextureDesc.clear_color is canonicalized the same way. */
typedef struct RhiftColorAttachment {
    RhiftTextureView view;
    uint32_t load_op;  /* RHIFT_LOAD_OP_* */
    uint32_t store_op; /* RHIFT_STORE_OP_* */
    float clear[4];     /* used only when load_op == CLEAR; otherwise not read (a host may reuse the struct, as in
                           D3D12 / Vulkan) */
    uint32_t reserved0; /* 0 */
    uint32_t reserved1; /* 0 */
} RhiftColorAttachment;

/* Dynamic rendering: area nonzero and inside every attachment; 1 .. RHIFT_MAX_COLOR_TARGETS distinct views.
   color_count 0 = attachment-less rendering: UNSUPPORTED until T1 (a host can fall back to a dummy target). */
typedef struct RhiftRenderingDesc {
    uint32_t size;
    uint32_t flags; /* reserved: 0 */
    RhiftRect2D area;
    const RhiftColorAttachment *colors;
    uint32_t color_count;
    uint32_t reserved0; /* 0 */
} RhiftRenderingDesc;

/* Barriers (M1 1.9): cmd_barrier records one batch (one native call). Access bits say how the resource was / will be
   used (RHIFT_ACCESS_BIT_*); 0 = none (before: contents undefined; resources start there). Stage bits qualify shader
   accesses (UNIFORM, SAMPLED, STORAGE_*): 0 = every shader stage of the list's queue type (GRAPHICS lists: VERTEX |
   FRAGMENT, name STAGE_COMPUTE for dispatch work; COMPUTE lists: COMPUTE; COPY lists: none). Per queue type (F7):
   COMPUTE lists refuse COLOR_ATTACHMENT / DEPTH_* / VERTEX_INPUT / INDEX / PRESENT and VERTEX / FRAGMENT stages; COPY
   lists take COPY_SRC / COPY_DST / HOST_READ only and stages 0 (else INVALID_ARG). A texture side must map to one
   image layout (COLOR_ATTACHMENT; SAMPLED; STORAGE_READ / WRITE; COPY_SRC; COPY_DST; PRESENT): mixing -> INVALID_ARG;
   buffer-only bits (VERTEX_INPUT, INDEX, UNIFORM, INDIRECT, HOST_READ) on a texture -> INVALID_ARG; a write bit
   (STORAGE_WRITE, COLOR_ATTACHMENT, COPY_DST) with any other bit (except STORAGE_READ with STORAGE_WRITE) ->
   INVALID_ARG; after 0 on a texture -> INVALID_ARG; each bit needs the matching usage (else INVALID_ARG); HOST_READ
   only on READBACK buffers. GLOBAL = handle 0, storage accesses only in T0 (else UNSUPPORTED). Ranges: mip / layer
   count 0 = to the end; T0 = the whole resource only (a part -> UNSUPPORTED). DEPTH_* -> UNSUPPORTED (T1).
   DISCARD (textures only): contents not kept; a placed / aliased resource's first use must be a DISCARD barrier (F18;
   activation). Vulkan: old layout UNDEFINED. D3D12 enhanced: layout before UNDEFINED (+ TEXTURE_BARRIER_FLAG_DISCARD
   when `after` is COLOR_ATTACHMENT / STORAGE_*). D3D12 legacy: DiscardResource after the transition when `after` is
   COLOR_ATTACHMENT (placed resources add a null-before aliasing barrier). D3D12 legacy barriers (P): access 0 =
   COMMON, so `before` must be what the resource really was (UPLOAD / READBACK buffers keep a fixed state: no-op).
   D3D12 enhanced (H0b): texture `before` 0 = layout UNDEFINED; both models give the same results.
   Checks per barrier, in order: reserved0 / unknown flag bits -> UNSUPPORTED; kind, QUEUE_RELEASE with
   QUEUE_ACQUIRE, queue_before / queue_after nonzero without a QUEUE_* flag or > RHIFT_QUEUE_COPY or equal with one,
   the list's queue type != queue_before (RELEASE) / queue_after (ACQUIRE), aspect on a buffer / GLOBAL -> INVALID_ARG;
   then aspect != 0 (M3 depth / stencil), split_id != 0 (M3 split barriers), QUEUE_RELEASE / QUEUE_ACQUIRE (M4
   multi-queue) -> UNSUPPORTED; then the access / range rules above. */
#define RHIFT_MAX_BARRIERS 1024u
#define RHIFT_BARRIER_KIND_TEXTURE 1u
#define RHIFT_BARRIER_KIND_BUFFER 2u
#define RHIFT_BARRIER_KIND_GLOBAL 3u
#define RHIFT_BARRIER_FLAG_DISCARD 0x1u       /* contents not kept (activation of a placed / aliased resource) */
#define RHIFT_BARRIER_FLAG_QUEUE_RELEASE 0x2u /* reserved (M4): release queue_before -> queue_after; UNSUPPORTED */
#define RHIFT_BARRIER_FLAG_QUEUE_ACQUIRE 0x4u /* reserved (M4): ownership acquire on queue_after; UNSUPPORTED */
#define RHIFT_ACCESS_BIT_VERTEX_INPUT 0x1u
#define RHIFT_ACCESS_BIT_INDEX 0x2u
#define RHIFT_ACCESS_BIT_UNIFORM 0x4u
#define RHIFT_ACCESS_BIT_SAMPLED 0x8u
#define RHIFT_ACCESS_BIT_STORAGE_READ 0x10u
#define RHIFT_ACCESS_BIT_STORAGE_WRITE 0x20u
#define RHIFT_ACCESS_BIT_COLOR_ATTACHMENT 0x40u
#define RHIFT_ACCESS_BIT_DEPTH_READ 0x80u
#define RHIFT_ACCESS_BIT_DEPTH_WRITE 0x100u
#define RHIFT_ACCESS_BIT_COPY_SRC 0x200u
#define RHIFT_ACCESS_BIT_COPY_DST 0x400u
#define RHIFT_ACCESS_BIT_INDIRECT 0x800u
#define RHIFT_ACCESS_BIT_PRESENT 0x1000u    /* swapchain images only (other textures -> INVALID_ARG) */
#define RHIFT_ACCESS_BIT_HOST_READ 0x2000u
#define RHIFT_STAGE_VERTEX 0x1u
#define RHIFT_STAGE_FRAGMENT 0x2u
#define RHIFT_STAGE_COMPUTE 0x4u

typedef struct RhiftBarrier {
    uint32_t kind;  /* RHIFT_BARRIER_KIND_* */
    uint32_t flags; /* RHIFT_BARRIER_FLAG_* */
    uint64_t handle; /* RhiftTexture.v / RhiftBuffer.v; GLOBAL: 0 */
    uint32_t mip_base;
    uint32_t mip_count;   /* 0 = to the last mip */
    uint32_t layer_base;
    uint32_t layer_count; /* 0 = to the last layer */
    uint32_t access_before; /* RHIFT_ACCESS_BIT_* */
    uint32_t access_after;
    uint32_t stages_before; /* RHIFT_STAGE_* */
    uint32_t stages_after;
    uint32_t aspect;       /* 0 = all aspects (nonzero: M3 depth / stencil, UNSUPPORTED) */
    uint32_t split_id;     /* 0 = none (nonzero: M3 split barriers, UNSUPPORTED) */
    uint16_t queue_before; /* RHIFT_QUEUE_* with QUEUE_RELEASE / QUEUE_ACQUIRE (source queue type), else 0 */
    uint16_t queue_after;  /* RHIFT_QUEUE_* with QUEUE_RELEASE / QUEUE_ACQUIRE (destination queue type), else 0 */
    uint32_t reserved0;    /* 0 */
} RhiftBarrier;

/* Presentation (M1 1.10). The HOST owns the native window (Rhift never creates one); a swapchain presents into it on
   one queue of its device. RhiftNativeWindow = tagged platform window (a struct, not a C union: fields a kind does not
   use must be 0, else INVALID_ARG). Kinds:
     WIN32_HWND   window = HWND (Vulkan also needs display = the window's HINSTANCE; D3D12 does not read display, any
                  value: one portable desc carries what Vulkan needs)
     WAYLAND      display = wl_display*, window = wl_surface*
     XLIB         display = Display*, window_id = Window
     XCB          display = xcb_connection_t*, window_id = xcb_window_t
     METAL_LAYER  window = CAMetalLayer*
     DCOMP_VISUAL window = host IDCompositionVisual* (Rhift sets the swapchain as its content)
     VK_SURFACE   window_id = host VkSurfaceKHR: reserved, UNSUPPORTED on every backend (a host surface belongs to
                  the host's VkInstance, never Rhift's; until an instance export / adopt API)
   T0 D3D12: WIN32_HWND only; every other known kind -> UNSUPPORTED, unknown -> INVALID_ARG. reserved0 / reserved1
   nonzero -> UNSUPPORTED (checked first among the window rules, before the DCOMP shape rule; was INVALID_ARG until
   H.2b). The window must outlive the swapchain (host contract). */
#define RHIFT_WINDOW_WIN32_HWND 1u
#define RHIFT_WINDOW_WAYLAND 2u
#define RHIFT_WINDOW_XLIB 3u
#define RHIFT_WINDOW_XCB 4u
#define RHIFT_WINDOW_METAL_LAYER 5u
#define RHIFT_WINDOW_DCOMP_VISUAL 6u
#define RHIFT_WINDOW_VK_SURFACE 7u

typedef struct RhiftNativeWindow {
    uint32_t kind;      /* RHIFT_WINDOW_* */
    uint32_t reserved0; /* 0 */
    void *display;
    void *window;
    uint64_t window_id;
    uint64_t reserved1; /* 0 */
} RhiftNativeWindow;

/* Swapchain desc. format: the images' format, BGRA8_UNORM or RGBA8_UNORM (else INVALID_ARG; RGBA16_FLOAT / HDR:
   later -> UNSUPPORTED). sRGB is a VIEW: view_format = the format of the view swapchain_acquire returns (0 = format;
   else format or one listed in view_formats, same texel class, else INVALID_ARG), e.g. BGRA8_UNORM images + a
   BGRA8_SRGB view (D3D12 flip model forbids sRGB images; Vulkan: MUTABLE_FORMAT + the list). usage: TEXTURE_USAGE_*
   with COLOR_ATTACHMENT, + COPY_SRC / COPY_DST (SAMPLED -> UNSUPPORTED in T0). width / height: 1 ..
   RhiftDeviceCaps.max_texture_2d. image_count 0 = 2, else 2 .. RHIFT_MAX_SWAPCHAIN_IMAGES.
   Optional shape (H0d), create = query: a mode / alpha / composition / WAITABLE this backend or window system cannot
   do -> UNSUPPORTED (nothing made, reason logged at INFO); the host retries with a plainer desc (Rhift never
   downgrades silently). Values out of range -> INVALID_ARG. Vulkan: OUT_OF_DATE when width / height lie outside the
   surface's current extent (the window resized meanwhile) or the surface is lost: create again with the window's
   current size.
     present_mode  FIFO everywhere. MAILBOX: D3D12 SyncInterval 0 without tearing (windowed flip model: DWM shows the
                   newest frame); Vulkan VK_PRESENT_MODE_MAILBOX_KHR when the surface offers it. IMMEDIATE (may tear):
                   D3D12 ALLOW_TEARING + SyncInterval 0 when DXGI reports tearing support, never with DCOMP; Vulkan
                   VK_PRESENT_MODE_IMMEDIATE_KHR when offered. D3D12 MAILBOX / IMMEDIATE without WAITABLE are paced
                   internally (2 frames queued; acquire waits, see swapchain_acquire).
     composition   DCOMP: D3D12 only, window kind WIN32_HWND (other kinds -> INVALID_ARG). Rhift makes a
                   DirectComposition device + target + visual on the HWND and a composition swapchain as the visual's
                   content (per-pixel transparency: the host makes the window WS_EX_NOREDIRECTIONBITMAP). Vulkan ->
                   UNSUPPORTED.
     alpha         PREMULTIPLIED: D3D12 needs DCOMP (else UNSUPPORTED); Vulkan = compositeAlpha PRE_MULTIPLIED when the
                   surface offers it (else UNSUPPORTED). OPAQUE always.
     WAITABLE      max_latency 1 .. 16 = frames queued ahead of the display (D3D12 FRAME_LATENCY_WAITABLE_OBJECT +
                   SetMaximumFrameLatency). Vulkan -> UNSUPPORTED (M1-OC8: no OS wait object). See
                   swapchain_acquire (timeout_ns rule) + swapchain_wait_handle.
     NONE backend: accepts every shape above, no effect (its swapchain_wait_handle -> UNSUPPORTED).
     TEST_SUBOPTIMAL  test-only, needs RHIFT_INSTANCE_FLAG_TEST_HOOKS (else UNSUPPORTED): every present reports
                   suboptimal, on any backend (exercises RhiftSwapchainImage.flags). */
#define RHIFT_MAX_SWAPCHAIN_IMAGES 8u /* M2 2.4g (was 3): Vulkan drivers may need 4+ (lavapipe X11 MAILBOX) */
#define RHIFT_ALPHA_OPAQUE 0u
#define RHIFT_ALPHA_PREMULTIPLIED 1u      /* D3D12: needs DCOMP; Vulkan: compositeAlpha PRE_MULTIPLIED */
#define RHIFT_PRESENT_FIFO 0u              /* vsync, never tears, always supported */
#define RHIFT_PRESENT_MAILBOX 1u           /* vsync, newest frame wins, never tears */
#define RHIFT_PRESENT_IMMEDIATE 2u         /* no vsync, may tear */
#define RHIFT_COMPOSITION_NONE 0u
#define RHIFT_COMPOSITION_DCOMP 1u         /* D3D12: DirectComposition target + visual on the HWND */
#define RHIFT_SWAPCHAIN_FLAG_WAITABLE 0x1u /* frame-latency wait (acquire / swapchain_wait_handle), max_latency 1 .. 16 */
#define RHIFT_SWAPCHAIN_FLAG_TEST_SUBOPTIMAL 0x80000000u /* test-only (TEST_HOOKS): every present reports suboptimal */

typedef struct RhiftSwapchainDesc {
    uint32_t size;
    uint32_t flags; /* RHIFT_SWAPCHAIN_FLAG_* */
    RhiftNativeWindow window;
    uint32_t width;
    uint32_t height;
    uint32_t format;          /* RHIFT_FORMAT_* */
    uint32_t view_format;     /* RHIFT_FORMAT_*; 0 = format */
    uint32_t view_formats[4]; /* RHIFT_MAX_VIEW_FORMATS */
    uint32_t usage;           /* RHIFT_TEXTURE_USAGE_* */
    uint32_t image_count;     /* 0 = 2 */
    uint32_t alpha;           /* RHIFT_ALPHA_* */
    uint32_t present_mode;    /* RHIFT_PRESENT_* */
    uint32_t composition;     /* RHIFT_COMPOSITION_* */
    uint32_t max_latency;     /* WAITABLE only (else 0) */
} RhiftSwapchainDesc;

/* swapchain_acquire result (sized out struct: host sets `size`). texture / view: the image to render into this frame,
   owned by the swapchain (texture_destroy / texture_view_destroy on them -> INVALID_ARG; host views of the texture
   are fine and die with it). Both go STALE at swapchain_resize / swapchain_destroy. An image starts each
   create / resize with undefined contents (barrier `before` 0); after a present it is in PRESENT.
   Tail (H0d; any size >= 32 accepted: a 32-B host gets the first five fields, its bytes past 32 untouched):
     flags        RHIFT_SWAPCHAIN_IMAGE_FLAG_*. SUBOPTIMAL: the swapchain still works but no longer matches the surface
                  (Vulkan VK_SUBOPTIMAL_KHR from this acquire, or from the last present: reported at the next acquire);
                  the host should swapchain_resize to its window extent soon. Reported once per event, cleared by a
                  resize; also logged at INFO once per swapchain extent. D3D12: never set (no such status).
     image_count  the swapchain's real image count (Vulkan may make more than asked; D3D12 / NONE = asked). */
#define RHIFT_SWAPCHAIN_IMAGE_FLAG_SUBOPTIMAL 0x1u

typedef struct RhiftSwapchainImage {
    uint32_t size;  /* host: sizeof(RhiftSwapchainImage) */
    uint32_t index; /* 0 .. image_count - 1 */
    RhiftTexture texture;
    RhiftTextureView view;
    uint64_t wait_ns;     /* time acquire spent in the frame-latency wait (WAITABLE; 0 otherwise) */
    uint32_t flags;       /* RHIFT_SWAPCHAIN_IMAGE_FLAG_* */
    uint32_t image_count; /* real image count of the swapchain */
} RhiftSwapchainImage;

typedef struct RhiftApiV1 {
    uint32_t size;    /* sizeof the table this library ships (>= the host's sizeof(RhiftApiV1)) */
    uint32_t version; /* RHIFT_API_VERSION_1 */
    RhiftStatus (*status_name)(RhiftStatus status, const char **out_name); /* unknown -> INVALID_ARG, "?" */
    RhiftStatus (*instance_create)(const RhiftInstanceDesc *desc, RhiftInstance *out);
    RhiftStatus (*instance_destroy)(RhiftInstance instance); /* destroys every object it still holds; waits (<= 10 s) for calls already inside (TIMEOUT: instance kept; see the header rules) */
    RhiftStatus (*device_create)(RhiftInstance instance, const RhiftDeviceDesc *desc, RhiftDevice *out);
    RhiftStatus (*device_destroy)(RhiftInstance instance, RhiftDevice device); /* + its buffers / textures / views / layouts / pipelines / pools / lists / queues; may wait (bounded) for its submitted work and for calls on it in flight on other threads (TIMEOUT after 10 s: device kept) */
    RhiftStatus (*buffer_create)(RhiftInstance instance, RhiftDevice device, const RhiftBufferDesc *desc,
                                 RhiftBuffer *out);
    RhiftStatus (*buffer_destroy)(RhiftInstance instance, RhiftDevice device, RhiftBuffer buffer);
    RhiftStatus (*buffer_byte_size)(RhiftInstance instance, RhiftDevice device, RhiftBuffer buffer, uint64_t *out);
    /* Begins recording from `pool` (M1 1.8; was a device before): the pool's thread only, else WRONG_THREAD. */
    RhiftStatus (*command_list_begin)(RhiftInstance instance, RhiftCommandPool pool, const RhiftCommandListDesc *desc,
                                      RhiftCommandList *out);
    /* Recording call: owning thread only; after end or inside rendering -> INVALID_ARG. */
    RhiftStatus (*command_list_end)(RhiftInstance instance, RhiftCommandList list);
    /* An unsubmitted list (recording or ended); a submitted one is already gone (STALE_HANDLE). */
    RhiftStatus (*command_list_destroy)(RhiftInstance instance, RhiftDevice device, RhiftCommandList list);
    /* M1 */
    RhiftStatus (*adapter_count)(RhiftInstance instance, uint32_t *out);
    /* index >= adapter_count -> INVALID_ARG. */
    RhiftStatus (*adapter_info)(RhiftInstance instance, uint32_t index, RhiftAdapterInfo *out);
    RhiftStatus (*device_caps)(RhiftInstance instance, RhiftDevice device, RhiftDeviceCaps *out);
    /* M1 1.2. type RHIFT_QUEUE_*; the same (type, index) returns the same handle. */
    RhiftStatus (*device_queue)(RhiftInstance instance, RhiftDevice device, uint32_t type, uint32_t index,
                                RhiftQueue *out);
    /* `*out_serial` = this submission's serial (0 on failure). Runs its lists (1.8): see RhiftSubmitDesc. */
    RhiftStatus (*queue_submit)(RhiftInstance instance, RhiftQueue queue, const RhiftSubmitDesc *desc,
                                uint64_t *out_serial);
    /* Highest serial completed on the queue (0 = none; `*out` 0 on LOST). */
    RhiftStatus (*queue_serial_completed)(RhiftInstance instance, RhiftDevice device, RhiftQueue queue,
                                          uint64_t *out);
    /* OK once `serial` completed; TIMEOUT after timeout_ns (0 = poll; RHIFT_TIMEOUT_INFINITE = no deadline); serial 0
       or past the last submitted -> INVALID_ARG. */
    RhiftStatus (*queue_wait)(RhiftInstance instance, RhiftDevice device, RhiftQueue queue, uint64_t serial,
                              uint64_t timeout_ns);
    /* Blocks until everything submitted on every queue of the device completed. */
    RhiftStatus (*device_wait_idle)(RhiftInstance instance, RhiftDevice device);
    /* M1 1.4 / 1.5. Destroying a buffer / texture may wait (bounded) for the device's submitted work (blocking
       stand-in until deferred retire). */
    /* UPLOAD / READBACK buffer: `*out` = its CPU address, valid until the buffer dies (persistent map; the same
       address every call). DEVICE buffer -> INVALID_ARG. Host contract: no access through it after destroy. */
    RhiftStatus (*buffer_map)(RhiftInstance instance, RhiftDevice device, RhiftBuffer buffer, void **out);
    /* Copies `byte_count` bytes to [offset, offset + byte_count) of an UPLOAD buffer (else INVALID_ARG); a range past
       the buffer's end (overflow-checked) or NULL bytes with a nonzero count -> INVALID_ARG. 0 bytes = OK, no-op. */
    RhiftStatus (*buffer_write)(RhiftInstance instance, RhiftDevice device, RhiftBuffer buffer, uint64_t offset,
                                const void *bytes, uint64_t byte_count);
    RhiftStatus (*texture_create)(RhiftInstance instance, RhiftDevice device, const RhiftTextureDesc *desc,
                                  RhiftTexture *out);
    /* + its views. */
    RhiftStatus (*texture_destroy)(RhiftInstance instance, RhiftDevice device, RhiftTexture texture);
    RhiftStatus (*texture_view_create)(RhiftInstance instance, RhiftDevice device, RhiftTexture texture,
                                       const RhiftTextureViewDesc *desc, RhiftTextureView *out);
    RhiftStatus (*texture_view_destroy)(RhiftInstance instance, RhiftDevice device, RhiftTextureView view);
    /* M1 1.7. Destroying a layout / pipeline may wait (bounded) for the device's submitted work (as resources). */
    RhiftStatus (*pipeline_layout_create)(RhiftInstance instance, RhiftDevice device,
                                          const RhiftPipelineLayoutDesc *desc, RhiftPipelineLayout *out);
    RhiftStatus (*pipeline_layout_destroy)(RhiftInstance instance, RhiftDevice device, RhiftPipelineLayout layout);
    /* graphics_pipeline_create: D3D12 runtime refusing the desc (E_INVALIDARG: shader signature / layout mismatch)
       -> INVALID_ARG + ERROR line. Vulkan has no such check until core shader <-> layout validation (M2 parity). */
    RhiftStatus (*graphics_pipeline_create)(RhiftInstance instance, RhiftDevice device,
                                            const RhiftGraphicsPipelineDesc *desc, RhiftPipeline *out);
    RhiftStatus (*pipeline_destroy)(RhiftInstance instance, RhiftDevice device, RhiftPipeline pipeline);
    /* M1 1.8: command pools (see RhiftCommandPool rules + RhiftCommandPoolDesc). Destroy may wait (bounded) for the
       device's submitted work and takes the pool's unsubmitted lists with it. */
    RhiftStatus (*command_pool_create)(RhiftInstance instance, RhiftDevice device, const RhiftCommandPoolDesc *desc,
                                       RhiftCommandPool *out);
    RhiftStatus (*command_pool_destroy)(RhiftInstance instance, RhiftDevice device, RhiftCommandPool pool);
    /* Recording calls (owning thread only, else WRONG_THREAD; on an ended list -> INVALID_ARG). */
    /* color_count 0 = attachment-less rendering: UNSUPPORTED until T1. */
    RhiftStatus (*cmd_begin_rendering)(RhiftInstance instance, RhiftCommandList list, const RhiftRenderingDesc *desc);
    RhiftStatus (*cmd_end_rendering)(RhiftInstance instance, RhiftCommandList list);
    RhiftStatus (*cmd_set_pipeline)(RhiftInstance instance, RhiftCommandList list, RhiftPipeline pipeline);
    RhiftStatus (*cmd_set_viewport)(RhiftInstance instance, RhiftCommandList list, const RhiftViewport *viewport);
    /* x + width, y + height <= 2^31 - 1. */
    RhiftStatus (*cmd_set_scissor)(RhiftInstance instance, RhiftCommandList list, const RhiftRect2D *scissor);
    /* Streams [first, first + count) <= RHIFT_MAX_VERTEX_STREAMS; VERTEX-usage buffers, offset < byte size; the
       pipeline's stride applies at draw (bind before or after cmd_set_pipeline). */
    RhiftStatus (*cmd_bind_vertex_buffers)(RhiftInstance instance, RhiftCommandList list, uint32_t first,
                                           uint32_t count, const RhiftBuffer *buffers, const uint64_t *offsets);
    /* offset, size % 4 == 0; size > 0; offset + size <= the pipeline layout's push size. */
    RhiftStatus (*cmd_push_constants)(RhiftInstance instance, RhiftCommandList list, uint32_t offset, uint32_t size,
                                      const void *bytes);
    /* first_vertex / first_instance (2.4h B6): SV_VertexID / SV_InstanceID EXCLUDE the base on every backend (vertex i of
       the draw sees i, instance j sees j; lane S lowers them to id - base on SPIR-V and refuses SPIR-V reading a raw
       id; the Vulkan T0 floor enables shaderDrawParameters). Streams fetch WITH the base: per-vertex element
       first_vertex + i, per-instance element first_instance + j. Each bound per-vertex (per-instance) stream must hold (first + count - 1) * stride + its attributes' end bytes. 0 vertices / instances = no-op. */
    RhiftStatus (*cmd_draw)(RhiftInstance instance, RhiftCommandList list, uint32_t vertex_count,
                            uint32_t instance_count, uint32_t first_vertex, uint32_t first_instance);
    /* Region `copy` of a COPY_SRC texture -> a COPY_DST buffer (rules: RhiftBufferTextureCopy; NULL -> INVALID_ARG). */
    RhiftStatus (*cmd_copy_texture_to_buffer)(RhiftInstance instance, RhiftCommandList list,
                                              const RhiftBufferTextureCopy *copy);
    /* M1 1.9: one batch, count <= RHIFT_MAX_BARRIERS (0 = no-op); see RhiftBarrier. */
    RhiftStatus (*cmd_barrier)(RhiftInstance instance, RhiftCommandList list, const RhiftBarrier *barriers,
                               uint32_t count);
    /* M1 1.10: presentation. Per frame: swapchain_acquire -> record (barrier the image to COLOR_ATTACHMENT, render,
       barrier to PRESENT) -> queue_submit on the swapchain's queue with the swapchain in `swapchains` ->
       swapchain_present. One image at a time: acquire again before present -> INVALID_ARG; present without a submit
       that listed the swapchain since acquire -> INVALID_ARG. A swapchain's calls are not called concurrently with
       each other (host contract, as Vulkan); a swapchain call made anyway while its acquire / present is still
       running on another thread -> INVALID_ARG. Acquire's and present's waits run without the instance lock (H.1):
       other threads keep recording + submitting meanwhile; device_destroy waits for them (TIMEOUT after 10 s, device
       kept: a long-timeout acquire blocks it that long). D3D12: a removed device ends a waiting acquire with LOST
       (checked every 100 ms). Present holds its queue's submit lock while the OS takes the frame, so it may delay its
       queue's submits (other threads) by up to one vblank. */
    /* A window has at most one swapchain per device: a second -> INVALID_ARG (core rule, H.2d), checked before the
       backend's UNSUPPORTED / OUT_OF_DATE. Another device / API on the same window: the driver's answer (D3D12
       E_ACCESSDENIED + NVIDIA Vulkan NATIVE_WINDOW_IN_USE refuse it -> INVALID_ARG; Mesa may allow it). */
    RhiftStatus (*swapchain_create)(RhiftInstance instance, RhiftDevice device, RhiftQueue queue,
                                    const RhiftSwapchainDesc *desc, RhiftSwapchain *out);
    /* May wait (bounded) for the swapchain queue's submitted work; images + their views go with it. Any state: an
       acquired, never submitted image is given back first (as swapchain_resize). */
    RhiftStatus (*swapchain_destroy)(RhiftInstance instance, RhiftDevice device, RhiftSwapchain swapchain);
    /* OK + `*out` filled; NOT_READY = nothing to draw into now (zero extent from swapchain_resize, or the window is
       occluded / minimized: skip the frame, not an error); OUT_OF_DATE = resize first (see swapchain_resize for a lost
       surface); TIMEOUT after timeout_ns.
       `*out` zeroed (past `size`) on anything but OK.
       WAITABLE: the frame-latency object is a counting wait (each successful wait takes one frame slot), so exactly
       one party waits per frame. timeout_ns != 0: acquire waits on it (<= timeout_ns, else TIMEOUT with nothing
       taken; RHIFT_TIMEOUT_INFINITE = forever) and reports the time in wait_ns. timeout_ns == 0: acquire does not
       touch it (the host waited on swapchain_wait_handle itself, e.g. MsgWaitForMultipleObjects in its message loop,
       or chose not to pace). Not WAITABLE: timeout_ns bounds the image acquire (Vulkan) and, D3D12 MAILBOX /
       IMMEDIATE, the internal pacing wait (2 frames queued ahead; wait_ns reported; a SyncInterval-0 flip swapchain
       without one stalls ~2 s in Present once it outruns the display). */
    RhiftStatus (*swapchain_acquire)(RhiftInstance instance, RhiftDevice device, RhiftSwapchain swapchain,
                                     uint64_t timeout_ns, RhiftSwapchainImage *out);
    /* OK; NOT_READY = window occluded / minimized (frame dropped, next acquire tells when to draw again); OUT_OF_DATE
       (resize; see swapchain_resize for a lost surface). The acquired image is released whatever the result. D3D12:
       acquire + present may keep returning OK after the window was destroyed, until swapchain_resize (OUT_OF_DATE). */
    RhiftStatus (*swapchain_present)(RhiftInstance instance, RhiftDevice device, RhiftSwapchain swapchain);
    /* New extent (call on the window's size change; host knows it, Rhift never asks the OS). Not between a submit
       that listed the swapchain and its present (else INVALID_ARG). After acquire, before that submit (the window
       resized mid-frame): OK, the acquired image is given back unused (H.1; WAITABLE: see the end). Waits for the
       swapchain queue; old image handles go STALE. width or height 0 (minimized) = OK, acquire returns NOT_READY
       until a nonzero resize; above max_texture_2d -> INVALID_ARG.
       Extras: OUT_OF_DATE = (Vulkan) the new extent is outside what the window's surface allows right now (resize again
       with the window's current size; D3D12 stretches instead: OK), or the surface itself is lost (Vulkan SURFACE_LOST;
       D3D12: the window was destroyed; acquire stays OUT_OF_DATE, destroy works): if a resize to the window's current
       size still returns OUT_OF_DATE, destroy the swapchain and create a new one for the window (resizing again cannot
       recover a lost surface); TIMEOUT = the swapchain queue did not go idle within its bound (old swapchain kept,
       acquire returns OUT_OF_DATE until a resize returns OK: retry later); UNSUPPORTED = the surface now needs a shape
       Rhift cannot make (Vulkan: more images than RHIFT_MAX_SWAPCHAIN_IMAGES for its present mode) or the driver
       refused the resize: destroy the swapchain and create one with a plainer desc. Any failure past the argument
       checks leaves no images (old handles STALE): acquire returns OUT_OF_DATE until a resize returns OK.
       WAITABLE after a dropped frame (H.2b): the dropped frame's slot carries over to the next frame, so the party
       that waited for the dropped frame also owns the next one. Acquire waited (timeout_ns != 0): the next acquire
       also passes timeout_ns != 0 (it takes the carried slot without waiting). The host waited (timeout_ns 0): it
       skips its next wait on the handle and acquires with timeout_ns 0. Switching sides on that frame unbalances
       the slot count (one frame of extra latency, or with max_latency 1 a wait that cannot end before a present:
       TIMEOUT, or a hang for an infinite wait): switch only after the next frame was presented. */
    RhiftStatus (*swapchain_resize)(RhiftInstance instance, RhiftDevice device, RhiftSwapchain swapchain,
                                    uint32_t width, uint32_t height);
    /* WAITABLE swapchain: `*out` = OS wait handle (Windows HANDLE: DXGI's frame-latency waitable object), owned by
       the swapchain (never close it; it dies with swapchain_destroy). Wait on it, then swapchain_acquire with
       timeout_ns 0 (never both wait: see swapchain_acquire). Not WAITABLE -> INVALID_ARG; a backend without one ->
       UNSUPPORTED (M1-OC8). */
    RhiftStatus (*swapchain_wait_handle)(RhiftInstance instance, RhiftDevice device, RhiftSwapchain swapchain,
                                         uint64_t *out);
    /* M1 1.7b: samplers + bind groups (see RhiftBindGroupDesc). Destroys may wait (bounded) for the device's work. */
    RhiftStatus (*sampler_create)(RhiftInstance instance, RhiftDevice device, const RhiftSamplerDesc *desc,
                                  RhiftSampler *out);
    RhiftStatus (*sampler_destroy)(RhiftInstance instance, RhiftDevice device, RhiftSampler sampler);
    RhiftStatus (*bind_group_create)(RhiftInstance instance, RhiftDevice device, const RhiftBindGroupDesc *desc,
                                     RhiftBindGroup *out);
    RhiftStatus (*bind_group_destroy)(RhiftInstance instance, RhiftDevice device, RhiftBindGroup group);
    /* Recording call: `group` for set number `set` (a pipeline must be set and the group must fit its layout's set,
       else INVALID_ARG). dynamic_offsets: one per DYNAMIC_OFFSET uniform buffer of the set, in ascending binding
       order (count must match, <= RHIFT_MAX_DYNAMIC_OFFSETS), each % uniform_offset_align with entry offset +
       dynamic offset + range <= byte size. Stays bound across cmd_set_pipeline (re-checked at each draw); a draw
       whose pipeline declares a set with bindings and no fitting group bound -> INVALID_ARG (a destroyed group or
       resource: STALE_HANDLE). */
    RhiftStatus (*cmd_bind_group)(RhiftInstance instance, RhiftCommandList list, uint32_t set, RhiftBindGroup group,
                                  uint32_t dynamic_offset_count, const uint32_t *dynamic_offsets);
    /* Mirror of cmd_copy_texture_to_buffer: COPY_SRC buffer -> region `copy` of a COPY_DST texture, same rules. */
    RhiftStatus (*cmd_copy_buffer_to_texture)(RhiftInstance instance, RhiftCommandList list,
                                              const RhiftBufferTextureCopy *copy);
    /* `size` bytes of a COPY_SRC buffer at src_offset -> a COPY_DST buffer at dst_offset (M3 3.5 signature, early for
       1.7b: storage buffer contents). Buffers distinct; offsets + size % 4; size > 0; both ranges inside their buffer
       (overflow-checked); else INVALID_ARG. Outside rendering. */
    RhiftStatus (*cmd_copy_buffer)(RhiftInstance instance, RhiftCommandList list, RhiftBuffer src, uint64_t src_offset,
                                   RhiftBuffer dst, uint64_t dst_offset, uint64_t size);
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
RHIFT_STATIC_ASSERT(sizeof(RhiftTexture) == 8 && RHIFT_ALIGNOF(RhiftTexture) == 8, "RhiftTexture layout");
RHIFT_STATIC_ASSERT(offsetof(RhiftTexture, v) == 0 && sizeof(((RhiftTexture *)0)->v) == 8, "RhiftTexture.v");
RHIFT_STATIC_ASSERT(sizeof(RhiftTextureView) == 8 && RHIFT_ALIGNOF(RhiftTextureView) == 8, "RhiftTextureView layout");
RHIFT_STATIC_ASSERT(offsetof(RhiftTextureView, v) == 0 && sizeof(((RhiftTextureView *)0)->v) == 8, "RhiftTextureView.v");
RHIFT_STATIC_ASSERT(sizeof(RhiftPipelineLayout) == 8 && RHIFT_ALIGNOF(RhiftPipelineLayout) == 8, "RhiftPipelineLayout layout");
RHIFT_STATIC_ASSERT(offsetof(RhiftPipelineLayout, v) == 0 && sizeof(((RhiftPipelineLayout *)0)->v) == 8, "RhiftPipelineLayout.v");
RHIFT_STATIC_ASSERT(sizeof(RhiftPipeline) == 8 && RHIFT_ALIGNOF(RhiftPipeline) == 8, "RhiftPipeline layout");
RHIFT_STATIC_ASSERT(offsetof(RhiftPipeline, v) == 0 && sizeof(((RhiftPipeline *)0)->v) == 8, "RhiftPipeline.v");
RHIFT_STATIC_ASSERT(sizeof(RhiftCommandPool) == 8 && RHIFT_ALIGNOF(RhiftCommandPool) == 8, "RhiftCommandPool layout");
RHIFT_STATIC_ASSERT(offsetof(RhiftCommandPool, v) == 0 && sizeof(((RhiftCommandPool *)0)->v) == 8, "RhiftCommandPool.v");
RHIFT_STATIC_ASSERT(sizeof(RhiftSampler) == 8 && RHIFT_ALIGNOF(RhiftSampler) == 8, "RhiftSampler layout");
RHIFT_STATIC_ASSERT(offsetof(RhiftSampler, v) == 0 && sizeof(((RhiftSampler *)0)->v) == 8, "RhiftSampler.v");
RHIFT_STATIC_ASSERT(sizeof(RhiftBindGroup) == 8 && RHIFT_ALIGNOF(RhiftBindGroup) == 8, "RhiftBindGroup layout");
RHIFT_STATIC_ASSERT(offsetof(RhiftBindGroup, v) == 0 && sizeof(((RhiftBindGroup *)0)->v) == 8, "RhiftBindGroup.v");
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
RHIFT_STATIC_ASSERT(sizeof(RhiftDeviceDesc) == 48 && RHIFT_ALIGNOF(RhiftDeviceDesc) == 8, "RhiftDeviceDesc layout");
RHIFT_STATIC_ASSERT(offsetof(RhiftDeviceDesc, size) == 0 && sizeof(((RhiftDeviceDesc *)0)->size) == 4, "RhiftDeviceDesc.size");
RHIFT_STATIC_ASSERT(offsetof(RhiftDeviceDesc, flags) == 4 && sizeof(((RhiftDeviceDesc *)0)->flags) == 4, "RhiftDeviceDesc.flags");
RHIFT_STATIC_ASSERT(offsetof(RhiftDeviceDesc, features) == 8 && sizeof(((RhiftDeviceDesc *)0)->features) == 8, "RhiftDeviceDesc.features");
RHIFT_STATIC_ASSERT(offsetof(RhiftDeviceDesc, frames_in_flight) == 16 && sizeof(((RhiftDeviceDesc *)0)->frames_in_flight) == 4, "RhiftDeviceDesc.frames_in_flight");
RHIFT_STATIC_ASSERT(offsetof(RhiftDeviceDesc, reserved0) == 20 && sizeof(((RhiftDeviceDesc *)0)->reserved0) == 4, "RhiftDeviceDesc.reserved0");
RHIFT_STATIC_ASSERT(offsetof(RhiftDeviceDesc, adapter_index) == 24 && sizeof(((RhiftDeviceDesc *)0)->adapter_index) == 4, "RhiftDeviceDesc.adapter_index");
RHIFT_STATIC_ASSERT(offsetof(RhiftDeviceDesc, mode) == 28 && sizeof(((RhiftDeviceDesc *)0)->mode) == 4, "RhiftDeviceDesc.mode");
RHIFT_STATIC_ASSERT(offsetof(RhiftDeviceDesc, memory_strategy) == 32 && sizeof(((RhiftDeviceDesc *)0)->memory_strategy) == 4, "RhiftDeviceDesc.memory_strategy");
RHIFT_STATIC_ASSERT(offsetof(RhiftDeviceDesc, reserved1) == 36 && sizeof(((RhiftDeviceDesc *)0)->reserved1) == 4, "RhiftDeviceDesc.reserved1");
RHIFT_STATIC_ASSERT(offsetof(RhiftDeviceDesc, descriptor_capacity) == 40 && sizeof(((RhiftDeviceDesc *)0)->descriptor_capacity) == 4, "RhiftDeviceDesc.descriptor_capacity");
RHIFT_STATIC_ASSERT(offsetof(RhiftDeviceDesc, sampler_capacity) == 44 && sizeof(((RhiftDeviceDesc *)0)->sampler_capacity) == 4, "RhiftDeviceDesc.sampler_capacity");
RHIFT_STATIC_ASSERT(sizeof(RhiftDeviceCaps) == 64 && RHIFT_ALIGNOF(RhiftDeviceCaps) == 4, "RhiftDeviceCaps layout");
RHIFT_STATIC_ASSERT(offsetof(RhiftDeviceCaps, size) == 0 && sizeof(((RhiftDeviceCaps *)0)->size) == 4, "RhiftDeviceCaps.size");
RHIFT_STATIC_ASSERT(offsetof(RhiftDeviceCaps, max_texture_2d) == 4 && sizeof(((RhiftDeviceCaps *)0)->max_texture_2d) == 4, "RhiftDeviceCaps.max_texture_2d");
RHIFT_STATIC_ASSERT(offsetof(RhiftDeviceCaps, max_push_bytes) == 8 && sizeof(((RhiftDeviceCaps *)0)->max_push_bytes) == 4, "RhiftDeviceCaps.max_push_bytes");
RHIFT_STATIC_ASSERT(offsetof(RhiftDeviceCaps, uniform_offset_align) == 12 && sizeof(((RhiftDeviceCaps *)0)->uniform_offset_align) == 4, "RhiftDeviceCaps.uniform_offset_align");
RHIFT_STATIC_ASSERT(offsetof(RhiftDeviceCaps, copy_row_pitch_align) == 16 && sizeof(((RhiftDeviceCaps *)0)->copy_row_pitch_align) == 4, "RhiftDeviceCaps.copy_row_pitch_align");
RHIFT_STATIC_ASSERT(offsetof(RhiftDeviceCaps, copy_offset_align) == 20 && sizeof(((RhiftDeviceCaps *)0)->copy_offset_align) == 4, "RhiftDeviceCaps.copy_offset_align");
RHIFT_STATIC_ASSERT(offsetof(RhiftDeviceCaps, max_color_attachments) == 24 && sizeof(((RhiftDeviceCaps *)0)->max_color_attachments) == 4, "RhiftDeviceCaps.max_color_attachments");
RHIFT_STATIC_ASSERT(offsetof(RhiftDeviceCaps, storage_offset_align) == 28 && sizeof(((RhiftDeviceCaps *)0)->storage_offset_align) == 4, "RhiftDeviceCaps.storage_offset_align");
RHIFT_STATIC_ASSERT(offsetof(RhiftDeviceCaps, flags) == 32 && sizeof(((RhiftDeviceCaps *)0)->flags) == 4, "RhiftDeviceCaps.flags");
RHIFT_STATIC_ASSERT(offsetof(RhiftDeviceCaps, max_dynamic_uniform_buffers) == 36 && sizeof(((RhiftDeviceCaps *)0)->max_dynamic_uniform_buffers) == 4, "RhiftDeviceCaps.max_dynamic_uniform_buffers");
RHIFT_STATIC_ASSERT(offsetof(RhiftDeviceCaps, max_memory_allocations) == 40 && sizeof(((RhiftDeviceCaps *)0)->max_memory_allocations) == 4, "RhiftDeviceCaps.max_memory_allocations");
RHIFT_STATIC_ASSERT(offsetof(RhiftDeviceCaps, descriptor_capacity) == 44 && sizeof(((RhiftDeviceCaps *)0)->descriptor_capacity) == 4, "RhiftDeviceCaps.descriptor_capacity");
RHIFT_STATIC_ASSERT(offsetof(RhiftDeviceCaps, sampler_capacity) == 48 && sizeof(((RhiftDeviceCaps *)0)->sampler_capacity) == 4, "RhiftDeviceCaps.sampler_capacity");
RHIFT_STATIC_ASSERT(offsetof(RhiftDeviceCaps, max_pool_lists) == 52 && sizeof(((RhiftDeviceCaps *)0)->max_pool_lists) == 4, "RhiftDeviceCaps.max_pool_lists");
RHIFT_STATIC_ASSERT(offsetof(RhiftDeviceCaps, max_list_objects) == 56 && sizeof(((RhiftDeviceCaps *)0)->max_list_objects) == 4, "RhiftDeviceCaps.max_list_objects");
RHIFT_STATIC_ASSERT(offsetof(RhiftDeviceCaps, reserved0) == 60 && sizeof(((RhiftDeviceCaps *)0)->reserved0) == 4, "RhiftDeviceCaps.reserved0");
RHIFT_STATIC_ASSERT(sizeof(RhiftBufferDesc) == 24 && RHIFT_ALIGNOF(RhiftBufferDesc) == 8, "RhiftBufferDesc layout");
RHIFT_STATIC_ASSERT(offsetof(RhiftBufferDesc, size) == 0 && sizeof(((RhiftBufferDesc *)0)->size) == 4, "RhiftBufferDesc.size");
RHIFT_STATIC_ASSERT(offsetof(RhiftBufferDesc, usage) == 4 && sizeof(((RhiftBufferDesc *)0)->usage) == 4, "RhiftBufferDesc.usage");
RHIFT_STATIC_ASSERT(offsetof(RhiftBufferDesc, byte_size) == 8 && sizeof(((RhiftBufferDesc *)0)->byte_size) == 8, "RhiftBufferDesc.byte_size");
RHIFT_STATIC_ASSERT(offsetof(RhiftBufferDesc, memory) == 16 && sizeof(((RhiftBufferDesc *)0)->memory) == 4, "RhiftBufferDesc.memory");
RHIFT_STATIC_ASSERT(offsetof(RhiftBufferDesc, flags) == 20 && sizeof(((RhiftBufferDesc *)0)->flags) == 4, "RhiftBufferDesc.flags");
RHIFT_STATIC_ASSERT(sizeof(RhiftTextureDesc) == 88 && RHIFT_ALIGNOF(RhiftTextureDesc) == 4, "RhiftTextureDesc layout");
RHIFT_STATIC_ASSERT(offsetof(RhiftTextureDesc, size) == 0 && sizeof(((RhiftTextureDesc *)0)->size) == 4, "RhiftTextureDesc.size");
RHIFT_STATIC_ASSERT(offsetof(RhiftTextureDesc, flags) == 4 && sizeof(((RhiftTextureDesc *)0)->flags) == 4, "RhiftTextureDesc.flags");
RHIFT_STATIC_ASSERT(offsetof(RhiftTextureDesc, dim) == 8 && sizeof(((RhiftTextureDesc *)0)->dim) == 4, "RhiftTextureDesc.dim");
RHIFT_STATIC_ASSERT(offsetof(RhiftTextureDesc, format) == 12 && sizeof(((RhiftTextureDesc *)0)->format) == 4, "RhiftTextureDesc.format");
RHIFT_STATIC_ASSERT(offsetof(RhiftTextureDesc, usage) == 16 && sizeof(((RhiftTextureDesc *)0)->usage) == 4, "RhiftTextureDesc.usage");
RHIFT_STATIC_ASSERT(offsetof(RhiftTextureDesc, width) == 20 && sizeof(((RhiftTextureDesc *)0)->width) == 4, "RhiftTextureDesc.width");
RHIFT_STATIC_ASSERT(offsetof(RhiftTextureDesc, height) == 24 && sizeof(((RhiftTextureDesc *)0)->height) == 4, "RhiftTextureDesc.height");
RHIFT_STATIC_ASSERT(offsetof(RhiftTextureDesc, depth_or_layers) == 28 && sizeof(((RhiftTextureDesc *)0)->depth_or_layers) == 4, "RhiftTextureDesc.depth_or_layers");
RHIFT_STATIC_ASSERT(offsetof(RhiftTextureDesc, mip_count) == 32 && sizeof(((RhiftTextureDesc *)0)->mip_count) == 4, "RhiftTextureDesc.mip_count");
RHIFT_STATIC_ASSERT(offsetof(RhiftTextureDesc, sample_count) == 36 && sizeof(((RhiftTextureDesc *)0)->sample_count) == 4, "RhiftTextureDesc.sample_count");
RHIFT_STATIC_ASSERT(offsetof(RhiftTextureDesc, memory) == 40 && sizeof(((RhiftTextureDesc *)0)->memory) == 4, "RhiftTextureDesc.memory");
RHIFT_STATIC_ASSERT(offsetof(RhiftTextureDesc, reserved0) == 44 && sizeof(((RhiftTextureDesc *)0)->reserved0) == 4, "RhiftTextureDesc.reserved0");
RHIFT_STATIC_ASSERT(offsetof(RhiftTextureDesc, view_formats) == 48 && sizeof(((RhiftTextureDesc *)0)->view_formats) == 16, "RhiftTextureDesc.view_formats");
RHIFT_STATIC_ASSERT(offsetof(RhiftTextureDesc, clear_color) == 64 && sizeof(((RhiftTextureDesc *)0)->clear_color) == 16, "RhiftTextureDesc.clear_color");
RHIFT_STATIC_ASSERT(offsetof(RhiftTextureDesc, clear_depth) == 80 && sizeof(((RhiftTextureDesc *)0)->clear_depth) == 4, "RhiftTextureDesc.clear_depth");
RHIFT_STATIC_ASSERT(offsetof(RhiftTextureDesc, clear_stencil) == 84 && sizeof(((RhiftTextureDesc *)0)->clear_stencil) == 4, "RhiftTextureDesc.clear_stencil");
RHIFT_STATIC_ASSERT(sizeof(RhiftTextureViewDesc) == 24 && RHIFT_ALIGNOF(RhiftTextureViewDesc) == 4, "RhiftTextureViewDesc layout");
RHIFT_STATIC_ASSERT(offsetof(RhiftTextureViewDesc, size) == 0 && sizeof(((RhiftTextureViewDesc *)0)->size) == 4, "RhiftTextureViewDesc.size");
RHIFT_STATIC_ASSERT(offsetof(RhiftTextureViewDesc, flags) == 4 && sizeof(((RhiftTextureViewDesc *)0)->flags) == 4, "RhiftTextureViewDesc.flags");
RHIFT_STATIC_ASSERT(offsetof(RhiftTextureViewDesc, format) == 8 && sizeof(((RhiftTextureViewDesc *)0)->format) == 4, "RhiftTextureViewDesc.format");
RHIFT_STATIC_ASSERT(offsetof(RhiftTextureViewDesc, mip_base) == 12 && sizeof(((RhiftTextureViewDesc *)0)->mip_base) == 4, "RhiftTextureViewDesc.mip_base");
RHIFT_STATIC_ASSERT(offsetof(RhiftTextureViewDesc, mip_count) == 16 && sizeof(((RhiftTextureViewDesc *)0)->mip_count) == 4, "RhiftTextureViewDesc.mip_count");
RHIFT_STATIC_ASSERT(offsetof(RhiftTextureViewDesc, reserved0) == 20 && sizeof(((RhiftTextureViewDesc *)0)->reserved0) == 4, "RhiftTextureViewDesc.reserved0");
RHIFT_STATIC_ASSERT(sizeof(RhiftCommandPoolDesc) == 20 && RHIFT_ALIGNOF(RhiftCommandPoolDesc) == 4, "RhiftCommandPoolDesc layout");
RHIFT_STATIC_ASSERT(offsetof(RhiftCommandPoolDesc, size) == 0 && sizeof(((RhiftCommandPoolDesc *)0)->size) == 4, "RhiftCommandPoolDesc.size");
RHIFT_STATIC_ASSERT(offsetof(RhiftCommandPoolDesc, flags) == 4 && sizeof(((RhiftCommandPoolDesc *)0)->flags) == 4, "RhiftCommandPoolDesc.flags");
RHIFT_STATIC_ASSERT(offsetof(RhiftCommandPoolDesc, queue_type) == 8 && sizeof(((RhiftCommandPoolDesc *)0)->queue_type) == 4, "RhiftCommandPoolDesc.queue_type");
RHIFT_STATIC_ASSERT(offsetof(RhiftCommandPoolDesc, max_lists) == 12 && sizeof(((RhiftCommandPoolDesc *)0)->max_lists) == 4, "RhiftCommandPoolDesc.max_lists");
RHIFT_STATIC_ASSERT(offsetof(RhiftCommandPoolDesc, max_list_objects) == 16 && sizeof(((RhiftCommandPoolDesc *)0)->max_list_objects) == 4, "RhiftCommandPoolDesc.max_list_objects");
RHIFT_STATIC_ASSERT(sizeof(RhiftCommandListDesc) == 8 && RHIFT_ALIGNOF(RhiftCommandListDesc) == 4, "RhiftCommandListDesc layout");
RHIFT_STATIC_ASSERT(offsetof(RhiftCommandListDesc, size) == 0 && sizeof(((RhiftCommandListDesc *)0)->size) == 4, "RhiftCommandListDesc.size");
RHIFT_STATIC_ASSERT(offsetof(RhiftCommandListDesc, flags) == 4 && sizeof(((RhiftCommandListDesc *)0)->flags) == 4, "RhiftCommandListDesc.flags");
RHIFT_STATIC_ASSERT(sizeof(RhiftFenceOp) == 24 && RHIFT_ALIGNOF(RhiftFenceOp) == 8, "RhiftFenceOp layout");
RHIFT_STATIC_ASSERT(offsetof(RhiftFenceOp, fence) == 0 && sizeof(((RhiftFenceOp *)0)->fence) == 8, "RhiftFenceOp.fence");
RHIFT_STATIC_ASSERT(offsetof(RhiftFenceOp, value) == 8 && sizeof(((RhiftFenceOp *)0)->value) == 8, "RhiftFenceOp.value");
RHIFT_STATIC_ASSERT(offsetof(RhiftFenceOp, stages) == 16 && sizeof(((RhiftFenceOp *)0)->stages) == 4, "RhiftFenceOp.stages");
RHIFT_STATIC_ASSERT(offsetof(RhiftFenceOp, reserved0) == 20 && sizeof(((RhiftFenceOp *)0)->reserved0) == 4, "RhiftFenceOp.reserved0");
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
RHIFT_STATIC_ASSERT(sizeof(RhiftLayoutBinding) == 64 && RHIFT_ALIGNOF(RhiftLayoutBinding) == 4, "RhiftLayoutBinding layout");
RHIFT_STATIC_ASSERT(offsetof(RhiftLayoutBinding, binding) == 0 && sizeof(((RhiftLayoutBinding *)0)->binding) == 4, "RhiftLayoutBinding.binding");
RHIFT_STATIC_ASSERT(offsetof(RhiftLayoutBinding, kind) == 4 && sizeof(((RhiftLayoutBinding *)0)->kind) == 4, "RhiftLayoutBinding.kind");
RHIFT_STATIC_ASSERT(offsetof(RhiftLayoutBinding, flags) == 8 && sizeof(((RhiftLayoutBinding *)0)->flags) == 4, "RhiftLayoutBinding.flags");
RHIFT_STATIC_ASSERT(offsetof(RhiftLayoutBinding, shape) == 12 && sizeof(((RhiftLayoutBinding *)0)->shape) == 4, "RhiftLayoutBinding.shape");
RHIFT_STATIC_ASSERT(offsetof(RhiftLayoutBinding, texel) == 16 && sizeof(((RhiftLayoutBinding *)0)->texel) == 4, "RhiftLayoutBinding.texel");
RHIFT_STATIC_ASSERT(offsetof(RhiftLayoutBinding, texel_components) == 20 && sizeof(((RhiftLayoutBinding *)0)->texel_components) == 4, "RhiftLayoutBinding.texel_components");
RHIFT_STATIC_ASSERT(offsetof(RhiftLayoutBinding, access) == 24 && sizeof(((RhiftLayoutBinding *)0)->access) == 4, "RhiftLayoutBinding.access");
RHIFT_STATIC_ASSERT(offsetof(RhiftLayoutBinding, stride) == 28 && sizeof(((RhiftLayoutBinding *)0)->stride) == 4, "RhiftLayoutBinding.stride");
RHIFT_STATIC_ASSERT(offsetof(RhiftLayoutBinding, filter) == 32 && sizeof(((RhiftLayoutBinding *)0)->filter) == 4, "RhiftLayoutBinding.filter");
RHIFT_STATIC_ASSERT(offsetof(RhiftLayoutBinding, address) == 36 && sizeof(((RhiftLayoutBinding *)0)->address) == 4, "RhiftLayoutBinding.address");
RHIFT_STATIC_ASSERT(offsetof(RhiftLayoutBinding, format) == 40 && sizeof(((RhiftLayoutBinding *)0)->format) == 4, "RhiftLayoutBinding.format");
RHIFT_STATIC_ASSERT(offsetof(RhiftLayoutBinding, compare) == 44 && sizeof(((RhiftLayoutBinding *)0)->compare) == 4, "RhiftLayoutBinding.compare");
RHIFT_STATIC_ASSERT(offsetof(RhiftLayoutBinding, max_anisotropy) == 48 && sizeof(((RhiftLayoutBinding *)0)->max_anisotropy) == 4, "RhiftLayoutBinding.max_anisotropy");
RHIFT_STATIC_ASSERT(offsetof(RhiftLayoutBinding, count) == 52 && sizeof(((RhiftLayoutBinding *)0)->count) == 4, "RhiftLayoutBinding.count");
RHIFT_STATIC_ASSERT(offsetof(RhiftLayoutBinding, stages) == 56 && sizeof(((RhiftLayoutBinding *)0)->stages) == 4, "RhiftLayoutBinding.stages");
RHIFT_STATIC_ASSERT(offsetof(RhiftLayoutBinding, reserved0) == 60 && sizeof(((RhiftLayoutBinding *)0)->reserved0) == 4, "RhiftLayoutBinding.reserved0");
RHIFT_STATIC_ASSERT(sizeof(RhiftLayoutSet) == 24 && RHIFT_ALIGNOF(RhiftLayoutSet) == 8, "RhiftLayoutSet layout");
RHIFT_STATIC_ASSERT(offsetof(RhiftLayoutSet, set) == 0 && sizeof(((RhiftLayoutSet *)0)->set) == 4, "RhiftLayoutSet.set");
RHIFT_STATIC_ASSERT(offsetof(RhiftLayoutSet, binding_count) == 4 && sizeof(((RhiftLayoutSet *)0)->binding_count) == 4, "RhiftLayoutSet.binding_count");
RHIFT_STATIC_ASSERT(offsetof(RhiftLayoutSet, bindings) == 8 && sizeof(((RhiftLayoutSet *)0)->bindings) == 8, "RhiftLayoutSet.bindings");
RHIFT_STATIC_ASSERT(offsetof(RhiftLayoutSet, flags) == 16 && sizeof(((RhiftLayoutSet *)0)->flags) == 4, "RhiftLayoutSet.flags");
RHIFT_STATIC_ASSERT(offsetof(RhiftLayoutSet, reserved0) == 20 && sizeof(((RhiftLayoutSet *)0)->reserved0) == 4, "RhiftLayoutSet.reserved0");
RHIFT_STATIC_ASSERT(sizeof(RhiftPushConstantsDesc) == 16 && RHIFT_ALIGNOF(RhiftPushConstantsDesc) == 4, "RhiftPushConstantsDesc layout");
RHIFT_STATIC_ASSERT(offsetof(RhiftPushConstantsDesc, size) == 0 && sizeof(((RhiftPushConstantsDesc *)0)->size) == 4, "RhiftPushConstantsDesc.size");
RHIFT_STATIC_ASSERT(offsetof(RhiftPushConstantsDesc, d3d_space) == 4 && sizeof(((RhiftPushConstantsDesc *)0)->d3d_space) == 4, "RhiftPushConstantsDesc.d3d_space");
RHIFT_STATIC_ASSERT(offsetof(RhiftPushConstantsDesc, d3d_register) == 8 && sizeof(((RhiftPushConstantsDesc *)0)->d3d_register) == 4, "RhiftPushConstantsDesc.d3d_register");
RHIFT_STATIC_ASSERT(offsetof(RhiftPushConstantsDesc, reserved0) == 12 && sizeof(((RhiftPushConstantsDesc *)0)->reserved0) == 4, "RhiftPushConstantsDesc.reserved0");
RHIFT_STATIC_ASSERT(sizeof(RhiftPipelineLayoutDesc) == 32 && RHIFT_ALIGNOF(RhiftPipelineLayoutDesc) == 8, "RhiftPipelineLayoutDesc layout");
RHIFT_STATIC_ASSERT(offsetof(RhiftPipelineLayoutDesc, size) == 0 && sizeof(((RhiftPipelineLayoutDesc *)0)->size) == 4, "RhiftPipelineLayoutDesc.size");
RHIFT_STATIC_ASSERT(offsetof(RhiftPipelineLayoutDesc, flags) == 4 && sizeof(((RhiftPipelineLayoutDesc *)0)->flags) == 4, "RhiftPipelineLayoutDesc.flags");
RHIFT_STATIC_ASSERT(offsetof(RhiftPipelineLayoutDesc, push) == 8 && sizeof(((RhiftPipelineLayoutDesc *)0)->push) == 8, "RhiftPipelineLayoutDesc.push");
RHIFT_STATIC_ASSERT(offsetof(RhiftPipelineLayoutDesc, sets) == 16 && sizeof(((RhiftPipelineLayoutDesc *)0)->sets) == 8, "RhiftPipelineLayoutDesc.sets");
RHIFT_STATIC_ASSERT(offsetof(RhiftPipelineLayoutDesc, set_count) == 24 && sizeof(((RhiftPipelineLayoutDesc *)0)->set_count) == 4, "RhiftPipelineLayoutDesc.set_count");
RHIFT_STATIC_ASSERT(offsetof(RhiftPipelineLayoutDesc, reserved0) == 28 && sizeof(((RhiftPipelineLayoutDesc *)0)->reserved0) == 4, "RhiftPipelineLayoutDesc.reserved0");
RHIFT_STATIC_ASSERT(sizeof(RhiftSamplerDesc) == 32 && RHIFT_ALIGNOF(RhiftSamplerDesc) == 4, "RhiftSamplerDesc layout");
RHIFT_STATIC_ASSERT(offsetof(RhiftSamplerDesc, size) == 0 && sizeof(((RhiftSamplerDesc *)0)->size) == 4, "RhiftSamplerDesc.size");
RHIFT_STATIC_ASSERT(offsetof(RhiftSamplerDesc, flags) == 4 && sizeof(((RhiftSamplerDesc *)0)->flags) == 4, "RhiftSamplerDesc.flags");
RHIFT_STATIC_ASSERT(offsetof(RhiftSamplerDesc, mag_filter) == 8 && sizeof(((RhiftSamplerDesc *)0)->mag_filter) == 4, "RhiftSamplerDesc.mag_filter");
RHIFT_STATIC_ASSERT(offsetof(RhiftSamplerDesc, min_filter) == 12 && sizeof(((RhiftSamplerDesc *)0)->min_filter) == 4, "RhiftSamplerDesc.min_filter");
RHIFT_STATIC_ASSERT(offsetof(RhiftSamplerDesc, mip_filter) == 16 && sizeof(((RhiftSamplerDesc *)0)->mip_filter) == 4, "RhiftSamplerDesc.mip_filter");
RHIFT_STATIC_ASSERT(offsetof(RhiftSamplerDesc, address_u) == 20 && sizeof(((RhiftSamplerDesc *)0)->address_u) == 4, "RhiftSamplerDesc.address_u");
RHIFT_STATIC_ASSERT(offsetof(RhiftSamplerDesc, address_v) == 24 && sizeof(((RhiftSamplerDesc *)0)->address_v) == 4, "RhiftSamplerDesc.address_v");
RHIFT_STATIC_ASSERT(offsetof(RhiftSamplerDesc, address_w) == 28 && sizeof(((RhiftSamplerDesc *)0)->address_w) == 4, "RhiftSamplerDesc.address_w");
RHIFT_STATIC_ASSERT(sizeof(RhiftBindEntry) == 40 && RHIFT_ALIGNOF(RhiftBindEntry) == 8, "RhiftBindEntry layout");
RHIFT_STATIC_ASSERT(offsetof(RhiftBindEntry, binding) == 0 && sizeof(((RhiftBindEntry *)0)->binding) == 4, "RhiftBindEntry.binding");
RHIFT_STATIC_ASSERT(offsetof(RhiftBindEntry, array_index) == 4 && sizeof(((RhiftBindEntry *)0)->array_index) == 4, "RhiftBindEntry.array_index");
RHIFT_STATIC_ASSERT(offsetof(RhiftBindEntry, handle) == 8 && sizeof(((RhiftBindEntry *)0)->handle) == 8, "RhiftBindEntry.handle");
RHIFT_STATIC_ASSERT(offsetof(RhiftBindEntry, offset) == 16 && sizeof(((RhiftBindEntry *)0)->offset) == 8, "RhiftBindEntry.offset");
RHIFT_STATIC_ASSERT(offsetof(RhiftBindEntry, range) == 24 && sizeof(((RhiftBindEntry *)0)->range) == 8, "RhiftBindEntry.range");
RHIFT_STATIC_ASSERT(offsetof(RhiftBindEntry, reserved0) == 32 && sizeof(((RhiftBindEntry *)0)->reserved0) == 4, "RhiftBindEntry.reserved0");
RHIFT_STATIC_ASSERT(offsetof(RhiftBindEntry, reserved1) == 36 && sizeof(((RhiftBindEntry *)0)->reserved1) == 4, "RhiftBindEntry.reserved1");
RHIFT_STATIC_ASSERT(sizeof(RhiftBindGroupDesc) == 40 && RHIFT_ALIGNOF(RhiftBindGroupDesc) == 8, "RhiftBindGroupDesc layout");
RHIFT_STATIC_ASSERT(offsetof(RhiftBindGroupDesc, size) == 0 && sizeof(((RhiftBindGroupDesc *)0)->size) == 4, "RhiftBindGroupDesc.size");
RHIFT_STATIC_ASSERT(offsetof(RhiftBindGroupDesc, flags) == 4 && sizeof(((RhiftBindGroupDesc *)0)->flags) == 4, "RhiftBindGroupDesc.flags");
RHIFT_STATIC_ASSERT(offsetof(RhiftBindGroupDesc, layout) == 8 && sizeof(((RhiftBindGroupDesc *)0)->layout) == 8, "RhiftBindGroupDesc.layout");
RHIFT_STATIC_ASSERT(offsetof(RhiftBindGroupDesc, set) == 16 && sizeof(((RhiftBindGroupDesc *)0)->set) == 4, "RhiftBindGroupDesc.set");
RHIFT_STATIC_ASSERT(offsetof(RhiftBindGroupDesc, entry_count) == 20 && sizeof(((RhiftBindGroupDesc *)0)->entry_count) == 4, "RhiftBindGroupDesc.entry_count");
RHIFT_STATIC_ASSERT(offsetof(RhiftBindGroupDesc, entries) == 24 && sizeof(((RhiftBindGroupDesc *)0)->entries) == 8, "RhiftBindGroupDesc.entries");
RHIFT_STATIC_ASSERT(offsetof(RhiftBindGroupDesc, reserved0) == 32 && sizeof(((RhiftBindGroupDesc *)0)->reserved0) == 8, "RhiftBindGroupDesc.reserved0");
RHIFT_STATIC_ASSERT(sizeof(RhiftShaderBlob) == 24 && RHIFT_ALIGNOF(RhiftShaderBlob) == 8, "RhiftShaderBlob layout");
RHIFT_STATIC_ASSERT(offsetof(RhiftShaderBlob, bytes) == 0 && sizeof(((RhiftShaderBlob *)0)->bytes) == 8, "RhiftShaderBlob.bytes");
RHIFT_STATIC_ASSERT(offsetof(RhiftShaderBlob, byte_size) == 8 && sizeof(((RhiftShaderBlob *)0)->byte_size) == 8, "RhiftShaderBlob.byte_size");
RHIFT_STATIC_ASSERT(offsetof(RhiftShaderBlob, entry) == 16 && sizeof(((RhiftShaderBlob *)0)->entry) == 8, "RhiftShaderBlob.entry");
RHIFT_STATIC_ASSERT(sizeof(RhiftVertexStream) == 12 && RHIFT_ALIGNOF(RhiftVertexStream) == 4, "RhiftVertexStream layout");
RHIFT_STATIC_ASSERT(offsetof(RhiftVertexStream, stride) == 0 && sizeof(((RhiftVertexStream *)0)->stride) == 4, "RhiftVertexStream.stride");
RHIFT_STATIC_ASSERT(offsetof(RhiftVertexStream, per_instance) == 4 && sizeof(((RhiftVertexStream *)0)->per_instance) == 4, "RhiftVertexStream.per_instance");
RHIFT_STATIC_ASSERT(offsetof(RhiftVertexStream, reserved0) == 8 && sizeof(((RhiftVertexStream *)0)->reserved0) == 4, "RhiftVertexStream.reserved0");
RHIFT_STATIC_ASSERT(sizeof(RhiftVertexAttr) == 32 && RHIFT_ALIGNOF(RhiftVertexAttr) == 8, "RhiftVertexAttr layout");
RHIFT_STATIC_ASSERT(offsetof(RhiftVertexAttr, location) == 0 && sizeof(((RhiftVertexAttr *)0)->location) == 4, "RhiftVertexAttr.location");
RHIFT_STATIC_ASSERT(offsetof(RhiftVertexAttr, semantic_index) == 4 && sizeof(((RhiftVertexAttr *)0)->semantic_index) == 4, "RhiftVertexAttr.semantic_index");
RHIFT_STATIC_ASSERT(offsetof(RhiftVertexAttr, semantic) == 8 && sizeof(((RhiftVertexAttr *)0)->semantic) == 8, "RhiftVertexAttr.semantic");
RHIFT_STATIC_ASSERT(offsetof(RhiftVertexAttr, format) == 16 && sizeof(((RhiftVertexAttr *)0)->format) == 4, "RhiftVertexAttr.format");
RHIFT_STATIC_ASSERT(offsetof(RhiftVertexAttr, offset) == 20 && sizeof(((RhiftVertexAttr *)0)->offset) == 4, "RhiftVertexAttr.offset");
RHIFT_STATIC_ASSERT(offsetof(RhiftVertexAttr, stream) == 24 && sizeof(((RhiftVertexAttr *)0)->stream) == 4, "RhiftVertexAttr.stream");
RHIFT_STATIC_ASSERT(offsetof(RhiftVertexAttr, reserved0) == 28 && sizeof(((RhiftVertexAttr *)0)->reserved0) == 4, "RhiftVertexAttr.reserved0");
RHIFT_STATIC_ASSERT(sizeof(RhiftColorTarget) == 40 && RHIFT_ALIGNOF(RhiftColorTarget) == 4, "RhiftColorTarget layout");
RHIFT_STATIC_ASSERT(offsetof(RhiftColorTarget, format) == 0 && sizeof(((RhiftColorTarget *)0)->format) == 4, "RhiftColorTarget.format");
RHIFT_STATIC_ASSERT(offsetof(RhiftColorTarget, blend) == 4 && sizeof(((RhiftColorTarget *)0)->blend) == 4, "RhiftColorTarget.blend");
RHIFT_STATIC_ASSERT(offsetof(RhiftColorTarget, src_color) == 8 && sizeof(((RhiftColorTarget *)0)->src_color) == 4, "RhiftColorTarget.src_color");
RHIFT_STATIC_ASSERT(offsetof(RhiftColorTarget, dst_color) == 12 && sizeof(((RhiftColorTarget *)0)->dst_color) == 4, "RhiftColorTarget.dst_color");
RHIFT_STATIC_ASSERT(offsetof(RhiftColorTarget, color_op) == 16 && sizeof(((RhiftColorTarget *)0)->color_op) == 4, "RhiftColorTarget.color_op");
RHIFT_STATIC_ASSERT(offsetof(RhiftColorTarget, src_alpha) == 20 && sizeof(((RhiftColorTarget *)0)->src_alpha) == 4, "RhiftColorTarget.src_alpha");
RHIFT_STATIC_ASSERT(offsetof(RhiftColorTarget, dst_alpha) == 24 && sizeof(((RhiftColorTarget *)0)->dst_alpha) == 4, "RhiftColorTarget.dst_alpha");
RHIFT_STATIC_ASSERT(offsetof(RhiftColorTarget, alpha_op) == 28 && sizeof(((RhiftColorTarget *)0)->alpha_op) == 4, "RhiftColorTarget.alpha_op");
RHIFT_STATIC_ASSERT(offsetof(RhiftColorTarget, write_disable) == 32 && sizeof(((RhiftColorTarget *)0)->write_disable) == 4, "RhiftColorTarget.write_disable");
RHIFT_STATIC_ASSERT(offsetof(RhiftColorTarget, reserved0) == 36 && sizeof(((RhiftColorTarget *)0)->reserved0) == 4, "RhiftColorTarget.reserved0");
RHIFT_STATIC_ASSERT(sizeof(RhiftGraphicsPipelineDesc) == 440 && RHIFT_ALIGNOF(RhiftGraphicsPipelineDesc) == 8, "RhiftGraphicsPipelineDesc layout");
RHIFT_STATIC_ASSERT(offsetof(RhiftGraphicsPipelineDesc, size) == 0 && sizeof(((RhiftGraphicsPipelineDesc *)0)->size) == 4, "RhiftGraphicsPipelineDesc.size");
RHIFT_STATIC_ASSERT(offsetof(RhiftGraphicsPipelineDesc, flags) == 4 && sizeof(((RhiftGraphicsPipelineDesc *)0)->flags) == 4, "RhiftGraphicsPipelineDesc.flags");
RHIFT_STATIC_ASSERT(offsetof(RhiftGraphicsPipelineDesc, layout) == 8 && sizeof(((RhiftGraphicsPipelineDesc *)0)->layout) == 8, "RhiftGraphicsPipelineDesc.layout");
RHIFT_STATIC_ASSERT(offsetof(RhiftGraphicsPipelineDesc, vertex) == 16 && sizeof(((RhiftGraphicsPipelineDesc *)0)->vertex) == 24, "RhiftGraphicsPipelineDesc.vertex");
RHIFT_STATIC_ASSERT(offsetof(RhiftGraphicsPipelineDesc, fragment) == 40 && sizeof(((RhiftGraphicsPipelineDesc *)0)->fragment) == 24, "RhiftGraphicsPipelineDesc.fragment");
RHIFT_STATIC_ASSERT(offsetof(RhiftGraphicsPipelineDesc, streams) == 64 && sizeof(((RhiftGraphicsPipelineDesc *)0)->streams) == 8, "RhiftGraphicsPipelineDesc.streams");
RHIFT_STATIC_ASSERT(offsetof(RhiftGraphicsPipelineDesc, attrs) == 72 && sizeof(((RhiftGraphicsPipelineDesc *)0)->attrs) == 8, "RhiftGraphicsPipelineDesc.attrs");
RHIFT_STATIC_ASSERT(offsetof(RhiftGraphicsPipelineDesc, stream_count) == 80 && sizeof(((RhiftGraphicsPipelineDesc *)0)->stream_count) == 4, "RhiftGraphicsPipelineDesc.stream_count");
RHIFT_STATIC_ASSERT(offsetof(RhiftGraphicsPipelineDesc, attr_count) == 84 && sizeof(((RhiftGraphicsPipelineDesc *)0)->attr_count) == 4, "RhiftGraphicsPipelineDesc.attr_count");
RHIFT_STATIC_ASSERT(offsetof(RhiftGraphicsPipelineDesc, topology) == 88 && sizeof(((RhiftGraphicsPipelineDesc *)0)->topology) == 4, "RhiftGraphicsPipelineDesc.topology");
RHIFT_STATIC_ASSERT(offsetof(RhiftGraphicsPipelineDesc, cull_mode) == 92 && sizeof(((RhiftGraphicsPipelineDesc *)0)->cull_mode) == 4, "RhiftGraphicsPipelineDesc.cull_mode");
RHIFT_STATIC_ASSERT(offsetof(RhiftGraphicsPipelineDesc, front_face) == 96 && sizeof(((RhiftGraphicsPipelineDesc *)0)->front_face) == 4, "RhiftGraphicsPipelineDesc.front_face");
RHIFT_STATIC_ASSERT(offsetof(RhiftGraphicsPipelineDesc, fill_mode) == 100 && sizeof(((RhiftGraphicsPipelineDesc *)0)->fill_mode) == 4, "RhiftGraphicsPipelineDesc.fill_mode");
RHIFT_STATIC_ASSERT(offsetof(RhiftGraphicsPipelineDesc, color_count) == 104 && sizeof(((RhiftGraphicsPipelineDesc *)0)->color_count) == 4, "RhiftGraphicsPipelineDesc.color_count");
RHIFT_STATIC_ASSERT(offsetof(RhiftGraphicsPipelineDesc, depth_format) == 108 && sizeof(((RhiftGraphicsPipelineDesc *)0)->depth_format) == 4, "RhiftGraphicsPipelineDesc.depth_format");
RHIFT_STATIC_ASSERT(offsetof(RhiftGraphicsPipelineDesc, colors) == 112 && sizeof(((RhiftGraphicsPipelineDesc *)0)->colors) == 320, "RhiftGraphicsPipelineDesc.colors");
RHIFT_STATIC_ASSERT(offsetof(RhiftGraphicsPipelineDesc, sample_count) == 432 && sizeof(((RhiftGraphicsPipelineDesc *)0)->sample_count) == 4, "RhiftGraphicsPipelineDesc.sample_count");
RHIFT_STATIC_ASSERT(offsetof(RhiftGraphicsPipelineDesc, reserved0) == 436 && sizeof(((RhiftGraphicsPipelineDesc *)0)->reserved0) == 4, "RhiftGraphicsPipelineDesc.reserved0");
RHIFT_STATIC_ASSERT(sizeof(RhiftRect2D) == 16 && RHIFT_ALIGNOF(RhiftRect2D) == 4, "RhiftRect2D layout");
RHIFT_STATIC_ASSERT(offsetof(RhiftRect2D, x) == 0 && sizeof(((RhiftRect2D *)0)->x) == 4, "RhiftRect2D.x");
RHIFT_STATIC_ASSERT(offsetof(RhiftRect2D, y) == 4 && sizeof(((RhiftRect2D *)0)->y) == 4, "RhiftRect2D.y");
RHIFT_STATIC_ASSERT(offsetof(RhiftRect2D, width) == 8 && sizeof(((RhiftRect2D *)0)->width) == 4, "RhiftRect2D.width");
RHIFT_STATIC_ASSERT(offsetof(RhiftRect2D, height) == 12 && sizeof(((RhiftRect2D *)0)->height) == 4, "RhiftRect2D.height");
RHIFT_STATIC_ASSERT(sizeof(RhiftViewport) == 24 && RHIFT_ALIGNOF(RhiftViewport) == 4, "RhiftViewport layout");
RHIFT_STATIC_ASSERT(offsetof(RhiftViewport, x) == 0 && sizeof(((RhiftViewport *)0)->x) == 4, "RhiftViewport.x");
RHIFT_STATIC_ASSERT(offsetof(RhiftViewport, y) == 4 && sizeof(((RhiftViewport *)0)->y) == 4, "RhiftViewport.y");
RHIFT_STATIC_ASSERT(offsetof(RhiftViewport, width) == 8 && sizeof(((RhiftViewport *)0)->width) == 4, "RhiftViewport.width");
RHIFT_STATIC_ASSERT(offsetof(RhiftViewport, height) == 12 && sizeof(((RhiftViewport *)0)->height) == 4, "RhiftViewport.height");
RHIFT_STATIC_ASSERT(offsetof(RhiftViewport, min_depth) == 16 && sizeof(((RhiftViewport *)0)->min_depth) == 4, "RhiftViewport.min_depth");
RHIFT_STATIC_ASSERT(offsetof(RhiftViewport, max_depth) == 20 && sizeof(((RhiftViewport *)0)->max_depth) == 4, "RhiftViewport.max_depth");
RHIFT_STATIC_ASSERT(sizeof(RhiftBufferTextureCopy) == 80 && RHIFT_ALIGNOF(RhiftBufferTextureCopy) == 8, "RhiftBufferTextureCopy layout");
RHIFT_STATIC_ASSERT(offsetof(RhiftBufferTextureCopy, size) == 0 && sizeof(((RhiftBufferTextureCopy *)0)->size) == 4, "RhiftBufferTextureCopy.size");
RHIFT_STATIC_ASSERT(offsetof(RhiftBufferTextureCopy, flags) == 4 && sizeof(((RhiftBufferTextureCopy *)0)->flags) == 4, "RhiftBufferTextureCopy.flags");
RHIFT_STATIC_ASSERT(offsetof(RhiftBufferTextureCopy, texture) == 8 && sizeof(((RhiftBufferTextureCopy *)0)->texture) == 8, "RhiftBufferTextureCopy.texture");
RHIFT_STATIC_ASSERT(offsetof(RhiftBufferTextureCopy, mip) == 16 && sizeof(((RhiftBufferTextureCopy *)0)->mip) == 4, "RhiftBufferTextureCopy.mip");
RHIFT_STATIC_ASSERT(offsetof(RhiftBufferTextureCopy, layer_base) == 20 && sizeof(((RhiftBufferTextureCopy *)0)->layer_base) == 4, "RhiftBufferTextureCopy.layer_base");
RHIFT_STATIC_ASSERT(offsetof(RhiftBufferTextureCopy, layer_count) == 24 && sizeof(((RhiftBufferTextureCopy *)0)->layer_count) == 4, "RhiftBufferTextureCopy.layer_count");
RHIFT_STATIC_ASSERT(offsetof(RhiftBufferTextureCopy, aspect) == 28 && sizeof(((RhiftBufferTextureCopy *)0)->aspect) == 4, "RhiftBufferTextureCopy.aspect");
RHIFT_STATIC_ASSERT(offsetof(RhiftBufferTextureCopy, x) == 32 && sizeof(((RhiftBufferTextureCopy *)0)->x) == 4, "RhiftBufferTextureCopy.x");
RHIFT_STATIC_ASSERT(offsetof(RhiftBufferTextureCopy, y) == 36 && sizeof(((RhiftBufferTextureCopy *)0)->y) == 4, "RhiftBufferTextureCopy.y");
RHIFT_STATIC_ASSERT(offsetof(RhiftBufferTextureCopy, z) == 40 && sizeof(((RhiftBufferTextureCopy *)0)->z) == 4, "RhiftBufferTextureCopy.z");
RHIFT_STATIC_ASSERT(offsetof(RhiftBufferTextureCopy, width) == 44 && sizeof(((RhiftBufferTextureCopy *)0)->width) == 4, "RhiftBufferTextureCopy.width");
RHIFT_STATIC_ASSERT(offsetof(RhiftBufferTextureCopy, height) == 48 && sizeof(((RhiftBufferTextureCopy *)0)->height) == 4, "RhiftBufferTextureCopy.height");
RHIFT_STATIC_ASSERT(offsetof(RhiftBufferTextureCopy, depth) == 52 && sizeof(((RhiftBufferTextureCopy *)0)->depth) == 4, "RhiftBufferTextureCopy.depth");
RHIFT_STATIC_ASSERT(offsetof(RhiftBufferTextureCopy, buffer) == 56 && sizeof(((RhiftBufferTextureCopy *)0)->buffer) == 8, "RhiftBufferTextureCopy.buffer");
RHIFT_STATIC_ASSERT(offsetof(RhiftBufferTextureCopy, offset) == 64 && sizeof(((RhiftBufferTextureCopy *)0)->offset) == 8, "RhiftBufferTextureCopy.offset");
RHIFT_STATIC_ASSERT(offsetof(RhiftBufferTextureCopy, row_pitch) == 72 && sizeof(((RhiftBufferTextureCopy *)0)->row_pitch) == 4, "RhiftBufferTextureCopy.row_pitch");
RHIFT_STATIC_ASSERT(offsetof(RhiftBufferTextureCopy, rows_per_layer) == 76 && sizeof(((RhiftBufferTextureCopy *)0)->rows_per_layer) == 4, "RhiftBufferTextureCopy.rows_per_layer");
RHIFT_STATIC_ASSERT(sizeof(RhiftColorAttachment) == 40 && RHIFT_ALIGNOF(RhiftColorAttachment) == 8, "RhiftColorAttachment layout");
RHIFT_STATIC_ASSERT(offsetof(RhiftColorAttachment, view) == 0 && sizeof(((RhiftColorAttachment *)0)->view) == 8, "RhiftColorAttachment.view");
RHIFT_STATIC_ASSERT(offsetof(RhiftColorAttachment, load_op) == 8 && sizeof(((RhiftColorAttachment *)0)->load_op) == 4, "RhiftColorAttachment.load_op");
RHIFT_STATIC_ASSERT(offsetof(RhiftColorAttachment, store_op) == 12 && sizeof(((RhiftColorAttachment *)0)->store_op) == 4, "RhiftColorAttachment.store_op");
RHIFT_STATIC_ASSERT(offsetof(RhiftColorAttachment, clear) == 16 && sizeof(((RhiftColorAttachment *)0)->clear) == 16, "RhiftColorAttachment.clear");
RHIFT_STATIC_ASSERT(offsetof(RhiftColorAttachment, reserved0) == 32 && sizeof(((RhiftColorAttachment *)0)->reserved0) == 4, "RhiftColorAttachment.reserved0");
RHIFT_STATIC_ASSERT(offsetof(RhiftColorAttachment, reserved1) == 36 && sizeof(((RhiftColorAttachment *)0)->reserved1) == 4, "RhiftColorAttachment.reserved1");
RHIFT_STATIC_ASSERT(sizeof(RhiftRenderingDesc) == 40 && RHIFT_ALIGNOF(RhiftRenderingDesc) == 8, "RhiftRenderingDesc layout");
RHIFT_STATIC_ASSERT(offsetof(RhiftRenderingDesc, size) == 0 && sizeof(((RhiftRenderingDesc *)0)->size) == 4, "RhiftRenderingDesc.size");
RHIFT_STATIC_ASSERT(offsetof(RhiftRenderingDesc, flags) == 4 && sizeof(((RhiftRenderingDesc *)0)->flags) == 4, "RhiftRenderingDesc.flags");
RHIFT_STATIC_ASSERT(offsetof(RhiftRenderingDesc, area) == 8 && sizeof(((RhiftRenderingDesc *)0)->area) == 16, "RhiftRenderingDesc.area");
RHIFT_STATIC_ASSERT(offsetof(RhiftRenderingDesc, colors) == 24 && sizeof(((RhiftRenderingDesc *)0)->colors) == 8, "RhiftRenderingDesc.colors");
RHIFT_STATIC_ASSERT(offsetof(RhiftRenderingDesc, color_count) == 32 && sizeof(((RhiftRenderingDesc *)0)->color_count) == 4, "RhiftRenderingDesc.color_count");
RHIFT_STATIC_ASSERT(offsetof(RhiftRenderingDesc, reserved0) == 36 && sizeof(((RhiftRenderingDesc *)0)->reserved0) == 4, "RhiftRenderingDesc.reserved0");
RHIFT_STATIC_ASSERT(sizeof(RhiftBarrier) == 64 && RHIFT_ALIGNOF(RhiftBarrier) == 8, "RhiftBarrier layout");
RHIFT_STATIC_ASSERT(offsetof(RhiftBarrier, kind) == 0 && sizeof(((RhiftBarrier *)0)->kind) == 4, "RhiftBarrier.kind");
RHIFT_STATIC_ASSERT(offsetof(RhiftBarrier, flags) == 4 && sizeof(((RhiftBarrier *)0)->flags) == 4, "RhiftBarrier.flags");
RHIFT_STATIC_ASSERT(offsetof(RhiftBarrier, handle) == 8 && sizeof(((RhiftBarrier *)0)->handle) == 8, "RhiftBarrier.handle");
RHIFT_STATIC_ASSERT(offsetof(RhiftBarrier, mip_base) == 16 && sizeof(((RhiftBarrier *)0)->mip_base) == 4, "RhiftBarrier.mip_base");
RHIFT_STATIC_ASSERT(offsetof(RhiftBarrier, mip_count) == 20 && sizeof(((RhiftBarrier *)0)->mip_count) == 4, "RhiftBarrier.mip_count");
RHIFT_STATIC_ASSERT(offsetof(RhiftBarrier, layer_base) == 24 && sizeof(((RhiftBarrier *)0)->layer_base) == 4, "RhiftBarrier.layer_base");
RHIFT_STATIC_ASSERT(offsetof(RhiftBarrier, layer_count) == 28 && sizeof(((RhiftBarrier *)0)->layer_count) == 4, "RhiftBarrier.layer_count");
RHIFT_STATIC_ASSERT(offsetof(RhiftBarrier, access_before) == 32 && sizeof(((RhiftBarrier *)0)->access_before) == 4, "RhiftBarrier.access_before");
RHIFT_STATIC_ASSERT(offsetof(RhiftBarrier, access_after) == 36 && sizeof(((RhiftBarrier *)0)->access_after) == 4, "RhiftBarrier.access_after");
RHIFT_STATIC_ASSERT(offsetof(RhiftBarrier, stages_before) == 40 && sizeof(((RhiftBarrier *)0)->stages_before) == 4, "RhiftBarrier.stages_before");
RHIFT_STATIC_ASSERT(offsetof(RhiftBarrier, stages_after) == 44 && sizeof(((RhiftBarrier *)0)->stages_after) == 4, "RhiftBarrier.stages_after");
RHIFT_STATIC_ASSERT(offsetof(RhiftBarrier, aspect) == 48 && sizeof(((RhiftBarrier *)0)->aspect) == 4, "RhiftBarrier.aspect");
RHIFT_STATIC_ASSERT(offsetof(RhiftBarrier, split_id) == 52 && sizeof(((RhiftBarrier *)0)->split_id) == 4, "RhiftBarrier.split_id");
RHIFT_STATIC_ASSERT(offsetof(RhiftBarrier, queue_before) == 56 && sizeof(((RhiftBarrier *)0)->queue_before) == 2, "RhiftBarrier.queue_before");
RHIFT_STATIC_ASSERT(offsetof(RhiftBarrier, queue_after) == 58 && sizeof(((RhiftBarrier *)0)->queue_after) == 2, "RhiftBarrier.queue_after");
RHIFT_STATIC_ASSERT(offsetof(RhiftBarrier, reserved0) == 60 && sizeof(((RhiftBarrier *)0)->reserved0) == 4, "RhiftBarrier.reserved0");
RHIFT_STATIC_ASSERT(sizeof(RhiftNativeWindow) == 40 && RHIFT_ALIGNOF(RhiftNativeWindow) == 8, "RhiftNativeWindow layout");
RHIFT_STATIC_ASSERT(offsetof(RhiftNativeWindow, kind) == 0 && sizeof(((RhiftNativeWindow *)0)->kind) == 4, "RhiftNativeWindow.kind");
RHIFT_STATIC_ASSERT(offsetof(RhiftNativeWindow, reserved0) == 4 && sizeof(((RhiftNativeWindow *)0)->reserved0) == 4, "RhiftNativeWindow.reserved0");
RHIFT_STATIC_ASSERT(offsetof(RhiftNativeWindow, display) == 8 && sizeof(((RhiftNativeWindow *)0)->display) == 8, "RhiftNativeWindow.display");
RHIFT_STATIC_ASSERT(offsetof(RhiftNativeWindow, window) == 16 && sizeof(((RhiftNativeWindow *)0)->window) == 8, "RhiftNativeWindow.window");
RHIFT_STATIC_ASSERT(offsetof(RhiftNativeWindow, window_id) == 24 && sizeof(((RhiftNativeWindow *)0)->window_id) == 8, "RhiftNativeWindow.window_id");
RHIFT_STATIC_ASSERT(offsetof(RhiftNativeWindow, reserved1) == 32 && sizeof(((RhiftNativeWindow *)0)->reserved1) == 8, "RhiftNativeWindow.reserved1");
RHIFT_STATIC_ASSERT(sizeof(RhiftSwapchainDesc) == 104 && RHIFT_ALIGNOF(RhiftSwapchainDesc) == 8, "RhiftSwapchainDesc layout");
RHIFT_STATIC_ASSERT(offsetof(RhiftSwapchainDesc, size) == 0 && sizeof(((RhiftSwapchainDesc *)0)->size) == 4, "RhiftSwapchainDesc.size");
RHIFT_STATIC_ASSERT(offsetof(RhiftSwapchainDesc, flags) == 4 && sizeof(((RhiftSwapchainDesc *)0)->flags) == 4, "RhiftSwapchainDesc.flags");
RHIFT_STATIC_ASSERT(offsetof(RhiftSwapchainDesc, window) == 8 && sizeof(((RhiftSwapchainDesc *)0)->window) == 40, "RhiftSwapchainDesc.window");
RHIFT_STATIC_ASSERT(offsetof(RhiftSwapchainDesc, width) == 48 && sizeof(((RhiftSwapchainDesc *)0)->width) == 4, "RhiftSwapchainDesc.width");
RHIFT_STATIC_ASSERT(offsetof(RhiftSwapchainDesc, height) == 52 && sizeof(((RhiftSwapchainDesc *)0)->height) == 4, "RhiftSwapchainDesc.height");
RHIFT_STATIC_ASSERT(offsetof(RhiftSwapchainDesc, format) == 56 && sizeof(((RhiftSwapchainDesc *)0)->format) == 4, "RhiftSwapchainDesc.format");
RHIFT_STATIC_ASSERT(offsetof(RhiftSwapchainDesc, view_format) == 60 && sizeof(((RhiftSwapchainDesc *)0)->view_format) == 4, "RhiftSwapchainDesc.view_format");
RHIFT_STATIC_ASSERT(offsetof(RhiftSwapchainDesc, view_formats) == 64 && sizeof(((RhiftSwapchainDesc *)0)->view_formats) == 16, "RhiftSwapchainDesc.view_formats");
RHIFT_STATIC_ASSERT(offsetof(RhiftSwapchainDesc, usage) == 80 && sizeof(((RhiftSwapchainDesc *)0)->usage) == 4, "RhiftSwapchainDesc.usage");
RHIFT_STATIC_ASSERT(offsetof(RhiftSwapchainDesc, image_count) == 84 && sizeof(((RhiftSwapchainDesc *)0)->image_count) == 4, "RhiftSwapchainDesc.image_count");
RHIFT_STATIC_ASSERT(offsetof(RhiftSwapchainDesc, alpha) == 88 && sizeof(((RhiftSwapchainDesc *)0)->alpha) == 4, "RhiftSwapchainDesc.alpha");
RHIFT_STATIC_ASSERT(offsetof(RhiftSwapchainDesc, present_mode) == 92 && sizeof(((RhiftSwapchainDesc *)0)->present_mode) == 4, "RhiftSwapchainDesc.present_mode");
RHIFT_STATIC_ASSERT(offsetof(RhiftSwapchainDesc, composition) == 96 && sizeof(((RhiftSwapchainDesc *)0)->composition) == 4, "RhiftSwapchainDesc.composition");
RHIFT_STATIC_ASSERT(offsetof(RhiftSwapchainDesc, max_latency) == 100 && sizeof(((RhiftSwapchainDesc *)0)->max_latency) == 4, "RhiftSwapchainDesc.max_latency");
RHIFT_STATIC_ASSERT(sizeof(RhiftSwapchainImage) == 40 && RHIFT_ALIGNOF(RhiftSwapchainImage) == 8, "RhiftSwapchainImage layout");
RHIFT_STATIC_ASSERT(offsetof(RhiftSwapchainImage, size) == 0 && sizeof(((RhiftSwapchainImage *)0)->size) == 4, "RhiftSwapchainImage.size");
RHIFT_STATIC_ASSERT(offsetof(RhiftSwapchainImage, index) == 4 && sizeof(((RhiftSwapchainImage *)0)->index) == 4, "RhiftSwapchainImage.index");
RHIFT_STATIC_ASSERT(offsetof(RhiftSwapchainImage, texture) == 8 && sizeof(((RhiftSwapchainImage *)0)->texture) == 8, "RhiftSwapchainImage.texture");
RHIFT_STATIC_ASSERT(offsetof(RhiftSwapchainImage, view) == 16 && sizeof(((RhiftSwapchainImage *)0)->view) == 8, "RhiftSwapchainImage.view");
RHIFT_STATIC_ASSERT(offsetof(RhiftSwapchainImage, wait_ns) == 24 && sizeof(((RhiftSwapchainImage *)0)->wait_ns) == 8, "RhiftSwapchainImage.wait_ns");
RHIFT_STATIC_ASSERT(offsetof(RhiftSwapchainImage, flags) == 32 && sizeof(((RhiftSwapchainImage *)0)->flags) == 4, "RhiftSwapchainImage.flags");
RHIFT_STATIC_ASSERT(offsetof(RhiftSwapchainImage, image_count) == 36 && sizeof(((RhiftSwapchainImage *)0)->image_count) == 4, "RhiftSwapchainImage.image_count");
RHIFT_STATIC_ASSERT(sizeof(RhiftApiV1) == 440 && RHIFT_ALIGNOF(RhiftApiV1) == 8, "RhiftApiV1 layout");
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
RHIFT_STATIC_ASSERT(offsetof(RhiftApiV1, buffer_map) == 160 && sizeof(((RhiftApiV1 *)0)->buffer_map) == 8, "RhiftApiV1.buffer_map");
RHIFT_STATIC_ASSERT(offsetof(RhiftApiV1, buffer_write) == 168 && sizeof(((RhiftApiV1 *)0)->buffer_write) == 8, "RhiftApiV1.buffer_write");
RHIFT_STATIC_ASSERT(offsetof(RhiftApiV1, texture_create) == 176 && sizeof(((RhiftApiV1 *)0)->texture_create) == 8, "RhiftApiV1.texture_create");
RHIFT_STATIC_ASSERT(offsetof(RhiftApiV1, texture_destroy) == 184 && sizeof(((RhiftApiV1 *)0)->texture_destroy) == 8, "RhiftApiV1.texture_destroy");
RHIFT_STATIC_ASSERT(offsetof(RhiftApiV1, texture_view_create) == 192 && sizeof(((RhiftApiV1 *)0)->texture_view_create) == 8, "RhiftApiV1.texture_view_create");
RHIFT_STATIC_ASSERT(offsetof(RhiftApiV1, texture_view_destroy) == 200 && sizeof(((RhiftApiV1 *)0)->texture_view_destroy) == 8, "RhiftApiV1.texture_view_destroy");
RHIFT_STATIC_ASSERT(offsetof(RhiftApiV1, pipeline_layout_create) == 208 && sizeof(((RhiftApiV1 *)0)->pipeline_layout_create) == 8, "RhiftApiV1.pipeline_layout_create");
RHIFT_STATIC_ASSERT(offsetof(RhiftApiV1, pipeline_layout_destroy) == 216 && sizeof(((RhiftApiV1 *)0)->pipeline_layout_destroy) == 8, "RhiftApiV1.pipeline_layout_destroy");
RHIFT_STATIC_ASSERT(offsetof(RhiftApiV1, graphics_pipeline_create) == 224 && sizeof(((RhiftApiV1 *)0)->graphics_pipeline_create) == 8, "RhiftApiV1.graphics_pipeline_create");
RHIFT_STATIC_ASSERT(offsetof(RhiftApiV1, pipeline_destroy) == 232 && sizeof(((RhiftApiV1 *)0)->pipeline_destroy) == 8, "RhiftApiV1.pipeline_destroy");
RHIFT_STATIC_ASSERT(offsetof(RhiftApiV1, command_pool_create) == 240 && sizeof(((RhiftApiV1 *)0)->command_pool_create) == 8, "RhiftApiV1.command_pool_create");
RHIFT_STATIC_ASSERT(offsetof(RhiftApiV1, command_pool_destroy) == 248 && sizeof(((RhiftApiV1 *)0)->command_pool_destroy) == 8, "RhiftApiV1.command_pool_destroy");
RHIFT_STATIC_ASSERT(offsetof(RhiftApiV1, cmd_begin_rendering) == 256 && sizeof(((RhiftApiV1 *)0)->cmd_begin_rendering) == 8, "RhiftApiV1.cmd_begin_rendering");
RHIFT_STATIC_ASSERT(offsetof(RhiftApiV1, cmd_end_rendering) == 264 && sizeof(((RhiftApiV1 *)0)->cmd_end_rendering) == 8, "RhiftApiV1.cmd_end_rendering");
RHIFT_STATIC_ASSERT(offsetof(RhiftApiV1, cmd_set_pipeline) == 272 && sizeof(((RhiftApiV1 *)0)->cmd_set_pipeline) == 8, "RhiftApiV1.cmd_set_pipeline");
RHIFT_STATIC_ASSERT(offsetof(RhiftApiV1, cmd_set_viewport) == 280 && sizeof(((RhiftApiV1 *)0)->cmd_set_viewport) == 8, "RhiftApiV1.cmd_set_viewport");
RHIFT_STATIC_ASSERT(offsetof(RhiftApiV1, cmd_set_scissor) == 288 && sizeof(((RhiftApiV1 *)0)->cmd_set_scissor) == 8, "RhiftApiV1.cmd_set_scissor");
RHIFT_STATIC_ASSERT(offsetof(RhiftApiV1, cmd_bind_vertex_buffers) == 296 && sizeof(((RhiftApiV1 *)0)->cmd_bind_vertex_buffers) == 8, "RhiftApiV1.cmd_bind_vertex_buffers");
RHIFT_STATIC_ASSERT(offsetof(RhiftApiV1, cmd_push_constants) == 304 && sizeof(((RhiftApiV1 *)0)->cmd_push_constants) == 8, "RhiftApiV1.cmd_push_constants");
RHIFT_STATIC_ASSERT(offsetof(RhiftApiV1, cmd_draw) == 312 && sizeof(((RhiftApiV1 *)0)->cmd_draw) == 8, "RhiftApiV1.cmd_draw");
RHIFT_STATIC_ASSERT(offsetof(RhiftApiV1, cmd_copy_texture_to_buffer) == 320 && sizeof(((RhiftApiV1 *)0)->cmd_copy_texture_to_buffer) == 8, "RhiftApiV1.cmd_copy_texture_to_buffer");
RHIFT_STATIC_ASSERT(offsetof(RhiftApiV1, cmd_barrier) == 328 && sizeof(((RhiftApiV1 *)0)->cmd_barrier) == 8, "RhiftApiV1.cmd_barrier");
RHIFT_STATIC_ASSERT(offsetof(RhiftApiV1, swapchain_create) == 336 && sizeof(((RhiftApiV1 *)0)->swapchain_create) == 8, "RhiftApiV1.swapchain_create");
RHIFT_STATIC_ASSERT(offsetof(RhiftApiV1, swapchain_destroy) == 344 && sizeof(((RhiftApiV1 *)0)->swapchain_destroy) == 8, "RhiftApiV1.swapchain_destroy");
RHIFT_STATIC_ASSERT(offsetof(RhiftApiV1, swapchain_acquire) == 352 && sizeof(((RhiftApiV1 *)0)->swapchain_acquire) == 8, "RhiftApiV1.swapchain_acquire");
RHIFT_STATIC_ASSERT(offsetof(RhiftApiV1, swapchain_present) == 360 && sizeof(((RhiftApiV1 *)0)->swapchain_present) == 8, "RhiftApiV1.swapchain_present");
RHIFT_STATIC_ASSERT(offsetof(RhiftApiV1, swapchain_resize) == 368 && sizeof(((RhiftApiV1 *)0)->swapchain_resize) == 8, "RhiftApiV1.swapchain_resize");
RHIFT_STATIC_ASSERT(offsetof(RhiftApiV1, swapchain_wait_handle) == 376 && sizeof(((RhiftApiV1 *)0)->swapchain_wait_handle) == 8, "RhiftApiV1.swapchain_wait_handle");
RHIFT_STATIC_ASSERT(offsetof(RhiftApiV1, sampler_create) == 384 && sizeof(((RhiftApiV1 *)0)->sampler_create) == 8, "RhiftApiV1.sampler_create");
RHIFT_STATIC_ASSERT(offsetof(RhiftApiV1, sampler_destroy) == 392 && sizeof(((RhiftApiV1 *)0)->sampler_destroy) == 8, "RhiftApiV1.sampler_destroy");
RHIFT_STATIC_ASSERT(offsetof(RhiftApiV1, bind_group_create) == 400 && sizeof(((RhiftApiV1 *)0)->bind_group_create) == 8, "RhiftApiV1.bind_group_create");
RHIFT_STATIC_ASSERT(offsetof(RhiftApiV1, bind_group_destroy) == 408 && sizeof(((RhiftApiV1 *)0)->bind_group_destroy) == 8, "RhiftApiV1.bind_group_destroy");
RHIFT_STATIC_ASSERT(offsetof(RhiftApiV1, cmd_bind_group) == 416 && sizeof(((RhiftApiV1 *)0)->cmd_bind_group) == 8, "RhiftApiV1.cmd_bind_group");
RHIFT_STATIC_ASSERT(offsetof(RhiftApiV1, cmd_copy_buffer_to_texture) == 424 && sizeof(((RhiftApiV1 *)0)->cmd_copy_buffer_to_texture) == 8, "RhiftApiV1.cmd_copy_buffer_to_texture");
RHIFT_STATIC_ASSERT(offsetof(RhiftApiV1, cmd_copy_buffer) == 432 && sizeof(((RhiftApiV1 *)0)->cmd_copy_buffer) == 8, "RhiftApiV1.cmd_copy_buffer");
#endif
/* END GENERATED layout pins */

#ifdef __cplusplus
}
#endif
#endif /* RHIFT_H */

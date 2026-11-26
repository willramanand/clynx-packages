#ifndef PTAH_H
#define PTAH_H

#include <stddef.h>
#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

#if defined(_WIN32)
#  if defined(PTAH_BUILD_DLL)
#    define PTAH_EXPORT __declspec(dllexport)
#  elif defined(PTAH_SHARED)
#    define PTAH_EXPORT __declspec(dllimport)
#  else
#    define PTAH_EXPORT
#  endif
#else
#  define PTAH_EXPORT __attribute__((visibility("default")))
#endif

#define PTAH_API_ENGINE 1u
#define PTAH_API_FRAMEWORK 2u
#define PTAH_API_DEBUG 3u

#define PTAH_ENGINE_ABI_MAJOR 1u
#define PTAH_ENGINE_ABI_MINOR 0u

#define PTAH_CAP_PREVIEW (1ull << 0)

#define PTAH_APP_FLAG_NONE 0u
#define PTAH_APP_FLAG_HOST_DRIVEN (1u << 0)

#define PTAH_WINDOW_FLAG_NONE 0u
#define PTAH_WINDOW_FLAG_HIDDEN (1u << 0)
#define PTAH_WINDOW_FLAG_CLOSE_MANUAL (1u << 1)
#define PTAH_WINDOW_FLAG_EXTERNAL (1u << 2)

#define PTAH_WAIT_KIND_HANDLE 1u
#define PTAH_WAIT_KIND_FD 2u
#define PTAH_WAIT_FLAG_NEEDS_MSG_WAIT (1u << 0)

typedef uint64_t PtahHandle;
typedef PtahHandle PtahApp;
typedef PtahHandle PtahWindow;
typedef PtahHandle PtahSub;
typedef PtahHandle PtahPoster;
typedef PtahHandle PtahPlugin;
typedef PtahHandle PtahBundle;
typedef PtahHandle PtahComponent;
typedef PtahHandle PtahInstance;
typedef PtahHandle PtahModel;

#define PTAH_INVALID_HANDLE ((PtahHandle)0)

enum {
    PTAH_KIND_APP = 1,
    PTAH_KIND_WINDOW = 2,
    PTAH_KIND_SUB = 3,
    PTAH_KIND_POSTER = 4,
    PTAH_KIND_PLUGIN = 5,
    PTAH_KIND_BUNDLE = 16,
    PTAH_KIND_COMPONENT = 17,
    PTAH_KIND_INSTANCE = 18,
    PTAH_KIND_MODEL = 19
};

typedef int32_t PtahStatus;

enum {
    PTAH_OK = 0,
    PTAH_QUEUED = 1,
    PTAH_INVALID_ARGUMENT = -1,
    PTAH_STALE_HANDLE = -2,
    PTAH_WRONG_THREAD = -3,
    PTAH_VERSION_UNSUPPORTED = -4,
    PTAH_SCHEMA_MISMATCH = -5,
    PTAH_TYPE_MISMATCH = -6,
    PTAH_READ_ONLY = -7,
    PTAH_MISSING_IMPORT = -8,
    PTAH_UNSUPPORTED = -9,
    PTAH_BUDGET_EXHAUSTED = -10,
    PTAH_CALLBACK_FAILED = -11,
    PTAH_VM_FAILED = -12,
    PTAH_REENTRANT = -13,
    PTAH_BUFFER_TOO_SMALL = -14,
    PTAH_NOT_FOUND = -15,
    PTAH_BUSY = -16,
    PTAH_EDIT_ACTIVE = -17,
    PTAH_MODEL_INCONSISTENT = -18,
    PTAH_DUPLICATE_KEY = -19,
    PTAH_INVALID_UTF8 = -20,
    PTAH_NON_FINITE = -21,
    PTAH_BUNDLE_INVALID = -22,
    PTAH_APP_CLOSED = -23,
    PTAH_OUT_OF_MEMORY = -24,
    PTAH_INTERNAL = -25
};

typedef struct PtahApiHeader {
    uint32_t struct_size;
    uint32_t major;
    uint32_t minor;
    uint32_t reserved;
    uint64_t caps;
} PtahApiHeader;

typedef struct PtahStr {
    const char* ptr;
    size_t len;
} PtahStr;

typedef struct PtahBytes {
    const uint8_t* ptr;
    size_t len;
} PtahBytes;

typedef struct PtahDiag {
    uint32_t struct_size;
    int32_t status;
    uint32_t code;
    uint32_t source_index;
    uint64_t serial;
    uint32_t line;
    uint32_t col;
} PtahDiag;

typedef struct PtahAppDesc {
    uint32_t struct_size;
    uint32_t backend;
    uint32_t flags;
    uint32_t max_nodes_per_window;
    uint32_t max_windows;
    uint32_t max_timers;
} PtahAppDesc;

typedef struct PtahWindowDesc {
    uint32_t struct_size;
    uint32_t width;
    uint32_t height;
    uint32_t scale_num;
    uint32_t scale_den;
    uint32_t flags;
    uint32_t role;
    uint32_t reserved;
    PtahStr title;
} PtahWindowDesc;

typedef struct PtahWaitSource {
    uint32_t struct_size;
    uint32_t kind;
    uint64_t value;
    uint32_t deadline_ms;
    uint32_t flags;
} PtahWaitSource;

typedef PtahStatus (*PtahCallbackFn)(void* ud1, void* ud2, const void* event_or_null);
typedef void (*PtahDropFn)(void* ud1, void* ud2);
typedef void (*PtahPostFn)(void* ud1, void* ud2);

typedef struct PtahCallback {
    uint32_t struct_size;
    uint32_t reserved;
    PtahCallbackFn fn;
    void* ud1;
    void* ud2;
    PtahDropFn drop;
} PtahCallback;

typedef struct PtahEngineApi {
    PtahApiHeader header;
    const char* (*status_name)(PtahStatus status);
    PtahStatus (*handle_release)(PtahHandle handle);
    PtahStatus (*handle_clone)(PtahHandle handle, PtahHandle* out_clone);
    PtahStatus (*diag_get)(uint64_t serial_or_0, PtahDiag* out_diag, char* buf, size_t cap, size_t* out_needed);
    PtahStatus (*app_create)(const PtahAppDesc* desc, PtahApp* out_app);
    PtahStatus (*app_pump)(PtahApp app, uint32_t timeout_ms, uint32_t* out_flags);
    PtahStatus (*app_quit)(PtahApp app);
    PtahStatus (*app_wait_source)(PtahApp app, PtahWaitSource* out_source);
    PtahStatus (*window_create)(PtahApp app, const PtahWindowDesc* desc, PtahWindow* out_window);
    PtahStatus (*window_close)(PtahWindow window);
    PtahStatus (*poster_create)(PtahApp app, PtahPoster* out_poster);
    PtahStatus (*post)(PtahPoster poster, PtahPostFn fn, void* ud1, void* ud2, PtahDropFn drop);
    PtahStatus (*poster_release)(PtahPoster poster);
    PtahStatus (*debug_a11y_dump)(PtahWindow window, uint32_t mode, char* buf, size_t cap, size_t* out_needed);
} PtahEngineApi;

typedef struct PtahDebugApi {
    PtahApiHeader header;
    PtahStatus (*live_handle_count)(uint64_t* out_count);
    PtahStatus (*diag_count)(uint64_t* out_count);
} PtahDebugApi;

PTAH_EXPORT PtahStatus ptah_get_api(uint32_t api, uint32_t major, uint32_t caller_size, const void** out);

#ifdef __cplusplus
}
#endif

#endif /* PTAH_H */

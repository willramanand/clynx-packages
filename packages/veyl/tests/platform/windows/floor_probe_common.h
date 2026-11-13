/* SB4 floor probes (test-only): shared CLI, clocks, stage log, hidden windows, idle loop.
   Log lines reuse the engine's MEMORY_STAGE / ADAPTER / IDLE_RESULT schemas
   (tests/renderer/prototype_idle.c3) with fields appended only. The memory snapshot is a
   minimal copy of prototype_process_snapshot (tests/platform/windows/process_memory.c),
   copied, not linked, so the probes never pull engine/test objects. */
#ifndef FLOOR_PROBE_COMMON_H
#define FLOOR_PROBE_COMMON_H
#define WIN32_LEAN_AND_MEAN
#define PSAPI_VERSION 2
#ifndef COBJMACROS
#define COBJMACROS
#endif
#include <windows.h>
#include <psapi.h>
#include <dxgi1_4.h>
#include <stdint.h>
#include <stdio.h>
#include <string.h>

#define FLOOR_MAX_WINDOWS 16u
#define FLOOR_MAX_EXTENT 8192u
#define FLOOR_MAX_IDLE_SECONDS 120u

typedef struct FloorArgs {
    unsigned windows, width, height, idle_seconds;
    int exit_after_first_present;
} FloorArgs;

/* Strict decimal in [min,max]; at most 6 digits so no overflow is possible. */
static int floor_parse_uint(const char* text, unsigned min, unsigned max, unsigned* out) {
    unsigned value = 0, digits = 0;
    if (!text || !*text) return 0;
    for (; *text; ++text) {
        if (*text < '0' || *text > '9' || ++digits > 6) return 0;
        value = value * 10u + (unsigned)(*text - '0');
    }
    if (value < min || value > max) return 0;
    *out = value;
    return 1;
}

static int floor_parse_size(const char* text, unsigned* width, unsigned* height) {
    char buffer[16];
    const char* x;
    size_t length;
    if (!text) return 0;
    x = strchr(text, 'x');
    length = strlen(text);
    if (!x || length >= sizeof(buffer)) return 0;
    memcpy(buffer, text, length + 1);
    buffer[x - text] = 0;
    return floor_parse_uint(buffer, 1, FLOOR_MAX_EXTENT, width) &&
           floor_parse_uint(buffer + (x - text) + 1, 1, FLOOR_MAX_EXTENT, height);
}

/* Exactly one mode: --exit-after-first-present or --idle-seconds S. */
static int floor_parse_args(int argc, char** argv, FloorArgs* args) {
    int i;
    args->windows = 1; args->width = 960; args->height = 640;
    args->idle_seconds = 0; args->exit_after_first_present = 0;
    for (i = 1; i < argc; ++i) {
        const char* value = i + 1 < argc ? argv[i + 1] : NULL;
        if (!strcmp(argv[i], "--windows")) {
            if (!floor_parse_uint(value, 1, FLOOR_MAX_WINDOWS, &args->windows)) return 0;
            ++i;
        } else if (!strcmp(argv[i], "--size")) {
            if (!floor_parse_size(value, &args->width, &args->height)) return 0;
            ++i;
        } else if (!strcmp(argv[i], "--idle-seconds")) {
            if (!floor_parse_uint(value, 1, FLOOR_MAX_IDLE_SECONDS, &args->idle_seconds)) return 0;
            ++i;
        } else if (!strcmp(argv[i], "--exit-after-first-present")) {
            args->exit_after_first_present = 1;
        } else {
            return 0;
        }
    }
    return args->exit_after_first_present != (args->idle_seconds != 0);
}

/* Clocks: QPC in-process; process creation (GetProcessTimes) bridged once to QPC via
   GetSystemTimePreciseAsFileTime (same FILETIME domain as the creation time). */
static LARGE_INTEGER floor_frequency, floor_qpc_anchor;
static int64_t floor_anchor_since_create_ns;

static uint64_t floor_filetime(FILETIME value) {
    ULARGE_INTEGER v;
    v.LowPart = value.dwLowDateTime; v.HighPart = value.dwHighDateTime;
    return v.QuadPart;
}

static uint64_t floor_ticks_ns(uint64_t ticks) {
    uint64_t f = (uint64_t)floor_frequency.QuadPart;
    return ticks / f * 1000000000ull + ticks % f * 1000000000ull / f;
}

static void floor_clock_init(void) {
    FILETIME precise, created, exited, kernel, user;
    QueryPerformanceFrequency(&floor_frequency);
    GetSystemTimePreciseAsFileTime(&precise);
    QueryPerformanceCounter(&floor_qpc_anchor);
    if (GetProcessTimes(GetCurrentProcess(), &created, &exited, &kernel, &user))
        floor_anchor_since_create_ns = ((int64_t)floor_filetime(precise) - (int64_t)floor_filetime(created)) * 100;
    else
        floor_anchor_since_create_ns = -1;
}

/* M8 GPU memory: process-scoped QueryVideoMemoryInfo (node 0) CurrentUsage on the measured
   adapter(s). Set by each probe once its adapter is known; held until exit so renderer_released is
   measured too. No adapter yet -> JSON null. Several vendor+device matches (ambiguous) -> the max
   over all matches. Measured on this dev box: the NVIDIA id is listed under two LUIDs that report
   identical process usage (one adapter seen twice; a sum double-counts); with distinct physical
   GPUs the unused ones read ~0, so max is the opened adapter either way. */
#ifndef FLOOR_MAX_GPU_MATCHES
#define FLOOR_MAX_GPU_MATCHES 4u
#endif
static IDXGIAdapter3* floor_gpu_adapters[FLOOR_MAX_GPU_MATCHES];
static unsigned floor_gpu_count;

static void floor_gpu_field(char* out, size_t size, DXGI_MEMORY_SEGMENT_GROUP group) {
    unsigned i;
    unsigned long long peak = 0;
    for (i = 0; i < floor_gpu_count; ++i) {
        DXGI_QUERY_VIDEO_MEMORY_INFO info;
        if (FAILED(IDXGIAdapter3_QueryVideoMemoryInfo(floor_gpu_adapters[i], 0, group, &info))) break;
        if (info.CurrentUsage > peak) peak = info.CurrentUsage;
    }
    if (floor_gpu_count && i == floor_gpu_count)
        snprintf(out, size, "%llu", peak);
    else
        snprintf(out, size, "null");
}

/* Probe-selected adapter (P-dx): exactly one, by construction. */
static void floor_gpu_set(IDXGIAdapter1* adapter) {
    if (SUCCEEDED(IDXGIAdapter1_QueryInterface(adapter, &IID_IDXGIAdapter3, (void**)&floor_gpu_adapters[0])))
        floor_gpu_count = 1;
}

/* Match DXGI adapters by PCI vendor + device id (wgpu AdapterInfo has no LUID). Keeps up to
   FLOOR_MAX_GPU_MATCHES matches for floor_gpu_field; returns the match count (>1 = ambiguous) and
   writes every match's LUID into luids as a JSON array (truncated entries dropped, array valid). */
static unsigned floor_gpu_match(unsigned vendor, unsigned device, char* luids, size_t size) {
    IDXGIFactory1* factory = NULL;
    IDXGIAdapter1* candidate = NULL;
    unsigned matches = 0, index;
    size_t used = 1;
    if (size < 3) return 0;
    strcpy_s(luids, size, "[");
    if (FAILED(CreateDXGIFactory1(&IID_IDXGIFactory1, (void**)&factory))) { strcpy_s(luids, size, "[]"); return 0; }
    for (index = 0; index < 64 && SUCCEEDED(IDXGIFactory1_EnumAdapters1(factory, index, &candidate)); ++index) {
        DXGI_ADAPTER_DESC1 desc;
        if (SUCCEEDED(IDXGIAdapter1_GetDesc1(candidate, &desc)) && desc.VendorId == vendor && desc.DeviceId == device) {
            if (used + 24 < size)
                used += (size_t)snprintf(luids + used, size - used, "%s\"%08lX:%08lX\"", matches ? "," : "",
                                         (unsigned long)desc.AdapterLuid.HighPart, desc.AdapterLuid.LowPart);
            if (floor_gpu_count < FLOOR_MAX_GPU_MATCHES &&
                SUCCEEDED(IDXGIAdapter1_QueryInterface(candidate, &IID_IDXGIAdapter3, (void**)&floor_gpu_adapters[floor_gpu_count])))
                ++floor_gpu_count;
            ++matches;
        }
        IDXGIAdapter1_Release(candidate);
    }
    IDXGIFactory1_Release(factory);
    snprintf(luids + used, size - used, "]");
    if (floor_gpu_count != (matches < FLOOR_MAX_GPU_MATCHES ? matches : FLOOR_MAX_GPU_MATCHES)) {
        /* A matched adapter could not be queried: report unknown rather than a partial sum. */
        while (floor_gpu_count) { IDXGIAdapter3* last = floor_gpu_adapters[--floor_gpu_count]; IDXGIAdapter3_Release(last); } /* COBJMACROS evaluate the argument twice */
    }
    return matches;
}

static void floor_gpu_release(void) {
    while (floor_gpu_count) { IDXGIAdapter3* last = floor_gpu_adapters[--floor_gpu_count]; IDXGIAdapter3_Release(last); } /* COBJMACROS evaluate the argument twice */
}

/* MEMORY_STAGE: engine fields first (same order), then gpu_local, gpu_nonlocal (SB3 order; JSON
   null until the adapter is known), qpc_ns, since_process_create_ns. */
static int floor_stage(const char* name, unsigned window) {
    char gpu_local[24], gpu_nonlocal[24];
    LARGE_INTEGER now;
    PROCESS_MEMORY_COUNTERS_EX memory;
    FILETIME created, exited, kernel, user;
    uint64_t qpc_ns, since_create;
    QueryPerformanceCounter(&now);
    memset(&memory, 0, sizeof(memory));
    if (!GetProcessMemoryInfo(GetCurrentProcess(), (PROCESS_MEMORY_COUNTERS*)&memory, sizeof(memory)) ||
        !GetProcessTimes(GetCurrentProcess(), &created, &exited, &kernel, &user)) return 0;
    floor_gpu_field(gpu_local, sizeof(gpu_local), DXGI_MEMORY_SEGMENT_GROUP_LOCAL);
    floor_gpu_field(gpu_nonlocal, sizeof(gpu_nonlocal), DXGI_MEMORY_SEGMENT_GROUP_NON_LOCAL);
    qpc_ns = floor_ticks_ns((uint64_t)now.QuadPart);
    since_create = floor_anchor_since_create_ns < 0 ? 0 :
        (uint64_t)floor_anchor_since_create_ns + floor_ticks_ns((uint64_t)(now.QuadPart - floor_qpc_anchor.QuadPart));
    printf("MEMORY_STAGE {\"stage\":\"%s\",\"window\":%u,\"tick_ms\":%llu,\"cpu_100ns\":%llu,"
           "\"working_set_bytes\":%llu,\"private_bytes\":%llu,\"gpu_local\":%s,\"gpu_nonlocal\":%s,"
           "\"qpc_ns\":%llu,\"since_process_create_ns\":%llu}\n",
           name, window, (unsigned long long)GetTickCount64(),
           (unsigned long long)(floor_filetime(kernel) + floor_filetime(user)),
           (unsigned long long)memory.WorkingSetSize, (unsigned long long)memory.PrivateUsage,
           gpu_local, gpu_nonlocal, (unsigned long long)qpc_ns, (unsigned long long)since_create);
    fflush(stdout);
    return 1;
}

static void floor_fail(const char* probe, const char* what, long code) {
    fprintf(stderr, "FLOOR_ERROR {\"probe\":\"%s\",\"what\":\"%s\",\"code\":\"0x%08lX\"}\n", probe, what, (unsigned long)code);
    fflush(stderr);
}

static LRESULT CALLBACK floor_window_proc(HWND window, UINT message, WPARAM w, LPARAM l) {
    if (message == WM_CLOSE) return 0; /* probe owns lifetime; never user-closed */
    return DefWindowProcW(window, message, w, l);
}

/* Hidden (never shown) overlapped window whose client area is width x height physical px. */
static HWND floor_open_window(unsigned width, unsigned height) {
    static ATOM atom;
    RECT rect = {0, 0, (LONG)width, (LONG)height};
    DWORD style = WS_OVERLAPPEDWINDOW;
    HINSTANCE instance = GetModuleHandleW(NULL);
    if (!atom) {
        WNDCLASSEXW cls;
        memset(&cls, 0, sizeof(cls));
        cls.cbSize = sizeof(cls);
        cls.lpfnWndProc = floor_window_proc;
        cls.hInstance = instance;
        cls.hCursor = LoadCursorW(NULL, (LPCWSTR)IDC_ARROW);
        cls.lpszClassName = L"PtahFloorProbe";
        atom = RegisterClassExW(&cls);
        if (!atom) return NULL;
    }
    AdjustWindowRectExForDpi(&rect, style, FALSE, 0, GetDpiForSystem());
    return CreateWindowExW(0, L"PtahFloorProbe", L"Ptah floor probe", style, CW_USEDEFAULT, CW_USEDEFAULT,
                           rect.right - rect.left, rect.bottom - rect.top, NULL, NULL, instance, NULL);
}

static unsigned floor_drain_messages(void) {
    MSG message;
    unsigned count = 0;
    while (PeekMessageW(&message, NULL, 0, 0, PM_REMOVE)) {
        TranslateMessage(&message);
        DispatchMessageW(&message);
        ++count;
    }
    return count;
}

/* Production-style blocking wait (no timers; only the deadline). A timeout return can only be
   the deadline, so it is the end marker and excluded from wakes. Fields = IDLE_RESULT
   (prototype_idle.c3) + appended wake split. */
static int floor_idle(unsigned seconds, unsigned windows) {
    ULONGLONG start, deadline;
    unsigned polls = 0, rapid = 0, events = 0, message_wakes = 0, zero_waits = 0, end_markers = 0;
    unsigned pre_idle_events = floor_drain_messages();
    start = GetTickCount64();
    deadline = start + (ULONGLONG)seconds * 1000u;
    for (;;) {
        ULONGLONG now = GetTickCount64(), woke;
        DWORD wait, result;
        if (now >= deadline) break;
        wait = (DWORD)(deadline - now);
        result = MsgWaitForMultipleObjectsEx(0, NULL, wait, QS_ALLINPUT, MWMO_INPUTAVAILABLE);
        woke = GetTickCount64();
        if (result == WAIT_TIMEOUT) { ++end_markers; break; }
        ++polls;
        if (woke - now < 5) ++rapid;
        if (result == WAIT_OBJECT_0) {
            unsigned drained = floor_drain_messages();
            ++message_wakes;
            if (!drained) ++zero_waits;
            events += drained;
        } else {
            return 0;
        }
    }
    printf("IDLE_RESULT {\"elapsed_ms\":%llu,\"polls\":%u,\"rapid_polls_under_5ms\":%u,\"input_batches\":0,"
           "\"events\":%u,\"redraws\":0,\"frames\":0,\"zero_waits\":%u,\"window_count\":%u,\"live_gpu_devices\":1,"
           "\"device_creation_attempts\":1,\"visible\":false,\"active\":false,\"wakes\":%u,\"wakes_message\":%u,"
           "\"wakes_signal\":0,\"end_marker_timeouts\":%u,\"presents\":0,\"pre_idle_events\":%u}\n",
           (unsigned long long)(GetTickCount64() - start), polls, rapid, events, zero_waits, windows,
           polls, message_wakes, end_markers, pre_idle_events);
    fflush(stdout);
    return 1;
}

static void floor_result(const char* probe, const FloorArgs* args, unsigned presents, unsigned occluded) {
    printf("FLOOR_RESULT {\"probe\":\"%s\",\"windows\":%u,\"width\":%u,\"height\":%u,\"mode\":\"%s\","
           "\"idle_seconds\":%u,\"presents\":%u,\"occluded_presents\":%u,\"visible\":false}\n",
           probe, args->windows, args->width, args->height, args->exit_after_first_present ? "first_present" : "idle",
           args->idle_seconds, presents, occluded);
    fflush(stdout);
}

#endif

/* M1 step 1.10 P GPU test: presentation into a test-owned window, through rhift.h only (static lib or RHIFT_DLL).
   Rhift never makes windows: this host does (test code only): Win32 (user32; needs an interactive desktop, a visible
   window station) or, on Linux (VK-1.10), an X11 window through dlopen("libX11.so.6") on $DISPLAY (the Linux suite
   runs it under Xvfb). No window possible -> SKIP + the device reported as skipped.
   Vulkan (VK-1.10): a setup whose swapchain_create is UNSUPPORTED (no surface extension / VK_KHR_swapchain) prints
   SKIP; D3D12 must run.
   Checks, on a small undecorated topmost tool window (no taskbar entry, never activated, top-left corner; topmost:
   a covered flip-model window makes DWM stop taking frames, so a FIFO present blocks ~2 s each, measured):
     golden   frame 0: the 1.11 triangle scene rendered into the acquired BGRA8_UNORM image, copied to a READBACK
              buffer before present (swizzled to RGBA), equals tests/gpu/golden/triangle.pam AND the analytic image.
     srgb     a swapchain with BGRA8_UNORM images + a BGRA8_SRGB view (the flip-model sRGB path): clear + triangle
              come back sRGB-encoded (+-1).
     frames   N presented frames (FIFO): every acquire / submit / present OK, images rotate.
     resize   window + swapchain resized repeatedly: old image handles STALE, new extent renders; zero extent ->
              NOT_READY until a real resize.
     minimize measured, not asserted beyond {OK, NOT_READY} (DWM decides; doc 1.10 P notes).
     H0d      present modes FIFO / MAILBOX / IMMEDIATE: each OK (frames + resize + image_count) or UNSUPPORTED with
              its INFO reason (FIFO + D3D12 MAILBOX + Linux software Vulkan (lavapipe X11: 4+ images, cap 8 since
              2.4g) MAILBOX must be OK); WAITABLE max_latency 1 (D3D12: acquire waits with a
              finite timeout, then the host waits on swapchain_wait_handle + acquire(0), then resize; Vulkan:
              UNSUPPORTED); DCOMP + PREMULTIPLIED on a fresh WS_EX_NOREDIRECTIONBITMAP window (D3D12 OK, Vulkan
              UNSUPPORTED / INVALID_ARG off Win32); TEST_SUBOPTIMAL (TEST_HOOKS instance) -> flag at the next acquire,
              0 after resize.
   Then: device destroy with a live swapchain, live-object check 0 leaked (DEBUG), 0 error lines. */
#include "gpu_common.h"
#ifndef _WIN32
#include <dlfcn.h>
#endif
#include "golden_pam.h"
#include "gpu_blob.h"
#include "alloc_sweep.h"

static const RhiftApiV1 *api;
static const RhiftCommandPoolDesc g_pool_desc = { sizeof(RhiftCommandPoolDesc), 0, RHIFT_QUEUE_GRAPHICS, 0, 0 };

#define TARGET 64u
#define PITCH 256u
#define IMG_BYTES (TARGET * TARGET * 4u)
#define FRAMES 30
#define RESIZES 20

static RhiftShaderBlob shader(const Blob *b, uint32_t index)
{
    RhiftShaderBlob s;
    s.bytes = b->bytes;
    s.byte_size = b->size;
    s.entry = gpu_shaders_blobs[index].entry;
    return s;
}

/* ---- the 1.11 triangle scene (golden.c): pixel corners, row 0 on top ---- */

typedef struct Px {
    double x, y;
} Px;

static const Px k_verts[6] = { { 8, 8 }, { 40, 8 }, { 8, 48 }, { 56, 56 }, { 56, 16 }, { 24, 56 } };
static const float k_clear[4] = { 0.2f, 0.4f, 0.6f, 1.0f };  /* 51 102 153 255 */
static const float k_tri[4] = { 1.0f, 0.8f, 0.0f, 1.0f };    /* 255 204 0 255 */
static const float k_culled[4] = { 1.0f, 0.0f, 1.0f, 1.0f }; /* must never appear */

static double edge(Px a, Px b, double x, double y) { return (b.x - a.x) * (y - a.y) - (b.y - a.y) * (x - a.x); }

static int inside(const Px *v, double x, double y)
{
    double e0 = edge(v[0], v[1], x, y), e1 = edge(v[1], v[2], x, y), e2 = edge(v[2], v[0], x, y);
    return (e0 > 0 && e1 > 0 && e2 > 0) || (e0 < 0 && e1 < 0 && e2 < 0);
}

static uint8_t unorm8(double f)
{
    if (f <= 0) return 0;
    if (f >= 1) return 255;
    return (uint8_t)(f * 255.0 + 0.5);
}

static void analytic(uint8_t *img)
{
    for (uint32_t y = 0; y < TARGET; y++)
        for (uint32_t x = 0; x < TARGET; x++) {
            const float *c = inside(k_verts, x + 0.5, y + 0.5) ? k_tri : k_clear;
            uint8_t *p = img + ((size_t)y * TARGET + x) * 4;
            for (int i = 0; i < 4; i++) p[i] = unorm8(c[i]);
        }
}

/* ---- test window: Win32 (user32) or X11 (libX11.so.6 through dlopen: the static test's NEEDED stays libc) ---- */

typedef struct Win {
    uint32_t kind;     /* RHIFT_WINDOW_* */
    void *display;     /* HINSTANCE / Display* */
    void *window;      /* HWND */
    uint64_t window_id; /* X11 Window */
} Win;

#ifdef _WIN32
static LRESULT CALLBACK wnd_proc(HWND h, UINT m, WPARAM w, LPARAM l) { return DefWindowProcW(h, m, w, l); }

static void pump(void)
{
    MSG msg;
    while (PeekMessageW(&msg, NULL, 0, 0, PM_REMOVE)) {
        TranslateMessage(&msg);
        DispatchMessageW(&msg);
    }
}

static int interactive_desktop(void)
{
    USEROBJECTFLAGS f;
    memset(&f, 0, sizeof f);
    HWINSTA ws = GetProcessWindowStation();
    return ws && GetUserObjectInformationW(ws, UOI_FLAGS, &f, sizeof f, NULL) && (f.dwFlags & WSF_VISIBLE);
}

static HWND make_window(int x)
{
    WNDCLASSEXW wc;
    memset(&wc, 0, sizeof wc);
    wc.cbSize = sizeof wc;
    wc.lpfnWndProc = wnd_proc;
    wc.hInstance = GetModuleHandleW(NULL);
    wc.lpszClassName = L"RhiftPresentTest";
    RegisterClassExW(&wc);
    HWND w = CreateWindowExW(WS_EX_TOOLWINDOW | WS_EX_NOACTIVATE | WS_EX_TOPMOST, wc.lpszClassName, L"rhift present test", WS_POPUP,
                             x, 0, TARGET, TARGET, NULL, NULL, wc.hInstance, NULL);
    if (w) {
        ShowWindow(w, SW_SHOWNOACTIVATE);
        pump();
    }
    return w;
}

/* NULL = a window can be made here, else the SKIP reason. */
static const char *win_unavailable(void) { return interactive_desktop() ? NULL : "no interactive desktop (non-visible window station)"; }

/* Window at (x, 0): the main one at 0; extra ones to its right, never overlapping (a covered flip-model window is the
   documented ~2 s FIFO block). */
static int win_open_at(Win *w, int x)
{
    HWND h = make_window(x);
    w->kind = RHIFT_WINDOW_WIN32_HWND;
    w->window = h;
    w->display = GetModuleHandleW(NULL);
    return h != NULL;
}

static void win_resize(Win *w, uint32_t width, uint32_t height)
{
    SetWindowPos((HWND)w->window, NULL, 0, 0, (int)width, (int)height, SWP_NOMOVE | SWP_NOZORDER | SWP_NOACTIVATE);
    pump();
}

/* 1 = minimized (restore with win_restore), 0 = not supported on this window system. */
static int win_minimize(Win *w)
{
    ShowWindow((HWND)w->window, SW_MINIMIZE);
    pump();
    return 1;
}

static void win_restore(Win *w)
{
    ShowWindow((HWND)w->window, SW_SHOWNOACTIVATE);
    pump();
}

/* The host's view of its window: client size; returns 1 when minimized (iconic). */
static int win_client(Win *w, uint32_t *width, uint32_t *height)
{
    RECT r;
    memset(&r, 0, sizeof r);
    GetClientRect((HWND)w->window, &r);
    *width = (uint32_t)(r.right - r.left);
    *height = (uint32_t)(r.bottom - r.top);
    return IsIconic((HWND)w->window) != 0;
}

static void win_close(Win *w)
{
    DestroyWindow((HWND)w->window);
    pump();
}

static void win_shutdown(void) {}

/* DComp host window: no redirection bitmap (the visual tree is all that shows). 0 = not available. */
static int win_open_dcomp(Win *w)
{
    HWND h = CreateWindowExW(WS_EX_TOOLWINDOW | WS_EX_NOACTIVATE | WS_EX_TOPMOST | WS_EX_NOREDIRECTIONBITMAP,
                             L"RhiftPresentTest", L"rhift dcomp test", WS_POPUP, TARGET, 0, TARGET, TARGET, NULL, NULL,
                             GetModuleHandleW(NULL), NULL);
    if (h) {
        ShowWindow(h, SW_SHOWNOACTIVATE);
        pump();
    }
    w->kind = RHIFT_WINDOW_WIN32_HWND;
    w->window = h;
    w->display = GetModuleHandleW(NULL);
    return h != NULL;
}
#else
/* Xlib through dlopen (no X11 headers needed: opaque Display*, Window = XID = unsigned long). */
static struct {
    void *lib;
    void *dpy;
    void *(*OpenDisplay)(const char *);
    int (*CloseDisplay)(void *);
    unsigned long (*DefaultRootWindow)(void *);
    unsigned long (*CreateSimpleWindow)(void *, unsigned long, int, int, unsigned, unsigned, unsigned, unsigned long,
                                        unsigned long);
    int (*MapWindow)(void *, unsigned long);
    int (*ResizeWindow)(void *, unsigned long, unsigned, unsigned);
    int (*DestroyWindow)(void *, unsigned long);
    int (*Sync)(void *, int);
    int (*Pending)(void *);
    int (*NextEvent)(void *, void *);
    int (*GetGeometry)(void *, unsigned long, unsigned long *, int *, int *, unsigned *, unsigned *, unsigned *,
                       unsigned *);
    void *(*SetErrorHandler)(int (*)(void *, void *));
    int x_errors;       /* X protocol errors seen (own handler; Xlib's default one exits the process) */
    int settle_waits;   /* resizes whose geometry lagged XSync (a window manager applies them: WSLg) */
    double settle_max;  /* longest such wait, ms */
} g_x;

static int x_sym(void *fn_ptr, size_t size, const char *name)
{
    void *sym = dlsym(g_x.lib, name);
    if (sym) memcpy(fn_ptr, &sym, size); /* object -> function pointer without a -pedantic cast */
    return sym != NULL;
}
#define X_SYM(f) x_sym(&g_x.f, sizeof g_x.f, "X" #f)

static void pump(void)
{
    long ev[24]; /* sizeof(XEvent) = 24 longs */
    while (g_x.dpy && g_x.Pending(g_x.dpy)) g_x.NextEvent(g_x.dpy, ev);
}

static int x_error(void *dpy, void *ev)
{
    (void)dpy; (void)ev;
    g_x.x_errors++;
    return 0;
}

static const char *win_unavailable(void)
{
    const char *d = getenv("DISPLAY");
    if (!d || !d[0]) return "no X display ($DISPLAY unset)";
    g_x.lib = dlopen("libX11.so.6", RTLD_NOW | RTLD_LOCAL);
    if (!g_x.lib) return "libX11.so.6 not loadable";
    int ok = X_SYM(OpenDisplay) && X_SYM(CloseDisplay) && X_SYM(DefaultRootWindow) && X_SYM(CreateSimpleWindow) &&
             X_SYM(MapWindow) && X_SYM(ResizeWindow) && X_SYM(DestroyWindow) && X_SYM(Sync) && X_SYM(Pending) &&
             X_SYM(NextEvent) && X_SYM(GetGeometry) && X_SYM(SetErrorHandler);
    if (!ok) return "libX11.so.6 lacks an Xlib entry point";
    g_x.dpy = g_x.OpenDisplay(NULL);
    if (!g_x.dpy) return "XOpenDisplay failed ($DISPLAY has no server)";
    g_x.SetErrorHandler(x_error);
    return NULL;
}

/* H.2c: wait (bounded, 2 s) until the server's window geometry is width x height. XSync alone is not enough: under a
   window manager (WSLg's XWayland, unlike Xvfb) XResizeWindow / XMapWindow become requests the manager applies later
   (measured on WSLg :0: lagging on most resizes, ~1 ms typical, 98 ms worst), and the Vulkan surface's
   currentExtent is that geometry, so swapchain_resize to the new size reads OUT_OF_DATE until it lands (the rule in
   src/backend/vulkan/swapchain.c3 build). Waits on the window's real size; the asserted call is never retried. */
static void win_settle(unsigned long xw, uint32_t width, uint32_t height)
{
    unsigned long root;
    int x, y;
    unsigned gw = 0, gh = 0, border, depth;
    double t0 = now_ms(), waited = 0;
    int polls = 0;
    for (;;) {
        g_x.GetGeometry(g_x.dpy, xw, &root, &x, &y, &gw, &gh, &border, &depth);
        pump();
        polls++;
        waited = now_ms() - t0;
        if ((gw == width && gh == height) || waited > 2000) break;
        gpu_sleep_ms(1);
    }
    if (gw != width || gh != height)
        printf("  X11 window: geometry %ux%u after %.0f ms, want %ux%u\n", gw, gh, waited, width, height);
    EXPECT_TRUE(gw == width && gh == height);
    if (polls > 1) g_x.settle_waits++;
    if (polls > 1 && waited > g_x.settle_max) g_x.settle_max = waited;
}

static int win_open_at(Win *w, int x)
{
    unsigned long xw = g_x.CreateSimpleWindow(g_x.dpy, g_x.DefaultRootWindow(g_x.dpy), x, 0, TARGET, TARGET, 0, 0, 0);
    if (!xw) return 0;
    g_x.MapWindow(g_x.dpy, xw);
    g_x.Sync(g_x.dpy, 0);
    pump();
    win_settle(xw, TARGET, TARGET);
    w->kind = RHIFT_WINDOW_XLIB;
    w->display = g_x.dpy;
    w->window_id = xw;
    return 1;
}

static void win_resize(Win *w, uint32_t width, uint32_t height)
{
    g_x.ResizeWindow(g_x.dpy, (unsigned long)w->window_id, width, height);
    g_x.Sync(g_x.dpy, 0);
    pump();
    win_settle((unsigned long)w->window_id, width, height); /* new geometry in place before the surface is queried */
}

/* X11 test window: no window manager to iconify it (Xvfb), so the minimize case is not run here. */
static int win_minimize(Win *w)
{
    (void)w;
    return 0;
}

static void win_restore(Win *w) { (void)w; }

static int win_client(Win *w, uint32_t *width, uint32_t *height) /* unused: no minimize here */
{
    (void)w;
    *width = TARGET;
    *height = TARGET;
    return 0;
}

static void win_close(Win *w)
{
    g_x.DestroyWindow(g_x.dpy, (unsigned long)w->window_id);
    g_x.Sync(g_x.dpy, 0);
    pump();
}

static void win_shutdown(void)
{
    if (g_x.dpy && g_x.x_errors) printf("  X11: %d protocol errors (own handler)\n", g_x.x_errors);
    if (g_x.dpy && g_x.settle_waits)
        printf("  X11 window: %d resizes / maps waited for the window manager, longest %.1f ms\n",
               g_x.settle_waits, g_x.settle_max);
    if (g_x.dpy) g_x.CloseDisplay(g_x.dpy);
    g_x.dpy = NULL;
}

static int win_open_dcomp(Win *w) { return win_open_at(w, TARGET); } /* DCOMP is refused before the window is touched */
#endif

/* ---- device side ---- */

typedef struct Ctx {
    RhiftInstance inst;
    RhiftDevice dev;
    RhiftQueue q;
    RhiftCommandPool pool;
    RhiftBuffer rb, vb;
    RhiftPipelineLayout layout;
    RhiftPipeline unorm, srgb;
    const uint8_t *mapped;
    uint32_t adapter;
    int extra_live; /* live-object lines from extra devices (the final check counts the main device's) */
} Ctx;

typedef struct Push {
    float color[4];
    float offset[2];
    float scale[2];
} Push;

static void push_color(Ctx *c, RhiftCommandList l, const float *rgba)
{
    Push p;
    memset(&p, 0, sizeof p);
    memcpy(p.color, rgba, sizeof p.color);
    p.scale[0] = 1; p.scale[1] = 1;
    EXPECT(api->cmd_push_constants(c->inst, l, 0, sizeof p, &p), RHIFT_OK);
}

static RhiftBarrier barrier(uint32_t kind, uint64_t handle, uint32_t before, uint32_t after)
{
    RhiftBarrier b;
    memset(&b, 0, sizeof b);
    b.kind = kind;
    b.handle = handle;
    b.access_before = before;
    b.access_after = after;
    return b;
}

static RhiftSwapchainImage image_out(void)
{
    RhiftSwapchainImage i;
    memset(&i, 0, sizeof i);
    i.size = sizeof i;
    return i;
}

/* ---- H.2d: per-call timing of the main thread's acquire / submit / wait / present / resize (R140 ~2 s stall hunt).
   Every call is recorded in a buffer (no printing while frames run: it would perturb the timing) and summarised at
   the end: per kind the call count + max, the calls >= 500 ms, and each call >= 250 ms with its section + start time.
   RHIFT_PRESENT_TRACE=1 also dumps every call. Measured only, never asserted (a stall is the OS's, not a result). */
enum { T_ACQ, T_SUB, T_WAIT, T_PRES, T_RESIZE, T_KINDS };
static const char *const k_tkind[T_KINDS] = { "acquire", "submit", "wait", "present", "resize" };
#define TRACE_CAP 8192
typedef struct TimeEv {
    const char *section;
    int kind;
    int status;
    double at, ms;
} TimeEv;
static struct {
    const char *section;
    double t0;
    int n, dropped;
    uint32_t calls[T_KINDS], over[T_KINDS];
    double max[T_KINDS];
    TimeEv ev[TRACE_CAP];
} g_t;

static void t_note(int kind, double start, RhiftStatus s)
{
    double ms = now_ms() - start;
    g_t.calls[kind]++;
    if (ms > g_t.max[kind]) g_t.max[kind] = ms;
    if (ms >= 500.0) g_t.over[kind]++;
    if (g_t.n < TRACE_CAP) g_t.ev[g_t.n++] = (TimeEv){ g_t.section, kind, s, start - g_t.t0, ms };
    else g_t.dropped++;
}

static RhiftStatus t_acquire(RhiftInstance inst, RhiftDevice dev, RhiftSwapchain sc, uint64_t timeout_ns,
                             RhiftSwapchainImage *out)
{
    double t = now_ms();
    RhiftStatus s = api->swapchain_acquire(inst, dev, sc, timeout_ns, out);
    t_note(T_ACQ, t, s);
    return s;
}

static RhiftStatus t_submit(RhiftInstance inst, RhiftQueue q, const RhiftSubmitDesc *d, uint64_t *serial)
{
    double t = now_ms();
    RhiftStatus s = api->queue_submit(inst, q, d, serial);
    t_note(T_SUB, t, s);
    return s;
}

static RhiftStatus t_wait(RhiftInstance inst, RhiftDevice dev, RhiftQueue q, uint64_t serial, uint64_t timeout_ns)
{
    double t = now_ms();
    RhiftStatus s = api->queue_wait(inst, dev, q, serial, timeout_ns);
    t_note(T_WAIT, t, s);
    return s;
}

static RhiftStatus t_present(RhiftInstance inst, RhiftDevice dev, RhiftSwapchain sc)
{
    double t = now_ms();
    RhiftStatus s = api->swapchain_present(inst, dev, sc);
    t_note(T_PRES, t, s);
    return s;
}

static RhiftStatus t_resize(RhiftInstance inst, RhiftDevice dev, RhiftSwapchain sc, uint32_t w, uint32_t h)
{
    double t = now_ms();
    RhiftStatus s = api->swapchain_resize(inst, dev, sc, w, h);
    t_note(T_RESIZE, t, s);
    return s;
}

static void t_section(const char *name) { g_t.section = name; }

static void t_report(void)
{
    uint32_t over = 0;
    printf("  timing:");
    for (int k = 0; k < T_KINDS; k++) {
        printf(" %s %u max %.1f ms%s", k_tkind[k], g_t.calls[k], g_t.max[k], k + 1 < T_KINDS ? "," : "");
        over += g_t.over[k];
    }
    printf("; calls >= 500 ms: %u\n", over);
    int trace = env_or("RHIFT_PRESENT_TRACE", "")[0] == '1';
    for (int i = 0; i < g_t.n; i++) {
        const TimeEv *e = &g_t.ev[i];
        if (trace || e->ms >= 250.0)
            printf("    %s %s %s at %.1f ms: %.3f ms, status %d\n", trace ? "call" : "slow call", e->section ? e->section : "-",
                   k_tkind[e->kind], e->at, e->ms, e->status);
    }
    if (g_t.dropped) printf("    (%d calls past the trace buffer)\n", g_t.dropped);
}

/* One frame into the acquired image: clear (+ the triangle scene when `pipe` is set, at 64x64), optional readback
   (image -> COPY_SRC -> rb), image -> PRESENT, submit listing `sc`, present. `before` = the image's access (0 the
   first time each image is used after create / resize, PRESENT after). Returns the present status. */
static uint32_t g_submit_flags; /* frame()'s submit flags (H.1 B4: TEST_HOLD) */

static RhiftStatus frame(Ctx *c, RhiftSwapchain sc, const RhiftSwapchainImage *img, uint32_t w, uint32_t h,
                         uint32_t before, RhiftPipeline pipe, int readback)
{
    RhiftCommandListDesc cd = { sizeof cd, 0 };
    RhiftCommandList l = { 0 };
    EXPECT(api->command_list_begin(c->inst, c->pool, &cd, &l), RHIFT_OK);
    RhiftBarrier b = barrier(RHIFT_BARRIER_KIND_TEXTURE, img->texture.v, before, RHIFT_ACCESS_BIT_COLOR_ATTACHMENT);
    b.flags = RHIFT_BARRIER_FLAG_DISCARD;
    EXPECT(api->cmd_barrier(c->inst, l, &b, 1), RHIFT_OK);
    RhiftColorAttachment ca;
    memset(&ca, 0, sizeof ca);
    ca.view = img->view;
    ca.load_op = RHIFT_LOAD_OP_CLEAR;
    ca.store_op = RHIFT_STORE_OP_STORE;
    memcpy(ca.clear, k_clear, sizeof ca.clear);
    RhiftRenderingDesc rdesc = { sizeof rdesc, 0, { 0, 0, w, h }, &ca, 1, 0 };
    EXPECT(api->cmd_begin_rendering(c->inst, l, &rdesc), RHIFT_OK);
    if (pipe.v) {
        uint64_t off = 0;
        EXPECT(api->cmd_set_pipeline(c->inst, l, pipe), RHIFT_OK);
        EXPECT(api->cmd_bind_vertex_buffers(c->inst, l, 0, 1, &c->vb, &off), RHIFT_OK);
        push_color(c, l, k_tri);
        EXPECT(api->cmd_draw(c->inst, l, 3, 1, 0, 0), RHIFT_OK);
        push_color(c, l, k_culled);
        EXPECT(api->cmd_draw(c->inst, l, 3, 1, 3, 0), RHIFT_OK);
    }
    EXPECT(api->cmd_end_rendering(c->inst, l), RHIFT_OK);
    uint32_t last = RHIFT_ACCESS_BIT_COLOR_ATTACHMENT;
    if (readback) {
        b = barrier(RHIFT_BARRIER_KIND_TEXTURE, img->texture.v, last, RHIFT_ACCESS_BIT_COPY_SRC);
        EXPECT(api->cmd_barrier(c->inst, l, &b, 1), RHIFT_OK);
        last = RHIFT_ACCESS_BIT_COPY_SRC;
        EXPECT(api->cmd_copy_texture_to_buffer(c->inst, l, &(RhiftBufferTextureCopy){
                .size = sizeof(RhiftBufferTextureCopy), .texture = img->texture, .buffer = c->rb, .row_pitch = PITCH }), RHIFT_OK);
        b = barrier(RHIFT_BARRIER_KIND_BUFFER, c->rb.v, RHIFT_ACCESS_BIT_COPY_DST, RHIFT_ACCESS_BIT_HOST_READ);
        EXPECT(api->cmd_barrier(c->inst, l, &b, 1), RHIFT_OK);
    }
    b = barrier(RHIFT_BARRIER_KIND_TEXTURE, img->texture.v, last, RHIFT_ACCESS_BIT_PRESENT);
    EXPECT(api->cmd_barrier(c->inst, l, &b, 1), RHIFT_OK);
    EXPECT(api->command_list_end(c->inst, l), RHIFT_OK);
    RhiftSubmitDesc sub;
    memset(&sub, 0, sizeof sub);
    sub.size = sizeof sub;
    sub.lists = &l;
    sub.list_count = 1;
    sub.swapchains = &sc;
    sub.swapchain_count = 1;
    sub.flags = g_submit_flags;
    uint64_t serial = 0;
    EXPECT(t_submit(c->inst, c->q, &sub, &serial), RHIFT_OK);
    if (readback && serial) EXPECT(t_wait(c->inst, c->dev, c->q, serial, RHIFT_TIMEOUT_INFINITE), RHIFT_OK);
    RhiftStatus s = t_present(c->inst, c->dev, sc);
    pump();
    return s;
}

/* Readback rows (BGRA) -> tight RGBA. */
static void read_rgba(Ctx *c, uint8_t *img)
{
    for (uint32_t y = 0; y < TARGET; y++)
        for (uint32_t x = 0; x < TARGET; x++) {
            const uint8_t *s = c->mapped + (size_t)y * PITCH + x * 4;
            uint8_t *d = img + ((size_t)y * TARGET + x) * 4;
            d[0] = s[2]; d[1] = s[1]; d[2] = s[0]; d[3] = s[3];
        }
}

static RhiftSwapchainDesc sc_desc(const Win *w, uint32_t view_format)
{
    RhiftSwapchainDesc d;
    memset(&d, 0, sizeof d);
    d.size = sizeof d;
    d.window.kind = w->kind;
    d.window.window = w->window;
    d.window.display = w->display;
    d.window.window_id = w->window_id;
    d.width = TARGET;
    d.height = TARGET;
    d.format = RHIFT_FORMAT_BGRA8_UNORM;
    d.view_format = view_format;
    d.view_formats[0] = view_format;
    d.usage = RHIFT_TEXTURE_USAGE_COLOR_ATTACHMENT | RHIFT_TEXTURE_USAGE_COPY_SRC;
    return d;
}

static RhiftPipeline make_pipeline(Ctx *c, const Blob *blobs, uint32_t format)
{
    RhiftVertexStream stream = { GPU_SHADERS_ATTR_VS_VERTEX_STRIDE, 0, 0 };
    RhiftVertexAttr attrs[2] = {
        { GPU_SHADERS_ATTR_VS_IN_POSITION_LOCATION, GPU_SHADERS_ATTR_VS_IN_POSITION_SEMANTIC_INDEX,
          GPU_SHADERS_ATTR_VS_IN_POSITION_SEMANTIC, RHIFT_VERTEX_FORMAT_FLOAT32X2, GPU_SHADERS_ATTR_VS_IN_POSITION_OFFSET,
          0, 0 },
        { GPU_SHADERS_ATTR_VS_IN_UV_LOCATION, GPU_SHADERS_ATTR_VS_IN_UV_SEMANTIC_INDEX, GPU_SHADERS_ATTR_VS_IN_UV_SEMANTIC,
          RHIFT_VERTEX_FORMAT_FLOAT32X2, GPU_SHADERS_ATTR_VS_IN_UV_OFFSET, 0, 0 },
    };
    RhiftGraphicsPipelineDesc pd;
    memset(&pd, 0, sizeof pd);
    pd.size = sizeof pd;
    pd.layout = c->layout;
    pd.vertex = shader(&blobs[0], GPU_SHADERS_BLOB_ATTR_VS);
    pd.fragment = shader(&blobs[1], GPU_SHADERS_BLOB_TRI_PS);
    pd.streams = &stream;
    pd.stream_count = 1;
    pd.attrs = attrs;
    pd.attr_count = 2;
    pd.cull_mode = RHIFT_CULL_BACK;
    pd.front_face = RHIFT_FRONT_FACE_CW;
    pd.color_count = 1;
    pd.colors[0].format = format;
    RhiftPipeline p = { 0 };
    EXPECT(api->graphics_pipeline_create(c->inst, c->dev, &pd, &p), RHIFT_OK);
    return p;
}

static int g_compared;

static void check_golden(const uint8_t *got)
{
    static uint8_t want[IMG_BYTES];
    analytic(want);
    GoldenDiff d = golden_compare(want, got, TARGET, TARGET, 0);
    printf("  golden: vs analytic %u px over, max delta %u\n", d.count, d.max_delta);
    check_status(d.count ? 1 : 0, 0, "triangle vs analytic", __LINE__);
    char root[GOLDEN_PATH_BYTES], path[GOLDEN_PATH_BYTES];
    int missing = 0;
    int ok = golden_root(root, sizeof root) && golden_join(path, sizeof path, root, "tests/gpu/golden/", "triangle.pam") &&
             golden_pam_read(path, TARGET, TARGET, want, &missing);
    check_status(ok ? 0 : 1, 0, "golden triangle.pam readable", __LINE__);
    if (!ok) return;
    g_compared++;
    d = golden_compare(want, got, TARGET, TARGET, 0);
    printf("    vs golden %u px over, max delta %u\n", d.count, d.max_delta);
    if (d.count) fprintf(stderr, "gpu_present FAIL: first over-tolerance pixel (%u, %u)\n", d.first_x, d.first_y);
    check_status(d.count ? 1 : 0, 0, "triangle vs golden", __LINE__);
}

static int close_to(const uint8_t *p, int r, int g, int b)
{
    return abs(p[0] - r) <= 1 && abs(p[1] - g) <= 1 && abs(p[2] - b) <= 1 && p[3] == 255;
}

/* ---- H0d: present modes, WAITABLE, DCOMP + PREMULTIPLIED, the image tail ---- */

/* Bounded acquire (WAITABLE acquire waits up to this; a stuck frame fails the test instead of hanging it). */
#define WAIT_TIMEOUT_NS 2000000000ull
#define H0D_FRAMES 30

/* Acquire (timeout_ns) + one clear frame. `access` per image index (0 after create / resize). Adds wait_ns. */
static RhiftStatus h0d_frame(Ctx *c, RhiftSwapchain sc, uint64_t timeout_ns, uint32_t w, uint32_t h, uint32_t *access,
                             uint64_t *wait_ns, RhiftSwapchainImage *out)
{
    RhiftSwapchainImage im = image_out();
    RhiftStatus s = t_acquire(c->inst, c->dev, sc, timeout_ns, &im);
    if (out) *out = im;
    if (s != RHIFT_OK) return s;
    if (wait_ns) *wait_ns += im.wait_ns;
    uint32_t i = im.index % RHIFT_MAX_SWAPCHAIN_IMAGES;
    s = frame(c, sc, &im, w, h, access[i], (RhiftPipeline){ 0 }, 0);
    access[i] = RHIFT_ACCESS_BIT_PRESENT;
    return s;
}

/* Create (expect OK or UNSUPPORTED with the INFO reason line). Returns the status; sc set on OK. */
static RhiftStatus h0d_create(Ctx *c, const RhiftSwapchainDesc *d, RhiftSwapchain *sc)
{
    gpu_log_watch("swapchain_create UNSUPPORTED");
    RhiftStatus s = api->swapchain_create(c->inst, c->dev, c->q, d, sc);
    int reasons = gpu_log_watch(NULL);
    EXPECT_TRUE(s == RHIFT_OK || s == RHIFT_UNSUPPORTED);
    EXPECT_TRUE(s == RHIFT_UNSUPPORTED ? reasons == 1 && sc->v == 0 : reasons == 0 && sc->v != 0);
    return s;
}

/* N frames + a resize (proves the creation flags are repeated) + frames at the new extent + back, then destroy. */
static void h0d_run(Ctx *c, RhiftSwapchain sc, Win *wnd, int frames, uint64_t timeout_ns, uint64_t *wait_ns)
{
    uint32_t access[RHIFT_MAX_SWAPCHAIN_IMAGES] = { 0 };
    RhiftSwapchainImage im;
    for (int f = 0; f < frames; f++) {
        EXPECT(h0d_frame(c, sc, timeout_ns, TARGET, TARGET, access, wait_ns, &im), RHIFT_OK);
        if (!im.texture.v) return;
        EXPECT_TRUE(im.image_count >= 2 && im.image_count <= RHIFT_MAX_SWAPCHAIN_IMAGES && im.index < im.image_count);
    }
    win_resize(wnd, 48, 40);
    EXPECT(t_resize(c->inst, c->dev, sc, 48, 40), RHIFT_OK);
    memset(access, 0, sizeof access);
    for (int f = 0; f < 3; f++) EXPECT(h0d_frame(c, sc, timeout_ns, 48, 40, access, wait_ns, NULL), RHIFT_OK);
    win_resize(wnd, TARGET, TARGET);
    EXPECT(t_resize(c->inst, c->dev, sc, TARGET, TARGET), RHIFT_OK);
    memset(access, 0, sizeof access);
    EXPECT(h0d_frame(c, sc, timeout_ns, TARGET, TARGET, access, wait_ns, NULL), RHIFT_OK);
    EXPECT(api->swapchain_destroy(c->inst, c->dev, sc), RHIFT_OK);
}

static int g_software; /* the tested adapter is RHIFT_ADAPTER_TYPE_SOFTWARE */

/* H.1 B4 / C7: thread B's releasing submit, made while thread A's acquire waits. */
typedef struct Release {
    Ctx *c;
    RhiftSwapchain sc;
    RhiftStatus status;
    RhiftStatus pin[3]; /* H.2a: 2nd acquire / resize / destroy while the acquire is parked */
    double at_ms; /* when the submit returned, from the release thread's start */
} Release;

static void release_main(void *p)
{
    Release *r = (Release *)p;
    double t0 = now_ms();
    gpu_sleep_ms(300);
    /* The acquire is parked (it cannot finish before the submit below): the swapchain is pinned. Destroy last, so an
       unpinned swapchain would show as a wrong status before it is freed. */
    RhiftSwapchainImage im = image_out();
    r->pin[0] = api->swapchain_acquire(r->c->inst, r->c->dev, r->sc, 0, &im);
    r->pin[1] = api->swapchain_resize(r->c->inst, r->c->dev, r->sc, TARGET / 2, TARGET / 2);
    r->pin[2] = api->swapchain_destroy(r->c->inst, r->c->dev, r->sc);
    RhiftSubmitDesc sd;
    memset(&sd, 0, sizeof sd);
    sd.size = sizeof sd;
    uint64_t serial = 0;
    r->status = api->queue_submit(r->c->inst, r->c->q, &sd, &serial); /* no TEST_HOLD: lets the held frame run */
    r->at_ms = now_ms() - t0;
}

/* H.1 B4 / C7 (D3D12): the acquire's frame-latency wait must not hold the instance lock. WAITABLE latency 1; frame 0
   submitted with TEST_HOLD, so its present cannot finish and the next acquire waits; only another thread's plain
   submit (300 ms later) releases it. Old code: that submit blocked on the instance lock the waiting acquire held ->
   acquire TIMEOUT after 3 s. Now: acquire OK in ~300 ms, the submit returns while the acquire still waits. H.2a:
   before its submit, the release thread checks the pin: 2nd acquire / resize / destroy -> INVALID_ARG. */
static void test_acquire_unlocked(Ctx *c, Win *wnd)
{
    RhiftSwapchainDesc sd = sc_desc(wnd, 0);
    sd.flags = RHIFT_SWAPCHAIN_FLAG_WAITABLE;
    sd.max_latency = 1;
    RhiftSwapchain sc = { 0 };
    EXPECT(api->swapchain_create(c->inst, c->dev, c->q, &sd, &sc), RHIFT_OK);
    if (!sc.v) return;
    uint32_t access[RHIFT_MAX_SWAPCHAIN_IMAGES] = { 0 };
    g_submit_flags = RHIFT_SUBMIT_FLAG_TEST_HOLD;
    EXPECT(h0d_frame(c, sc, WAIT_TIMEOUT_NS, TARGET, TARGET, access, NULL, NULL), RHIFT_OK);
    g_submit_flags = 0;
    Release rel = { c, sc, RHIFT_INTERNAL, { RHIFT_OK, RHIFT_OK, RHIFT_OK }, 0 };
    GpuThread t;
    memset(&t, 0, sizeof t);
    EXPECT_TRUE(gpu_thread_start(&t, release_main, &rel));
    double t0 = now_ms();
    RhiftSwapchainImage im = image_out();
    RhiftStatus s = api->swapchain_acquire(c->inst, c->dev, sc, 3000000000ull, &im);
    double t_acq = now_ms() - t0;
    EXPECT_TRUE(gpu_thread_join(&t, 10000));
    EXPECT(s, RHIFT_OK);
    EXPECT(rel.status, RHIFT_OK);
    for (int k = 0; k < 3; k++) EXPECT(rel.pin[k], RHIFT_INVALID_ARG); /* H.2a: pinned while the acquire waits */
    EXPECT_TRUE(t_acq < 2500.0 && rel.at_ms < 2500.0);
    printf("  acquire while another thread submits (H.1 B4): %s in %.1f ms, release submit returned at %.1f ms\n",
           s == RHIFT_OK ? "OK" : "failed", t_acq, rel.at_ms);
    if (s == RHIFT_OK) {
        uint32_t i = im.index % RHIFT_MAX_SWAPCHAIN_IMAGES;
        EXPECT(frame(c, sc, &im, TARGET, TARGET, access[i], (RhiftPipeline){ 0 }, 0), RHIFT_OK);
    }
    EXPECT(api->swapchain_destroy(c->inst, c->dev, sc), RHIFT_OK);
}

static void test_h0d(Ctx *c, Win *wnd)
{
    int d3d = test_backend() == RHIFT_BACKEND_D3D12;
#ifdef _WIN32
    int mailbox_required = d3d;
#else
    int mailbox_required = g_software; /* lavapipe X11 offers MAILBOX with 4+ images (refused by the old cap of 3) */
#endif
    static const char *names[3] = { "fifo", "mailbox", "immediate" };
    t_section("h0d modes");

    /* modes: create = query. FIFO always; D3D12 MAILBOX (SyncInterval 0, no tearing) always. */
    for (uint32_t m = RHIFT_PRESENT_FIFO; m <= RHIFT_PRESENT_IMMEDIATE; m++) {
        RhiftSwapchainDesc sd = sc_desc(wnd, 0);
        sd.present_mode = m;
        RhiftSwapchain sc = { 0 };
        double t0 = now_ms();
        RhiftStatus s = h0d_create(c, &sd, &sc);
        if (m == RHIFT_PRESENT_FIFO || (mailbox_required && m == RHIFT_PRESENT_MAILBOX)) EXPECT(s, RHIFT_OK);
        if (s == RHIFT_OK) h0d_run(c, sc, wnd, H0D_FRAMES, RHIFT_TIMEOUT_INFINITE, NULL);
        printf("  mode %s: %s, %.1f ms\n", names[m], s == RHIFT_OK ? "OK (frames + resize)" : "UNSUPPORTED", now_ms() - t0);
    }

    t_section("h0d waitable");
    /* WAITABLE max_latency 1. D3D12: (a) acquire waits (finite timeout, wait_ns summed), (b) the host waits on the
       handle + acquire(0) (no second wait: no deadlock at latency 1), then resize. Vulkan: UNSUPPORTED (M1-OC8). */
    {
        RhiftSwapchainDesc sd = sc_desc(wnd, 0);
        sd.flags = RHIFT_SWAPCHAIN_FLAG_WAITABLE;
        sd.max_latency = 1;
        RhiftSwapchain sc = { 0 };
        RhiftStatus s = h0d_create(c, &sd, &sc);
        EXPECT(s, d3d ? RHIFT_OK : RHIFT_UNSUPPORTED);
        if (s == RHIFT_OK) {
            uint64_t handle = 0;
            EXPECT(api->swapchain_wait_handle(c->inst, c->dev, sc, &handle), RHIFT_OK);
            EXPECT_TRUE(handle != 0);
            uint32_t access[RHIFT_MAX_SWAPCHAIN_IMAGES] = { 0 };
            uint64_t acq_wait = 0;
            double t0 = now_ms();
            for (int f = 0; f < H0D_FRAMES; f++)
                EXPECT(h0d_frame(c, sc, WAIT_TIMEOUT_NS, TARGET, TARGET, access, &acq_wait, NULL), RHIFT_OK);
            double t_acq = now_ms() - t0;
            int host_ok = 0;
            uint64_t zero_wait = 0;
            t0 = now_ms();
#ifdef _WIN32
            for (int f = 0; f < H0D_FRAMES; f++) {
                host_ok += WaitForSingleObject((HANDLE)(uintptr_t)handle, 2000) == WAIT_OBJECT_0;
                EXPECT(h0d_frame(c, sc, 0, TARGET, TARGET, access, &zero_wait, NULL), RHIFT_OK);
            }
#endif
            EXPECT_TRUE(host_ok == H0D_FRAMES && zero_wait == 0);
            printf("  waitable (latency 1): acquire-wait %d frames %.1f ms (wait_ns avg %.3f ms); host-wait %d/%d "
                   "frames %.1f ms\n", H0D_FRAMES, t_acq, (double)acq_wait / H0D_FRAMES / 1e6, host_ok, H0D_FRAMES,
                   now_ms() - t0);
            h0d_run(c, sc, wnd, 2, WAIT_TIMEOUT_NS, NULL);
        }
        sd.flags = 0; sd.max_latency = 0;
        uint64_t h = 7;
        EXPECT(api->swapchain_create(c->inst, c->dev, c->q, &sd, &sc), RHIFT_OK);
        EXPECT(api->swapchain_wait_handle(c->inst, c->dev, sc, &h), RHIFT_INVALID_ARG); /* not WAITABLE */
        EXPECT_TRUE(h == 0);
        EXPECT(api->swapchain_destroy(c->inst, c->dev, sc), RHIFT_OK);
    }

    /* PREMULTIPLIED without DCOMP: D3D12 UNSUPPORTED (flip-model HWND swapchains are opaque); Vulkan per surface. */
    {
        RhiftSwapchainDesc sd = sc_desc(wnd, 0);
        sd.alpha = RHIFT_ALPHA_PREMULTIPLIED;
        RhiftSwapchain sc = { 0 };
        RhiftStatus s = h0d_create(c, &sd, &sc);
        if (d3d) EXPECT(s, RHIFT_UNSUPPORTED);
        if (s == RHIFT_OK) h0d_run(c, sc, wnd, 3, RHIFT_TIMEOUT_INFINITE, NULL);
        printf("  premultiplied (no dcomp): %s\n", s == RHIFT_OK ? "OK" : "UNSUPPORTED");
    }

    /* DCOMP + PREMULTIPLIED on a fresh window (a window that had an HWND swapchain keeps its redirection). */
    {
        Win dw;
        memset(&dw, 0, sizeof dw);
        int opened = win_open_dcomp(&dw);
        EXPECT_TRUE(opened);
        if (opened) {
            RhiftSwapchainDesc sd = sc_desc(&dw, 0);
            sd.composition = RHIFT_COMPOSITION_DCOMP;
            sd.alpha = RHIFT_ALPHA_PREMULTIPLIED;
            RhiftSwapchain sc = { 0 };
            RhiftStatus s;
            if (dw.kind == RHIFT_WINDOW_WIN32_HWND) {
                s = h0d_create(c, &sd, &sc);
                EXPECT(s, d3d ? RHIFT_OK : RHIFT_UNSUPPORTED);
            } else { /* DCOMP needs an HWND: shape error */
                s = api->swapchain_create(c->inst, c->dev, c->q, &sd, &sc);
                EXPECT(s, RHIFT_INVALID_ARG);
            }
            double t0 = now_ms();
            if (s == RHIFT_OK) h0d_run(c, sc, &dw, 10, RHIFT_TIMEOUT_INFINITE, NULL);
            printf("  dcomp + premultiplied: %s, %.1f ms\n", s == RHIFT_OK ? "OK (frames + resize)" : "refused",
                   now_ms() - t0);
            win_close(&dw);
        }
    }

    /* SUBOPTIMAL through the test hook (TEST_HOOKS instance): set at the acquire after a present, 0 after resize. */
    t_section("h0d suboptimal");
    {
        RhiftSwapchainDesc sd = sc_desc(wnd, 0);
        sd.flags = RHIFT_SWAPCHAIN_FLAG_TEST_SUBOPTIMAL;
        RhiftSwapchain sc = { 0 };
        EXPECT(api->swapchain_create(c->inst, c->dev, c->q, &sd, &sc), RHIFT_OK);
        uint32_t access[RHIFT_MAX_SWAPCHAIN_IMAGES] = { 0 };
        RhiftSwapchainImage im;
        EXPECT(h0d_frame(c, sc, RHIFT_TIMEOUT_INFINITE, TARGET, TARGET, access, NULL, &im), RHIFT_OK);
        EXPECT_TRUE(im.flags == 0); /* nothing presented yet */
        EXPECT(h0d_frame(c, sc, RHIFT_TIMEOUT_INFINITE, TARGET, TARGET, access, NULL, &im), RHIFT_OK);
        EXPECT_TRUE(im.flags == RHIFT_SWAPCHAIN_IMAGE_FLAG_SUBOPTIMAL);
        EXPECT(t_resize(c->inst, c->dev, sc, TARGET, TARGET), RHIFT_OK);
        im = image_out();
        EXPECT(t_acquire(c->inst, c->dev, sc, RHIFT_TIMEOUT_INFINITE, &im), RHIFT_OK);
        EXPECT_TRUE(im.flags == 0);
        if (im.texture.v) {
            memset(access, 0, sizeof access);
            EXPECT(frame(c, sc, &im, TARGET, TARGET, 0, (RhiftPipeline){ 0 }, 0), RHIFT_OK);
        }
        EXPECT(api->swapchain_destroy(c->inst, c->dev, sc), RHIFT_OK);
    }

    /* H.1 A3: the window resizes mid-frame (acquired, never submitted): resize gives the image back, frames go on
       (bounded acquires: a frame slot or acquire semaphore the drop leaked would TIMEOUT / trip validation), and
       destroy mid-frame is clean. Plain FIFO, then (D3D12) WAITABLE latency 1, where the acquire's frame-latency slot
       must be credited back or the next acquire waits forever. */
    t_section("h0d mid-frame resize");
    for (int waitable = 0; waitable <= d3d; waitable++) {
        RhiftSwapchainDesc sd = sc_desc(wnd, 0);
        if (waitable) { sd.flags = RHIFT_SWAPCHAIN_FLAG_WAITABLE; sd.max_latency = 1; }
        RhiftSwapchain sc = { 0 };
        EXPECT(api->swapchain_create(c->inst, c->dev, c->q, &sd, &sc), RHIFT_OK);
        uint32_t access[RHIFT_MAX_SWAPCHAIN_IMAGES] = { 0 };
        for (int round = 0; round < 3; round++) {
            RhiftSwapchainImage im = image_out();
            EXPECT(t_acquire(c->inst, c->dev, sc, WAIT_TIMEOUT_NS, &im), RHIFT_OK);
            EXPECT(t_resize(c->inst, c->dev, sc, TARGET, TARGET), RHIFT_OK);
            memset(access, 0, sizeof access);
            for (int f = 0; f < 3; f++)
                EXPECT(h0d_frame(c, sc, WAIT_TIMEOUT_NS, TARGET, TARGET, access, NULL, NULL), RHIFT_OK);
        }
        RhiftSwapchainImage im = image_out();
        EXPECT(t_acquire(c->inst, c->dev, sc, WAIT_TIMEOUT_NS, &im), RHIFT_OK);
        EXPECT(api->swapchain_destroy(c->inst, c->dev, sc), RHIFT_OK);
    }

    t_section("h0d unlocked acquire");
    if (d3d) test_acquire_unlocked(c, wnd);
}

/* ---- H.2d: swapchain edge cases ---- */

#define CHAIN_FRAMES 20 /* > 2 x the Vulkan acquire-semaphore ring (MAX images + 1): every ring slot reused */

/* n-image chain: CHAIN_FRAMES frames, resize there and back with frames between, destroy. */
static void h2d_chain(Ctx *c, Win *wnd, uint32_t n, uint32_t mode)
{
    RhiftSwapchainDesc sd = sc_desc(wnd, 0);
    sd.image_count = n;
    sd.present_mode = mode;
    RhiftSwapchain sc = { 0 };
    RhiftStatus s = api->swapchain_create(c->inst, c->dev, c->q, &sd, &sc);
    printf("  chain %u (%s): create %d\n", n, mode == RHIFT_PRESENT_MAILBOX ? "mailbox" : "fifo", s);
    EXPECT(s, RHIFT_OK);
    if (s != RHIFT_OK) return;
    uint32_t access[RHIFT_MAX_SWAPCHAIN_IMAGES] = { 0 };
    uint32_t seen = 0, count = 0, distinct = 0;
    RhiftSwapchainImage im;
    for (int f = 0; f < CHAIN_FRAMES; f++) {
        EXPECT(h0d_frame(c, sc, WAIT_TIMEOUT_NS, TARGET, TARGET, access, NULL, &im), RHIFT_OK);
        if (!im.texture.v) break;
        count = im.image_count;
        seen |= 1u << (im.index % 32);
    }
    win_resize(wnd, 48, 40);
    EXPECT(t_resize(c->inst, c->dev, sc, 48, 40), RHIFT_OK);
    memset(access, 0, sizeof access);
    for (int f = 0; f < 3; f++) EXPECT(h0d_frame(c, sc, WAIT_TIMEOUT_NS, 48, 40, access, NULL, &im), RHIFT_OK);
    EXPECT_TRUE(im.image_count == count);
    win_resize(wnd, TARGET, TARGET);
    EXPECT(t_resize(c->inst, c->dev, sc, TARGET, TARGET), RHIFT_OK);
    memset(access, 0, sizeof access);
    EXPECT(h0d_frame(c, sc, WAIT_TIMEOUT_NS, TARGET, TARGET, access, NULL, NULL), RHIFT_OK);
    EXPECT(api->swapchain_destroy(c->inst, c->dev, sc), RHIFT_OK);
    for (uint32_t b = seen; b; b &= b - 1) distinct++;
    printf("  chain %u: image_count %u, %u distinct images in %d frames\n", n, count, distinct, CHAIN_FRAMES);
    EXPECT_TRUE(count >= n && count <= RHIFT_MAX_SWAPCHAIN_IMAGES);
    if (test_backend() == RHIFT_BACKEND_D3D12) EXPECT_TRUE(count == n && distinct == n); /* FLIP_DISCARD: in order */
    else EXPECT_TRUE(distinct >= 2);
}

static void test_h2d(Ctx *c, Win *wnd)
{
    int d3d = test_backend() == RHIFT_BACKEND_D3D12;
    int errors0, warnings0, errors1, warnings1;

    /* 3- and 8-image chains (FIFO). */
    t_section("h2d chains");
    h2d_chain(c, wnd, 3, RHIFT_PRESENT_FIFO);
    h2d_chain(c, wnd, RHIFT_MAX_SWAPCHAIN_IMAGES, RHIFT_PRESENT_FIFO);

    /* A second swapchain on a window that has one. */
    t_section("h2d second swapchain");
    {
        RhiftSwapchainDesc sd = sc_desc(wnd, 0);
        RhiftSwapchain a = { 0 }, b = { 0 };
        EXPECT(api->swapchain_create(c->inst, c->dev, c->q, &sd, &a), RHIFT_OK);
        gpu_log_counts(&errors0, &warnings0);
        RhiftStatus s = api->swapchain_create(c->inst, c->dev, c->q, &sd, &b);
        gpu_log_counts(&errors1, &warnings1);
        printf("  second swapchain on one window: %d (%d error lines, %d warnings)\n", s, errors1 - errors0,
               warnings1 - warnings0);
        EXPECT(s, RHIFT_INVALID_ARG);
        EXPECT_TRUE(b.v == 0 && errors1 == errors0);
        if (b.v) EXPECT(api->swapchain_destroy(c->inst, c->dev, b), RHIFT_OK);
        /* Same window, another device: the driver's answer (DXGI E_ACCESSDENIED / VK NATIVE_WINDOW_IN_USE ->
           INVALID_ARG + WARNING; Mesa's X11 WSI makes it). */
        RhiftDeviceDesc dd = device_desc(c->adapter);
        RhiftDevice d2 = { 0 };
        RhiftQueue q2 = { 0 };
        EXPECT(api->device_create(c->inst, &dd, &d2), RHIFT_OK);
        EXPECT(api->device_queue(c->inst, d2, RHIFT_QUEUE_GRAPHICS, 0, &q2), RHIFT_OK);
        RhiftSwapchain x = { 0 };
        gpu_log_counts(&errors0, &warnings0);
        RhiftStatus xs = api->swapchain_create(c->inst, d2, q2, &sd, &x);
        gpu_log_counts(&errors1, &warnings1);
        printf("  same window, other device: %d (%d error lines, %d warnings)\n", xs, errors1 - errors0,
               warnings1 - warnings0);
#ifdef _WIN32
        EXPECT(xs, RHIFT_INVALID_ARG);
#else
        EXPECT_TRUE(xs == RHIFT_INVALID_ARG || xs == RHIFT_OK);
#endif
        EXPECT_TRUE(errors1 == errors0);
        if (x.v) EXPECT(api->swapchain_destroy(c->inst, d2, x), RHIFT_OK);
        int live0 = g_log.live_lines;
        EXPECT(api->device_destroy(c->inst, d2), RHIFT_OK);
        c->extra_live += g_log.live_lines - live0;
        EXPECT(api->swapchain_destroy(c->inst, c->dev, a), RHIFT_OK);
    }

    /* Resize to an extent the window does not have. */
    t_section("h2d resize outside surface");
    {
        RhiftSwapchainDesc sd = sc_desc(wnd, 0);
        RhiftSwapchain sc = { 0 };
        EXPECT(api->swapchain_create(c->inst, c->dev, c->q, &sd, &sc), RHIFT_OK);
        uint32_t access[RHIFT_MAX_SWAPCHAIN_IMAGES] = { 0 };
        EXPECT(h0d_frame(c, sc, WAIT_TIMEOUT_NS, TARGET, TARGET, access, NULL, NULL), RHIFT_OK);
        RhiftStatus r = t_resize(c->inst, c->dev, sc, 48, 40); /* window stays TARGET x TARGET */
        RhiftSwapchainImage im = image_out();
        RhiftStatus a = t_acquire(c->inst, c->dev, sc, WAIT_TIMEOUT_NS, &im);
        RhiftStatus p = a == RHIFT_OK ? frame(c, sc, &im, 48, 40, 0, (RhiftPipeline){ 0 }, 0) : a;
        RhiftStatus r2 = t_resize(c->inst, c->dev, sc, TARGET, TARGET);
        memset(access, 0, sizeof access);
        RhiftStatus f2 = r2 == RHIFT_OK ? h0d_frame(c, sc, WAIT_TIMEOUT_NS, TARGET, TARGET, access, NULL, NULL) : r2;
        printf("  resize outside surface: resize %d, acquire %d, present %d; back: resize %d, frame %d\n", r, a, p, r2, f2);
        RhiftStatus want = test_backend() == RHIFT_BACKEND_D3D12 ? RHIFT_OK : RHIFT_OUT_OF_DATE;
        EXPECT(r, want);
        EXPECT(a, want);
        EXPECT(p, want);
        EXPECT(r2, RHIFT_OK);
        EXPECT(f2, RHIFT_OK);
        EXPECT(api->swapchain_destroy(c->inst, c->dev, sc), RHIFT_OK);
    }

    /* The window dies before its swapchain (host contract broken): no crash, destroy OK. */
    t_section("h2d window destroyed");
    {
        Win w2;
        memset(&w2, 0, sizeof w2);
        int opened = win_open_at(&w2, 2 * (int)TARGET);
        EXPECT_TRUE(opened);
        if (opened) {
            RhiftSwapchainDesc sd = sc_desc(&w2, 0);
            RhiftSwapchain sc = { 0 };
            EXPECT(api->swapchain_create(c->inst, c->dev, c->q, &sd, &sc), RHIFT_OK);
            uint32_t access[RHIFT_MAX_SWAPCHAIN_IMAGES] = { 0 };
            EXPECT(h0d_frame(c, sc, WAIT_TIMEOUT_NS, TARGET, TARGET, access, NULL, NULL), RHIFT_OK);
            win_close(&w2);
            gpu_log_counts(&errors0, &warnings0);
            /* frames until the backend notices (D3D12: Present keeps returning OK on a dead HWND) */
            char seq[2 * 10 + 1];
            memset(seq, 0, sizeof seq);
            RhiftStatus a = RHIFT_OK, p = RHIFT_OK;
            for (int f = 0; f < 10 && a == RHIFT_OK && p == RHIFT_OK; f++) {
                RhiftSwapchainImage fi = image_out();
                a = t_acquire(c->inst, c->dev, sc, WAIT_TIMEOUT_NS, &fi);
                p = a;
                if (a == RHIFT_OK) {
                    uint32_t i = fi.index % RHIFT_MAX_SWAPCHAIN_IMAGES;
                    p = frame(c, sc, &fi, TARGET, TARGET, access[i], (RhiftPipeline){ 0 }, 0);
                    access[i] = RHIFT_ACCESS_BIT_PRESENT;
                }
                seq[2 * f] = (char)('0' + a % 10);
                seq[2 * f + 1] = (char)('0' + p % 10);
            }
            printf("  window destroyed: acquire/present pairs %s\n", seq);
            RhiftSwapchainImage im;
            RhiftStatus r = t_resize(c->inst, c->dev, sc, TARGET, TARGET);
            im = image_out();
            RhiftStatus a2 = t_acquire(c->inst, c->dev, sc, WAIT_TIMEOUT_NS, &im);
            RhiftStatus p2 = a2 == RHIFT_OK ? frame(c, sc, &im, TARGET, TARGET, 0, (RhiftPipeline){ 0 }, 0) : a2;
            gpu_log_counts(&errors1, &warnings1);
            printf("  window destroyed first: acquire %d, present %d, resize %d, acquire %d, present %d (%d error lines, "
                   "%d warnings)\n", a, p, r, a2, p2, errors1 - errors0, warnings1 - warnings0);
            EXPECT_TRUE(a == RHIFT_OK || a == RHIFT_OUT_OF_DATE);
            EXPECT_TRUE(p == RHIFT_OK || p == RHIFT_OUT_OF_DATE);
            EXPECT(r, RHIFT_OUT_OF_DATE);
            EXPECT(a2, RHIFT_OUT_OF_DATE);
            EXPECT_TRUE(errors1 == errors0);
            EXPECT(api->swapchain_destroy(c->inst, c->dev, sc), RHIFT_OK);
        }
    }

    /* Minimize, host flow (Windows): the client rect goes 0 x 0 -> swapchain_resize(0, 0) -> acquire NOT_READY; restore
       -> resize back -> frames. Present itself never reports the minimized topmost tool window as occluded on D3D12
       (measured: 16 frames over 466 ms after SW_MINIMIZE, all OK), so the deterministic NOT_READY is the host's zero
       extent. */
    t_section("h2d minimize");
    {
        Win w3;
        memset(&w3, 0, sizeof w3);
        int opened = win_open_at(&w3, 3 * (int)TARGET);
        EXPECT_TRUE(opened);
        if (opened) {
            RhiftSwapchainDesc sd = sc_desc(&w3, 0);
            RhiftSwapchain sc = { 0 };
            EXPECT(api->swapchain_create(c->inst, c->dev, c->q, &sd, &sc), RHIFT_OK);
            uint32_t access[RHIFT_MAX_SWAPCHAIN_IMAGES] = { 0 };
            for (int f = 0; f < 3; f++) EXPECT(h0d_frame(c, sc, WAIT_TIMEOUT_NS, TARGET, TARGET, access, NULL, NULL), RHIFT_OK);
            if (win_minimize(&w3)) {
                uint32_t cw, ch;
                int iconic = win_client(&w3, &cw, &ch);
                EXPECT_TRUE(iconic && cw == 0 && ch == 0);
                EXPECT(t_resize(c->inst, c->dev, sc, cw, ch), RHIFT_OK);
                RhiftSwapchainImage im = image_out();
                RhiftStatus a = t_acquire(c->inst, c->dev, sc, WAIT_TIMEOUT_NS, &im);
                EXPECT(a, RHIFT_NOT_READY);
                EXPECT_TRUE(im.texture.v == 0);
                win_restore(&w3);
                uint32_t rw, rh;
                EXPECT_TRUE(!win_client(&w3, &rw, &rh) && rw == TARGET && rh == TARGET);
                EXPECT(t_resize(c->inst, c->dev, sc, rw, rh), RHIFT_OK);
                memset(access, 0, sizeof access);
                RhiftStatus f2 = h0d_frame(c, sc, WAIT_TIMEOUT_NS, TARGET, TARGET, access, NULL, NULL);
                EXPECT(f2, RHIFT_OK);
                printf("  minimize (host flow): iconic %d, client %ux%u, acquire %d; restored %ux%u, frame %d\n", iconic,
                       cw, ch, a, rw, rh, f2);
            } else {
                printf("  minimize (host flow): not run (X11 test window: no window manager to iconify it)\n");
            }
            EXPECT(api->swapchain_destroy(c->inst, c->dev, sc), RHIFT_OK);
            win_close(&w3);
        }
    }

    /* D3D12 frame-latency credit around ResizeBuffers (R134): WAITABLE latency 1. wait_ns per frame before and after
       a mid-frame resize (acquired, never submitted: the dropped slot is credited), then a probe on a fresh swapchain:
       after acquire + mid-frame resize, is the waitable object signaled (= ResizeBuffers gave the slot back too)? */
    t_section("h2d latency credit");
    if (d3d) {
        RhiftSwapchainDesc sd = sc_desc(wnd, 0);
        sd.flags = RHIFT_SWAPCHAIN_FLAG_WAITABLE;
        sd.max_latency = 1;
        RhiftSwapchain sc = { 0 };
        EXPECT(api->swapchain_create(c->inst, c->dev, c->q, &sd, &sc), RHIFT_OK);
        uint32_t access[RHIFT_MAX_SWAPCHAIN_IMAGES] = { 0 };
        double before[6], after[6];
        for (int f = 0; f < 6; f++) {
            uint64_t w = 0;
            EXPECT(h0d_frame(c, sc, WAIT_TIMEOUT_NS, TARGET, TARGET, access, &w, NULL), RHIFT_OK);
            before[f] = (double)w / 1e6;
        }
        RhiftSwapchainImage im = image_out();
        EXPECT(t_acquire(c->inst, c->dev, sc, WAIT_TIMEOUT_NS, &im), RHIFT_OK);
        EXPECT(t_resize(c->inst, c->dev, sc, TARGET, TARGET), RHIFT_OK);
        memset(access, 0, sizeof access);
        for (int f = 0; f < 6; f++) {
            uint64_t w = 0;
            EXPECT(h0d_frame(c, sc, WAIT_TIMEOUT_NS, TARGET, TARGET, access, &w, NULL), RHIFT_OK);
            after[f] = (double)w / 1e6;
        }
        printf("  latency credit: wait_ms before resize %.2f %.2f %.2f %.2f %.2f %.2f; after %.2f %.2f %.2f %.2f %.2f "
               "%.2f\n", before[0], before[1], before[2], before[3], before[4], before[5], after[0], after[1], after[2],
               after[3], after[4], after[5]);
        EXPECT(api->swapchain_destroy(c->inst, c->dev, sc), RHIFT_OK);
#ifdef _WIN32
        int probe[3] = { -1, -1, -1 }, take = -1;
        for (int variant = 0; variant < 3; variant++) {
            /* 0: acquire + mid-frame resize; 1: presented frame + plain resize; 2: acquire + resize, no frame before */
            sc.v = 0;
            EXPECT(api->swapchain_create(c->inst, c->dev, c->q, &sd, &sc), RHIFT_OK);
            uint64_t handle = 0;
            EXPECT(api->swapchain_wait_handle(c->inst, c->dev, sc, &handle), RHIFT_OK);
            memset(access, 0, sizeof access);
            if (variant != 2)
                for (int f = 0; f < 3; f++) EXPECT(h0d_frame(c, sc, WAIT_TIMEOUT_NS, TARGET, TARGET, access, NULL, NULL), RHIFT_OK);
            if (variant != 1) {
                im = image_out();
                EXPECT(t_acquire(c->inst, c->dev, sc, WAIT_TIMEOUT_NS, &im), RHIFT_OK);
            } else {
                gpu_sleep_ms(100); /* every presented frame shown: the slot is back */
                take = WaitForSingleObject((HANDLE)(uintptr_t)handle, 0) == WAIT_OBJECT_0; /* as an acquire would */
            }
            EXPECT(t_resize(c->inst, c->dev, sc, TARGET, TARGET), RHIFT_OK);
            gpu_sleep_ms(100);
            probe[variant] = WaitForSingleObject((HANDLE)(uintptr_t)handle, 0) == WAIT_OBJECT_0;
            EXPECT(api->swapchain_destroy(c->inst, c->dev, sc), RHIFT_OK);
        }
        printf("  latency probe (waitable signaled after ResizeBuffers with its slot taken): mid-frame %d, after "
               "present %d (slot taken first: %d), first frame %d\n", probe[0], probe[1], take, probe[2]);
        EXPECT_TRUE(take == 1); /* positive control: the handle works and is signaled once frames are shown */
        EXPECT_TRUE(probe[0] == 0 && probe[1] == 0 && probe[2] == 0); /* ResizeBuffers never hands back a slot */
#endif
    }
}

/* 1 = ran, 0 = skipped (SKIP printed). */
static int test_device(RhiftInstance inst, uint32_t adapter, int debug, const Blob *blobs, Win *wnd)
{
    Ctx c;
    memset(&c, 0, sizeof c);
    c.inst = inst;
    c.adapter = adapter;
    RhiftDeviceDesc dd = device_desc(adapter);
    int live_before = g_log.live_lines;
    EXPECT(api->device_create(inst, &dd, &c.dev), RHIFT_OK);
    report_barrier_model(api, inst, c.dev, test_backend());
    EXPECT(api->device_queue(inst, c.dev, RHIFT_QUEUE_GRAPHICS, 0, &c.q), RHIFT_OK);

    /* H.1 C3: a host VkSurfaceKHR cannot belong to Rhift's own VkInstance (no instance export / adopt yet), so
       WINDOW_VK_SURFACE is UNSUPPORTED on every backend, before any driver call (old Vulkan used the foreign handle). */
    RhiftSwapchainDesc vs = sc_desc(wnd, 0);
    vs.window.kind = RHIFT_WINDOW_VK_SURFACE;
    vs.window.display = NULL;
    vs.window.window = NULL;
    vs.window.window_id = 3;
    RhiftSwapchain vsc = { 0 };
    EXPECT(api->swapchain_create(inst, c.dev, c.q, &vs, &vsc), RHIFT_UNSUPPORTED);
    EXPECT_TRUE(vsc.v == 0);

    RhiftSwapchainDesc sd = sc_desc(wnd, 0);
    RhiftSwapchain sc = { 0 };
    RhiftStatus s = api->swapchain_create(inst, c.dev, c.q, &sd, &sc);
    if (s == RHIFT_UNSUPPORTED && test_backend() != RHIFT_BACKEND_D3D12) {
        printf("  SKIP present: swapchain_create UNSUPPORTED (no surface / VK_KHR_swapchain for this window)\n");
        EXPECT(api->device_destroy(inst, c.dev), RHIFT_OK);
        return 0;
    }
    EXPECT(s, RHIFT_OK);
    EXPECT(api->command_pool_create(inst, c.dev, &g_pool_desc, &c.pool), RHIFT_OK);
    RhiftBufferDesc rd = { sizeof rd, RHIFT_BUFFER_USAGE_COPY_DST, PITCH * TARGET, RHIFT_MEMORY_READBACK, 0 };
    EXPECT(api->buffer_create(inst, c.dev, &rd, &c.rb), RHIFT_OK);
    void *mapped = NULL;
    EXPECT(api->buffer_map(inst, c.dev, c.rb, &mapped), RHIFT_OK);
    c.mapped = (const uint8_t *)mapped;
    gpu_shaders_attr_vs_vertex verts[6];
    memset(verts, 0, sizeof verts);
    for (int i = 0; i < 6; i++) {
        verts[i].position[0] = (float)(k_verts[i].x / 32.0 - 1.0);
        verts[i].position[1] = (float)(1.0 - k_verts[i].y / 32.0);
    }
    RhiftBufferDesc vbd = { sizeof vbd, RHIFT_BUFFER_USAGE_VERTEX, sizeof verts, RHIFT_MEMORY_UPLOAD, 0 };
    EXPECT(api->buffer_create(inst, c.dev, &vbd, &c.vb), RHIFT_OK);
    EXPECT(api->buffer_write(inst, c.dev, c.vb, 0, verts, sizeof verts), RHIFT_OK);
    RhiftPushConstantsDesc push = { GPU_SHADERS_TRI_PUSH_SIZE, GPU_SHADERS_TRI_PUSH_D3D_SPACE,
                                    GPU_SHADERS_TRI_PUSH_D3D_REGISTER, 0 };
    RhiftPipelineLayoutDesc ld = { sizeof ld, 0, &push, NULL, 0, 0 };
    EXPECT(api->pipeline_layout_create(inst, c.dev, &ld, &c.layout), RHIFT_OK);
    c.unorm = make_pipeline(&c, blobs, RHIFT_FORMAT_BGRA8_UNORM);
    c.srgb = make_pipeline(&c, blobs, RHIFT_FORMAT_BGRA8_SRGB);
    if (s != RHIFT_OK) {
        EXPECT(api->device_destroy(inst, c.dev), RHIFT_OK);
        return 1;
    }

    /* golden: frame 0 into image 0, read back before present. */
    t_section("golden");
    static uint8_t img[IMG_BYTES];
    double t0 = now_ms();
    uint32_t access[RHIFT_MAX_SWAPCHAIN_IMAGES] = { 0 };
    RhiftSwapchainImage im = image_out();
    EXPECT(t_acquire(inst, c.dev, sc, RHIFT_TIMEOUT_INFINITE, &im), RHIFT_OK);
    EXPECT_TRUE(im.index < RHIFT_MAX_SWAPCHAIN_IMAGES && im.texture.v && im.view.v);
    EXPECT_TRUE(im.flags == 0 && (test_backend() == RHIFT_BACKEND_D3D12 ? im.image_count == 2
                                                                        : im.image_count >= 2 && im.image_count <= RHIFT_MAX_SWAPCHAIN_IMAGES));
    printf("  image_count: %u\n", im.image_count);
    RhiftStatus first = frame(&c, sc, &im, TARGET, TARGET, 0, c.unorm, 1);
    EXPECT(first, RHIFT_OK);
    access[im.index % RHIFT_MAX_SWAPCHAIN_IMAGES] = RHIFT_ACCESS_BIT_PRESENT;
    read_rgba(&c, img);
    check_golden(img);
    printf("  golden frame: %.1f ms\n", now_ms() - t0);
    t0 = now_ms();

    /* frames: N presents, images alternate (2 images, FLIP_DISCARD). Vulkan: acquire order is the driver's (spec), so
       only "images rotate" is asserted there (RTX 5090: strict alternation, one cold run measured 16 of 30). */
    t_section("frames");
    uint32_t last_index = im.index, rotations = 0, presented = 1, seen = 1u << (im.index % 32), distinct = 0;
    char seq[FRAMES + 1];
    memset(seq, 0, sizeof seq);
    for (int f = 0; f < FRAMES; f++) {
        im = image_out();
        EXPECT(t_acquire(inst, c.dev, sc, RHIFT_TIMEOUT_INFINITE, &im), RHIFT_OK);
        if (!im.texture.v) break;
        seq[f] = (char)('0' + im.index % 10);
        EXPECT_TRUE(im.index < im.image_count);
        seen |= 1u << (im.index % 32);
        if (im.index != last_index) rotations++;
        last_index = im.index;
        RhiftStatus ps = frame(&c, sc, &im, TARGET, TARGET, access[im.index % RHIFT_MAX_SWAPCHAIN_IMAGES], c.unorm, 0);
        EXPECT(ps, RHIFT_OK);
        access[im.index % RHIFT_MAX_SWAPCHAIN_IMAGES] = RHIFT_ACCESS_BIT_PRESENT;
        presented += ps == RHIFT_OK;
    }
    for (uint32_t b = seen; b; b &= b - 1) distinct++;
    /* H.2d: at least 2 images handed out (hw: all 2; Vulkan order is the driver's; rotations measured: hw 27-30 of 30) */
    EXPECT_TRUE(test_backend() == RHIFT_BACKEND_VULKAN ? rotations > 0 && distinct >= 2 : rotations == FRAMES);
    printf("  frames: %u presented, %u image rotations, %u of %u images used, %.1f ms, index sequence %s\n", presented,
           rotations, distinct, im.image_count, now_ms() - t0, seq);

    /* resize: window + swapchain; the old image goes STALE; each new extent renders one frame. */
    t_section("resize");
    t0 = now_ms();
    RhiftTexture old = im.texture;
    RhiftTextureViewDesc vd = { sizeof vd, 0, 0, 0, 0, 0 };
    RhiftTextureView tv = { 0 };
    for (int r = 0; r < RESIZES; r++) {
        uint32_t w = 16 + (uint32_t)r * 5, h = 72 - (uint32_t)r * 3;
        win_resize(wnd, w, h);
        EXPECT(t_resize(inst, c.dev, sc, w, h), RHIFT_OK);
        EXPECT(api->texture_view_create(inst, c.dev, old, &vd, &tv), RHIFT_STALE_HANDLE);
        im = image_out();
        EXPECT(t_acquire(inst, c.dev, sc, RHIFT_TIMEOUT_INFINITE, &im), RHIFT_OK);
        if (!im.texture.v) break;
        EXPECT(frame(&c, sc, &im, w, h, 0, (RhiftPipeline){ 0 }, 0), RHIFT_OK);
        old = im.texture;
    }
    /* zero extent (minimized host): OK, acquire NOT_READY until a real resize. */
    EXPECT(t_resize(inst, c.dev, sc, 0, 0), RHIFT_OK);
    im = image_out();
    EXPECT(t_acquire(inst, c.dev, sc, RHIFT_TIMEOUT_INFINITE, &im), RHIFT_NOT_READY);
    EXPECT_TRUE(im.texture.v == 0);
    win_resize(wnd, TARGET, TARGET);
    EXPECT(t_resize(inst, c.dev, sc, TARGET, TARGET), RHIFT_OK);
    printf("  resize: %d resizes + zero extent, %.1f ms\n", RESIZES, now_ms() - t0);

    /* minimize: measured (DWM decides whether a minimized flip-model window is occluded). */
    t_section("minimize");
    if (!win_minimize(wnd)) {
        printf("  minimized: not run (X11 test window: no window manager to iconify it)\n");
    } else {
        im = image_out();
        RhiftStatus ma = t_acquire(inst, c.dev, sc, RHIFT_TIMEOUT_INFINITE, &im);
        EXPECT_TRUE(ma == RHIFT_OK || ma == RHIFT_NOT_READY);
        RhiftStatus mp = ma == RHIFT_OK ? frame(&c, sc, &im, TARGET, TARGET, 0, (RhiftPipeline){ 0 }, 0) : ma;
        EXPECT_TRUE(mp == RHIFT_OK || mp == RHIFT_NOT_READY);
        RhiftStatus ma2 = RHIFT_OK;
        if (mp == RHIFT_NOT_READY) { /* occluded: the next acquire tests first */
            im = image_out();
            ma2 = t_acquire(inst, c.dev, sc, 0, &im);
            EXPECT_TRUE(ma2 == RHIFT_OK || ma2 == RHIFT_NOT_READY);
            if (ma2 == RHIFT_OK) EXPECT(frame(&c, sc, &im, TARGET, TARGET, 0, (RhiftPipeline){ 0 }, 0), RHIFT_OK);
        }
        printf("  minimized: acquire %d, present %d, next acquire %d (0 OK, 9 NOT_READY)\n", ma, mp, ma2);
        win_restore(wnd);
    }
    EXPECT(api->swapchain_destroy(inst, c.dev, sc), RHIFT_OK);

    test_h0d(&c, wnd);
    test_h2d(&c, wnd);

    t_section("srgb");
    /* srgb: BGRA8_UNORM images, BGRA8_SRGB view + pipeline; read back the encoded bytes. */
    sd = sc_desc(wnd, RHIFT_FORMAT_BGRA8_SRGB);
    EXPECT(api->swapchain_create(inst, c.dev, c.q, &sd, &sc), RHIFT_OK);
    for (int tries = 0; tries < 2; tries++) { /* first acquire may follow an occluded window restore */
        im = image_out();
        s = t_acquire(inst, c.dev, sc, RHIFT_TIMEOUT_INFINITE, &im);
        if (s == RHIFT_OK) break;
        gpu_sleep_ms(50);
        pump();
    }
    EXPECT(s, RHIFT_OK);
    if (s == RHIFT_OK) {
        EXPECT(frame(&c, sc, &im, TARGET, TARGET, 0, c.srgb, 1), RHIFT_OK);
        read_rgba(&c, img);
        const uint8_t *clear_px = img;                              /* (0, 0) */
        const uint8_t *tri_px = img + ((size_t)10 * TARGET + 10) * 4; /* (10, 10): inside the front triangle */
        printf("  srgb: clear %u %u %u, triangle %u %u %u\n", clear_px[0], clear_px[1], clear_px[2], tri_px[0],
               tri_px[1], tri_px[2]);
        EXPECT_TRUE(close_to(clear_px, 124, 170, 203)); /* sRGB(0.2, 0.4, 0.6) */
        EXPECT_TRUE(close_to(tri_px, 255, 231, 0));     /* sRGB(1, 0.8, 0) */
        /* Leave this one acquired + presented, then let device_destroy take the live swapchain. */
    }

    EXPECT(api->device_destroy(inst, c.dev), RHIFT_OK); /* cascade: swapchain, images, pool, buffers */
    EXPECT(api->swapchain_present(inst, c.dev, sc), RHIFT_STALE_HANDLE);
    if (debug) {
        EXPECT_TRUE(g_log.live_lines == live_before + 1 + c.extra_live);
        EXPECT_TRUE(strstr(g_log.live, ": 0 leaked (") != NULL);
    }
    return 1;
}

/* H.2e alloc sweep bodies (alloc_sweep.h): a swapchain on the main window (one per window per device: each run's
   device is destroyed before the next run) -> 3 frames -> resize (same extent) -> 2 frames -> destroy. Plain FIFO, an
   sRGB view, WAITABLE latency 1 (UNSUPPORTED on a backend without it: skipped the same way every run). */
static Win *g_sweep_wnd;
static RhiftStatus g_sweep_waitable_want = RHIFT_OK; /* the clean run's WAITABLE create status (OK or UNSUPPORTED) */
static void sweep_present_with(RhiftInstance inst, RhiftDevice dev, uint32_t view_format, uint32_t flags)
{
    Ctx c;
    memset(&c, 0, sizeof c);
    c.inst = inst;
    c.dev = dev;
    c.adapter = g_sweep_adapter;
    EXPECT(api->device_queue(inst, dev, RHIFT_QUEUE_GRAPHICS, 0, &c.q), RHIFT_OK);
    EXPECT(api->command_pool_create(inst, dev, &g_pool_desc, &c.pool), RHIFT_OK);
    RhiftSwapchainDesc sd = sc_desc(g_sweep_wnd, view_format);
    sd.flags = flags;
    if (flags & RHIFT_SWAPCHAIN_FLAG_WAITABLE) sd.max_latency = 1;
    RhiftSwapchain sc = { 0 };
    RhiftStatus s = api->swapchain_create(inst, dev, c.q, &sd, &sc);
    if (flags && !s_fail_at) g_sweep_waitable_want = s == RHIFT_UNSUPPORTED ? RHIFT_UNSUPPORTED : RHIFT_OK;
    EXPECT(s, flags ? g_sweep_waitable_want : RHIFT_OK); /* injected runs: an OOM read as UNSUPPORTED is a deviation */
    if (!sc.v) return;
    uint32_t access[RHIFT_MAX_SWAPCHAIN_IMAGES] = { 0 };
    for (int f = 0; f < 3; f++) EXPECT(h0d_frame(&c, sc, WAIT_TIMEOUT_NS, TARGET, TARGET, access, NULL, NULL), RHIFT_OK);
    EXPECT(t_resize(inst, dev, sc, TARGET, TARGET), RHIFT_OK);
    memset(access, 0, sizeof access);
    for (int f = 0; f < 2; f++) EXPECT(h0d_frame(&c, sc, WAIT_TIMEOUT_NS, TARGET, TARGET, access, NULL, NULL), RHIFT_OK);
    EXPECT(api->swapchain_destroy(inst, dev, sc), RHIFT_OK);
}
static void sweep_present_fifo(RhiftInstance inst, RhiftDevice dev) { sweep_present_with(inst, dev, 0, 0); }
static void sweep_present_srgb(RhiftInstance inst, RhiftDevice dev)
{
    sweep_present_with(inst, dev, RHIFT_FORMAT_BGRA8_SRGB, 0);
}
static void sweep_present_waitable(RhiftInstance inst, RhiftDevice dev)
{
    sweep_present_with(inst, dev, 0, RHIFT_SWAPCHAIN_FLAG_WAITABLE);
}

int main(void)
{
    g_test = "gpu_present";
    g_t.t0 = now_ms();
    gpu_log_init();
    setvbuf(stdout, NULL, _IONBF, 0);
    EXPECT(rhift_get_api(RHIFT_API_VERSION_1, &api), RHIFT_OK);
    if (!api) return 255;
    uint32_t backend = test_backend();
    int hw = test_wants_hw();
    int vk = backend == RHIFT_BACKEND_VULKAN;
    const char *skip = NULL;
    skip = win_unavailable();

    Blob blobs[2];
    int loaded = load_blob(GPU_SHADERS_BLOB_ATTR_VS, vk, &blobs[0]);
    loaded &= load_blob(GPU_SHADERS_BLOB_TRI_PS, vk, &blobs[1]);
    EXPECT_TRUE(loaded);

    RhiftInstanceDesc d = instance_desc(backend, RHIFT_INSTANCE_FLAG_DEBUG | RHIFT_INSTANCE_FLAG_TEST_HOOKS);
    RhiftInstance inst = NULL;
    RhiftStatus s = api->instance_create(&d, &inst);
    int debug = s == RHIFT_OK;
    if (s == RHIFT_UNSUPPORTED) {
        printf("  SKIP debug: DEBUG instance unsupported (debug layer not installed?); retry without\n");
        d = instance_desc(backend, RHIFT_INSTANCE_FLAG_TEST_HOOKS);
        s = api->instance_create(&d, &inst);
    }
    EXPECT(s, RHIFT_OK);
    if (s != RHIFT_OK) {
        fprintf(stderr, "gpu_present: instance_create failed (%d); %d checks, %d failed\n", s, g_run, g_failed);
        return g_failed ? (g_failed > 200 ? 200 : g_failed) : 1;
    }

    uint32_t adapter = UINT32_MAX;
    if (loaded && !skip) {
        adapter = pick_adapter(api, inst, hw);
        if (adapter == UINT32_MAX) skip = hw ? "no hardware adapter" : "no software adapter";
    }
    int ran = 0;
    if (skip) printf("  SKIP present: %s\n", skip);
    else if (adapter != UINT32_MAX) {
        Win wnd;
        memset(&wnd, 0, sizeof wnd);
        int opened = win_open_at(&wnd, 0);
        EXPECT_TRUE(opened);
        if (opened) {
            RhiftAdapterInfo info;
            memset(&info, 0, sizeof info);
            info.size = sizeof info;
            api->adapter_info(inst, adapter, &info);
            printf("  testing adapter %u: %s\n", adapter, info.name);
            g_software = info.type == RHIFT_ADAPTER_TYPE_SOFTWARE;
            if (sweep_env_on("RHIFT_TEST_ALLOC_SWEEP")) {
                g_sweep_wnd = &wnd;
                g_sweep_unreached_ok = 1; /* frames + resize: D3D12 wait event allocated only when not done yet */
                static const char *const names[] = { "fifo", "srgb_view", "waitable" };
                static const SweepBody bodies[] = { sweep_present_fifo, sweep_present_srgb, sweep_present_waitable };
                int f = sweep_all(api, backend, debug ? RHIFT_INSTANCE_FLAG_DEBUG : 0, hw, names, bodies, 3);
                win_close(&wnd);
                EXPECT(api->instance_destroy(inst), RHIFT_OK);
                win_shutdown();
                for (int i = 0; i < 2; i++) free(blobs[i].bytes);
                return g_failed ? (g_failed > 200 ? 200 : g_failed) : f;
            }
            ran = test_device(inst, adapter, debug, blobs, &wnd);
            win_close(&wnd); /* after the swapchain (the window outlives it: host contract) */
        }
    }
    EXPECT(api->instance_destroy(inst), RHIFT_OK);
    if (ran) t_report();
    win_shutdown(); /* X11: the display connection outlives the instance (its surfaces) */
    for (int i = 0; i < 2; i++) free(blobs[i].bytes);

    int errors, warnings;
    gpu_log_counts(&errors, &warnings);
    EXPECT_TRUE(errors == 0);
    EXPECT_TRUE(g_log.bad_lines == 0);
    printf("gpu_present: %d checks, %d failed (backend %s, adapter %s, debug %s, device %s, %d errors, %d warnings); "
           "goldens %d compared\n",
           g_run, g_failed, vk ? "vulkan" : "d3d12", hw ? "hw" : "warp", debug ? "on" : "off",
           ran ? "ran" : "skipped", errors, warnings, g_compared);
    if (g_log.live_lines) printf("  last live check: %s\n", g_log.live);
    return g_failed > 200 ? 200 : g_failed;
}

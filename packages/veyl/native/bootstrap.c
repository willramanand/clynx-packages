// Private bootstrap ABI. No GPUI code is copied here. Exact wgpu headers are
// pinned by dependencies.json. Replace descriptor construction with raw C3
// bindings after the public API has been exercised.
#define WIN32_LEAN_AND_MEAN
#include <windows.h>
#include <windowsx.h>
#include <webgpu/webgpu.h>
#include <webgpu/wgpu.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include "bootstrap.h"

#define QUAD_CAPACITY 8192u
struct Bootstrap {
    HWND window;
    DWORD thread;
    Input input;
    int closed;
    volatile LONG errors;
    WGPUInstance instance;
    WGPUAdapter adapter;
    WGPUDevice device;
    WGPUQueue queue;
    WGPUSurface surface;
    WGPURenderPipeline pipeline;
    WGPUBuffer quads;
    WGPUSurfaceConfiguration config;
    Quad staging[QUAD_CAPACITY];
};

_Static_assert(sizeof(Quad) == 32, "C3 Quad ABI");
_Static_assert(sizeof(Input) == 32, "C3 Input ABI");

static int on_thread(Bootstrap* app) {
    return app && app->thread == GetCurrentThreadId();
}

static LRESULT CALLBACK window_proc(HWND window, UINT msg, WPARAM wp, LPARAM lp) {
    Bootstrap* app = (Bootstrap*)GetWindowLongPtrW(window, GWLP_USERDATA);
    if (msg == WM_NCCREATE) {
        app = (Bootstrap*)((CREATESTRUCTW*)lp)->lpCreateParams;
        SetWindowLongPtrW(window, GWLP_USERDATA, (LONG_PTR)app);
    }
    if (!app) return DefWindowProcW(window, msg, wp, lp);
    switch (msg) {
    case WM_SIZE:
        app->input.width = LOWORD(lp); app->input.height = HIWORD(lp);
        app->input.dirty = 1; return 0;
    case WM_MOUSEMOVE:
        app->input.mouse_x = (float)GET_X_LPARAM(lp);
        app->input.mouse_y = (float)GET_Y_LPARAM(lp);
        app->input.dirty = 1; return 0;
    case WM_LBUTTONDOWN:
        SetCapture(window);
        app->input.pressed = app->input.down = app->input.dirty = 1;
        return 0;
    case WM_LBUTTONUP:
        ReleaseCapture();
        app->input.mouse_x = (float)GET_X_LPARAM(lp);
        app->input.mouse_y = (float)GET_Y_LPARAM(lp);
        app->input.down = 0;
        app->input.released = app->input.dirty = 1; return 0;
    case WM_CAPTURECHANGED:
        if (app->input.down) {
            app->input.down = 0;
            app->input.pressed = app->input.released = 0;
            app->input.dirty = 1;
        }
        return 0;
    case WM_KEYDOWN:
        if (wp == VK_ESCAPE) DestroyWindow(window);
        return 0;
    case WM_PAINT: {
        PAINTSTRUCT ps;
        BeginPaint(window, &ps); EndPaint(window, &ps);
        app->input.dirty = 1; return 0;
    }
    case WM_CLOSE: DestroyWindow(window); return 0;
    case WM_DESTROY: app->closed = 1; app->window = NULL; return 0;
    }
    return DefWindowProcW(window, msg, wp, lp);
}

static void adapter_ready(WGPURequestAdapterStatus status, WGPUAdapter adapter,
                          WGPUStringView message, void* data, void* unused) {
    (void)unused;
    Bootstrap* app = data;
    if (status == WGPURequestAdapterStatus_Success) app->adapter = adapter;
    else fprintf(stderr, "Adapter: %.*s\n", (int)message.length, message.data);
}

static void device_ready(WGPURequestDeviceStatus status, WGPUDevice device,
                         WGPUStringView message, void* data, void* unused) {
    (void)unused;
    Bootstrap* app = data;
    if (status == WGPURequestDeviceStatus_Success) app->device = device;
    else fprintf(stderr, "Device: %.*s\n", (int)message.length, message.data);
}

static void gpu_error(WGPUDevice const* device, WGPUErrorType type,
                      WGPUStringView message, void* data, void* unused) {
    (void)device; (void)unused;
    Bootstrap* app = data;
    InterlockedIncrement(&app->errors);
    fprintf(stderr, "wgpu error %u: %.*s\n", (unsigned)type,
            (int)message.length, message.data);
}

static const char shader[] =
    "struct Out { @builtin(position) position: vec4f, @location(0) color: vec4f };\n"
    "@vertex fn vs(@builtin(vertex_index) index: u32, @location(0) rect: vec4f, "
    "@location(1) color: vec4f) -> Out {\n"
    " let corners = array<vec2f, 6>(vec2f(0,0),vec2f(1,0),vec2f(0,1),"
    "vec2f(0,1),vec2f(1,0),vec2f(1,1));\n"
    " var result: Out; result.position = vec4f(rect.xy + corners[index] * rect.zw,0,1);"
    " result.color = color; return result; }\n"
    "@fragment fn fs(in: Out) -> @location(0) vec4f { return in.color; }\n";

void bootstrap_close(Bootstrap* app) {
    if (!on_thread(app)) return;
    if (app->device) wgpuDevicePoll(app->device, 1, NULL);
    if (app->quads) wgpuBufferRelease(app->quads);
    if (app->pipeline) wgpuRenderPipelineRelease(app->pipeline);
    if (app->surface) {
        if (app->config.device) wgpuSurfaceUnconfigure(app->surface);
        wgpuSurfaceRelease(app->surface);
    }
    if (app->queue) wgpuQueueRelease(app->queue);
    if (app->device) wgpuDeviceRelease(app->device);
    if (app->adapter) wgpuAdapterRelease(app->adapter);
    if (app->instance) wgpuInstanceRelease(app->instance);
    if (app->window) DestroyWindow(app->window);
    free(app);
}

Bootstrap* bootstrap_open(const char* title, uint32_t width, uint32_t height) {
    if (!title || !width || !height || width > 16384 || height > 16384) return NULL;
    Bootstrap* app = calloc(1, sizeof(*app));
    if (!app) return NULL;
    app->thread = GetCurrentThreadId();
    WNDCLASSW wc = {0};
    wc.lpfnWndProc = window_proc;
    wc.hInstance = GetModuleHandleW(NULL);
    wc.lpszClassName = L"GpuiC3Bootstrap";
    wc.hCursor = LoadCursor(NULL, IDC_ARROW);
    if (!RegisterClassW(&wc) && GetLastError() != ERROR_CLASS_ALREADY_EXISTS) goto fail;
    RECT bounds = {0, 0, (LONG)width, (LONG)height};
    AdjustWindowRect(&bounds, WS_OVERLAPPEDWINDOW, FALSE);
    app->window = CreateWindowExW(0, wc.lpszClassName, L"GPUI C3", WS_OVERLAPPEDWINDOW,
        CW_USEDEFAULT, CW_USEDEFAULT, bounds.right - bounds.left,
        bounds.bottom - bounds.top, NULL, NULL, wc.hInstance, app);
    if (!app->window) goto fail;
    SetWindowTextA(app->window, title);
    app->instance = wgpuCreateInstance(NULL);
    if (!app->instance) goto fail;
    WGPUSurfaceSourceWindowsHWND source = WGPU_SURFACE_SOURCE_WINDOWS_HWND_INIT;
    source.hinstance = wc.hInstance; source.hwnd = app->window;
    WGPUSurfaceDescriptor surface = WGPU_SURFACE_DESCRIPTOR_INIT;
    surface.nextInChain = &source.chain;
    app->surface = wgpuInstanceCreateSurface(app->instance, &surface);
    if (!app->surface) goto fail;
    WGPURequestAdapterOptions options = WGPU_REQUEST_ADAPTER_OPTIONS_INIT;
    options.compatibleSurface = app->surface;
    WGPURequestAdapterCallbackInfo acb = WGPU_REQUEST_ADAPTER_CALLBACK_INFO_INIT;
    acb.mode = WGPUCallbackMode_AllowProcessEvents;
    acb.callback = adapter_ready; acb.userdata1 = app;
    wgpuInstanceRequestAdapter(app->instance, &options, acb);
    // wgpu-native executes these requests synchronously in this pinned release.
    // ProcessEvents is also safe for implementations completing during processing.
    wgpuInstanceProcessEvents(app->instance);
    if (!app->adapter) goto fail;
    WGPUDeviceDescriptor dd = WGPU_DEVICE_DESCRIPTOR_INIT;
    dd.uncapturedErrorCallbackInfo.callback = gpu_error;
    dd.uncapturedErrorCallbackInfo.userdata1 = app;
    WGPURequestDeviceCallbackInfo dcb = WGPU_REQUEST_DEVICE_CALLBACK_INFO_INIT;
    dcb.mode = WGPUCallbackMode_AllowProcessEvents;
    dcb.callback = device_ready; dcb.userdata1 = app;
    wgpuAdapterRequestDevice(app->adapter, &dd, dcb);
    wgpuInstanceProcessEvents(app->instance);
    if (!app->device) goto fail;
    app->queue = wgpuDeviceGetQueue(app->device);
    if (!app->queue) goto fail;
    WGPUSurfaceCapabilities caps = WGPU_SURFACE_CAPABILITIES_INIT;
    wgpuSurfaceGetCapabilities(app->surface, app->adapter, &caps);
    if (!caps.formatCount || !caps.alphaModeCount) {
        wgpuSurfaceCapabilitiesFreeMembers(caps); goto fail;
    }
    app->config = WGPU_SURFACE_CONFIGURATION_INIT;
    app->config.device = app->device;
    app->config.format = caps.formats[0];
    app->config.alphaMode = caps.alphaModes[0];
    app->config.width = width; app->config.height = height;
    app->config.usage = WGPUTextureUsage_RenderAttachment;
    app->config.presentMode = WGPUPresentMode_Fifo;
    wgpuSurfaceCapabilitiesFreeMembers(caps);
    wgpuSurfaceConfigure(app->surface, &app->config);

    WGPUShaderSourceWGSL wgsl = WGPU_SHADER_SOURCE_WGSL_INIT;
    wgsl.code = (WGPUStringView){ shader, sizeof(shader) - 1 };
    WGPUShaderModuleDescriptor sm = WGPU_SHADER_MODULE_DESCRIPTOR_INIT;
    sm.nextInChain = &wgsl.chain;
    WGPUShaderModule module = wgpuDeviceCreateShaderModule(app->device, &sm);
    if (!module) goto fail;
    WGPUVertexAttribute attrs[2] = {
        { .format = WGPUVertexFormat_Float32x4, .offset = 0, .shaderLocation = 0 },
        { .format = WGPUVertexFormat_Float32x4, .offset = 16, .shaderLocation = 1 }
    };
    WGPUVertexBufferLayout layout = WGPU_VERTEX_BUFFER_LAYOUT_INIT;
    layout.arrayStride = sizeof(Quad); layout.stepMode = WGPUVertexStepMode_Instance;
    layout.attributeCount = 2; layout.attributes = attrs;
    WGPUBlendState blend = WGPU_BLEND_STATE_INIT;
    blend.color.srcFactor = WGPUBlendFactor_SrcAlpha;
    blend.color.dstFactor = WGPUBlendFactor_OneMinusSrcAlpha;
    blend.alpha.srcFactor = WGPUBlendFactor_One;
    blend.alpha.dstFactor = WGPUBlendFactor_OneMinusSrcAlpha;
    WGPUColorTargetState target = WGPU_COLOR_TARGET_STATE_INIT;
    target.format = app->config.format; target.blend = &blend;
    WGPUFragmentState fragment = WGPU_FRAGMENT_STATE_INIT;
    fragment.module = module; fragment.entryPoint = (WGPUStringView){"fs", 2};
    fragment.targetCount = 1; fragment.targets = &target;
    WGPURenderPipelineDescriptor pd = WGPU_RENDER_PIPELINE_DESCRIPTOR_INIT;
    pd.vertex.module = module; pd.vertex.entryPoint = (WGPUStringView){"vs", 2};
    pd.vertex.bufferCount = 1; pd.vertex.buffers = &layout;
    pd.fragment = &fragment;
    app->pipeline = wgpuDeviceCreateRenderPipeline(app->device, &pd);
    wgpuShaderModuleRelease(module);
    if (!app->pipeline || app->errors) goto fail;
    WGPUBufferDescriptor bd = WGPU_BUFFER_DESCRIPTOR_INIT;
    bd.usage = WGPUBufferUsage_Vertex | WGPUBufferUsage_CopyDst;
    bd.size = sizeof(app->staging);
    app->quads = wgpuDeviceCreateBuffer(app->device, &bd);
    if (!app->quads || app->errors) goto fail;
    ShowWindow(app->window, SW_SHOW);
    app->input.dirty = 1;
    puts("wgpu-native ready: native window, device, surface and instanced quad pipeline");
    return app;
fail:
    fputs("Native renderer initialization failed\n", stderr);
    bootstrap_close(app);
    return NULL;
}

int bootstrap_poll(Bootstrap* app, int wait, Input* input) {
    if (!on_thread(app) || !input || app->closed) return 0;
    if (wait && !app->input.dirty)
        MsgWaitForMultipleObjects(0, NULL, FALSE, INFINITE, QS_ALLINPUT);
    MSG msg;
    while (PeekMessageW(&msg, NULL, 0, 0, PM_REMOVE)) {
        TranslateMessage(&msg); DispatchMessageW(&msg);
    }
    *input = app->input;
    app->input.pressed = app->input.released = app->input.dirty = 0;
    return !app->closed;
}

int bootstrap_draw(Bootstrap* app, const Quad* quads, uint32_t count) {
    if (!on_thread(app) || app->closed || count > QUAD_CAPACITY || (count && !quads)) return -1;
    uint32_t w = app->input.width, h = app->input.height;
    if (!w || !h) return 0;
    if (app->config.width != w || app->config.height != h) {
        app->config.width = w; app->config.height = h;
        wgpuSurfaceConfigure(app->surface, &app->config);
    }
    WGPUSurfaceTexture frame = WGPU_SURFACE_TEXTURE_INIT;
    wgpuSurfaceGetCurrentTexture(app->surface, &frame);
    if (frame.status != WGPUSurfaceGetCurrentTextureStatus_SuccessOptimal &&
        frame.status != WGPUSurfaceGetCurrentTextureStatus_SuccessSuboptimal) {
        if (frame.texture) wgpuTextureRelease(frame.texture);
        if (frame.status == WGPUSurfaceGetCurrentTextureStatus_Outdated ||
            frame.status == WGPUSurfaceGetCurrentTextureStatus_Lost) {
            wgpuSurfaceConfigure(app->surface, &app->config);
            app->input.dirty = 1; return 0;
        }
        fprintf(stderr, "Surface acquisition failed: %u\n", (unsigned)frame.status);
        return -1;
    }
    for (uint32_t i = 0; i < count; ++i) {
        app->staging[i] = quads[i];
        app->staging[i].x = quads[i].x * 2.0f / (float)w - 1.0f;
        app->staging[i].y = 1.0f - quads[i].y * 2.0f / (float)h;
        app->staging[i].width = quads[i].width * 2.0f / (float)w;
        app->staging[i].height = -quads[i].height * 2.0f / (float)h;
    }
    if (count) wgpuQueueWriteBuffer(app->queue, app->quads, 0, app->staging, count * sizeof(Quad));
    WGPUTextureView view = wgpuTextureCreateView(frame.texture, NULL);
    if (!view) { wgpuTextureRelease(frame.texture); return -1; }
    WGPUCommandEncoder encoder = wgpuDeviceCreateCommandEncoder(app->device, NULL);
    if (!encoder) { wgpuTextureViewRelease(view); wgpuTextureRelease(frame.texture); return -1; }
    WGPURenderPassColorAttachment attachment = WGPU_RENDER_PASS_COLOR_ATTACHMENT_INIT;
    attachment.view = view; attachment.loadOp = WGPULoadOp_Clear;
    attachment.storeOp = WGPUStoreOp_Store;
    attachment.clearValue = (WGPUColor){0.025, 0.035, 0.055, 1};
    WGPURenderPassDescriptor rp = WGPU_RENDER_PASS_DESCRIPTOR_INIT;
    rp.colorAttachmentCount = 1; rp.colorAttachments = &attachment;
    WGPURenderPassEncoder pass = wgpuCommandEncoderBeginRenderPass(encoder, &rp);
    wgpuRenderPassEncoderSetPipeline(pass, app->pipeline);
    wgpuRenderPassEncoderSetVertexBuffer(pass, 0, app->quads, 0, count ? count * sizeof(Quad) : sizeof(Quad));
    if (count) wgpuRenderPassEncoderDraw(pass, 6, count, 0, 0);
    wgpuRenderPassEncoderEnd(pass);
    wgpuRenderPassEncoderRelease(pass);
    WGPUCommandBuffer commands = wgpuCommandEncoderFinish(encoder, NULL);
    wgpuCommandEncoderRelease(encoder);
    wgpuQueueSubmit(app->queue, 1, &commands);
    wgpuCommandBufferRelease(commands);
    wgpuSurfacePresent(app->surface);
    wgpuTextureViewRelease(view); wgpuTextureRelease(frame.texture);
    wgpuInstanceProcessEvents(app->instance);
    return app->errors ? -1 : 1;
}

void bootstrap_title(Bootstrap* app, const char* title) {
    if (on_thread(app) && app->window && title) SetWindowTextA(app->window, title);
}

uint32_t bootstrap_errors(Bootstrap* app) {
    return on_thread(app) ? (uint32_t)InterlockedCompareExchange(&app->errors, 0, 0) : UINT32_MAX;
}

uint64_t bootstrap_ticks(void) { return GetTickCount64(); }

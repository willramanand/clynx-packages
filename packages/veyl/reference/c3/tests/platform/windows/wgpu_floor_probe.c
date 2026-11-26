/* SB4 P-wg floor probe (test-only; docs/architecture/engine-startup-idle-budgets.md M11).
   Minimal wgpu-native (vendored .local/wgpu, same DLL as the engine): preferred instance (the
   engine's Windows policy = DX12-only instance, src/platform/windows/native/gpu_instance.c) ->
   surface per hidden window -> adapter -> device -> configure (sRGB, FIFO) -> one trivial WGSL
   pipeline -> one quad -> present. Never shown; no input. */
#include "floor_probe_common.h"
#include "../../../.local/wgpu/include/webgpu/wgpu.h"

#define PROBE "wgpu"
/* Mirrors the engine bound NON_SAMPLER_BINDINGS (src/render/wgpu/descriptor_budget.c3, L4a);
   tests/tools/test_floor_probe_log.py fails when the two drift. --wgpu-default-bindings
   (probe-only, stripped before the common parser) chains nothing: wgpu's 1M default, for A/B. */
#define FLOOR_NON_SAMPLER_BINDINGS 32768u
static unsigned non_sampler_bindings = FLOOR_NON_SAMPLER_BINDINGS;

static const char SHADER[] =
    "struct VsOut { @builtin(position) position: vec4f, @location(0) color: vec4f };\n"
    "@vertex fn vs_main(@builtin(vertex_index) id: u32) -> VsOut {\n"
    "    let uv = vec2f(f32(id & 1u), f32(id >> 1u));\n"
    "    var out: VsOut;\n"
    "    out.position = vec4f(uv * 1.5 - 0.75, 0.0, 1.0);\n"
    "    out.color = vec4f(0.20, 0.45, 0.85, 1.0);\n"
    "    return out;\n"
    "}\n"
    "@fragment fn fs_main(input: VsOut) -> @location(0) vec4f { return input.color; }\n";

typedef struct Target {
    HWND window;
    WGPUSurface surface;
} Target;

static WGPUInstance instance;
static WGPUAdapter adapter;
static WGPUDevice device;
static WGPUQueue queue;
static WGPUShaderModule module;
static WGPURenderPipeline pipeline;
static WGPUTextureFormat format;
static WGPUCompositeAlphaMode alpha;
static Target targets[FLOOR_MAX_WINDOWS];
static int adapter_seen, device_seen;

static WGPUStringView view(const char* text) {
    WGPUStringView v;
    v.data = text; v.length = text ? strlen(text) : 0;
    return v;
}

static void adapter_ready(WGPURequestAdapterStatus status, WGPUAdapter value, WGPUStringView message, void* a, void* b) {
    (void)message; (void)a; (void)b;
    adapter_seen = 1;
    if (status == WGPURequestAdapterStatus_Success) adapter = value;
}

static void device_ready(WGPURequestDeviceStatus status, WGPUDevice value, WGPUStringView message, void* a, void* b) {
    (void)message; (void)a; (void)b;
    device_seen = 1;
    if (status == WGPURequestDeviceStatus_Success) device = value;
}

static WGPUSurface create_surface(HWND window) {
    WGPUSurfaceSourceWindowsHWND source = WGPU_SURFACE_SOURCE_WINDOWS_HWND_INIT;
    WGPUSurfaceDescriptor desc = WGPU_SURFACE_DESCRIPTOR_INIT;
    source.hinstance = GetModuleHandleW(NULL);
    source.hwnd = window;
    desc.nextInChain = &source.chain;
    return wgpuInstanceCreateSurface(instance, &desc);
}

static int create_instance(void) {
    WGPUInstanceExtras extras;
    WGPUInstanceDescriptor desc = WGPU_INSTANCE_DESCRIPTOR_INIT;
    memset(&extras, 0, sizeof(extras));
    extras.chain.sType = (WGPUSType)WGPUSType_InstanceExtras;
    extras.backends = WGPUInstanceBackend_DX12;
    desc.nextInChain = &extras.chain;
    instance = wgpuCreateInstance(&desc);
    if (!instance) { floor_fail(PROBE, "wgpuCreateInstance", 0); return 0; }
    return 1;
}

static int request_adapter(WGPUSurface surface) {
    WGPURequestAdapterOptions options = WGPU_REQUEST_ADAPTER_OPTIONS_INIT;
    WGPURequestAdapterCallbackInfo callback = WGPU_REQUEST_ADAPTER_CALLBACK_INFO_INIT;
    options.compatibleSurface = surface;
    options.backendType = WGPUBackendType_D3D12;
    callback.mode = WGPUCallbackMode_AllowProcessEvents;
    callback.callback = adapter_ready;
    /* Pinned wgpu-native fires the callback before returning (engine relies on the same). */
    (void)wgpuInstanceRequestAdapter(instance, &options, callback);
    if (!adapter_seen) wgpuInstanceProcessEvents(instance);
    if (!adapter) { floor_fail(PROBE, "wgpuInstanceRequestAdapter", adapter_seen); return 0; }
    return 1;
}

/* M8: find the DXGI adapter wgpu chose (vendor + device id; no LUID in AdapterInfo) so stage lines
   carry process GPU memory. Runs inside the adapter stage; its own cost is logged as gpu_match_ns. */
static unsigned gpu_matches;
static uint64_t gpu_match_ns;
static char gpu_match_luids[128];
static int match_gpu_memory(void) {
    WGPUAdapterInfo info = WGPU_ADAPTER_INFO_INIT;
    LARGE_INTEGER begin, end;
    QueryPerformanceCounter(&begin);
    if (wgpuAdapterGetInfo(adapter, &info) != WGPUStatus_Success) { floor_fail(PROBE, "wgpuAdapterGetInfo", 0); return 0; }
    gpu_matches = floor_gpu_match(info.vendorID, info.deviceID, gpu_match_luids, sizeof(gpu_match_luids));
    wgpuAdapterInfoFreeMembers(info);
    QueryPerformanceCounter(&end);
    gpu_match_ns = floor_ticks_ns((uint64_t)(end.QuadPart - begin.QuadPart));
    return 1;
}

static int request_device(void) {
    WGPUDeviceDescriptor desc = WGPU_DEVICE_DESCRIPTOR_INIT;
    WGPULimits limits = WGPU_LIMITS_INIT;
    WGPUNativeLimits native_limits = WGPU_NATIVE_LIMITS_INIT;
    WGPURequestDeviceCallbackInfo callback = WGPU_REQUEST_DEVICE_CALLBACK_INFO_INIT;
    if (non_sampler_bindings) {
        native_limits.maxNonSamplerBindings = non_sampler_bindings;
        limits.nextInChain = &native_limits.chain;
        desc.requiredLimits = &limits;
    }
    callback.mode = WGPUCallbackMode_AllowProcessEvents;
    callback.callback = device_ready;
    (void)wgpuAdapterRequestDevice(adapter, &desc, callback);
    if (!device_seen) wgpuInstanceProcessEvents(instance);
    if (!device) { floor_fail(PROBE, "wgpuAdapterRequestDevice", device_seen); return 0; }
    queue = wgpuDeviceGetQueue(device);
    if (!queue) { floor_fail(PROBE, "wgpuDeviceGetQueue", 0); return 0; }
    return 1;
}

/* Same choice rules as the engine (renderer.c3 srgb_surface / surface_alpha). */
static int choose_surface_format(WGPUSurface surface) {
    WGPUSurfaceCapabilities caps = WGPU_SURFACE_CAPABILITIES_INIT;
    size_t i;
    int ok = 0;
    if (wgpuSurfaceGetCapabilities(surface, adapter, &caps) != WGPUStatus_Success) { floor_fail(PROBE, "wgpuSurfaceGetCapabilities", 0); return 0; }
    if (caps.formatCount && caps.formatCount <= 256 && caps.formats && caps.alphaModeCount && caps.alphaModes) {
        for (i = 0; i < caps.formatCount && !ok; ++i) {
            if (caps.formats[i] == WGPUTextureFormat_BGRA8UnormSrgb || caps.formats[i] == WGPUTextureFormat_RGBA8UnormSrgb) {
                format = caps.formats[i];
                ok = 1;
            }
        }
        alpha = caps.alphaModes[0];
        for (i = 0; i < caps.alphaModeCount; ++i) if (caps.alphaModes[i] == WGPUCompositeAlphaMode_Premultiplied) alpha = caps.alphaModes[i];
    }
    wgpuSurfaceCapabilitiesFreeMembers(caps);
    if (!ok) floor_fail(PROBE, "no sRGB surface format", 0);
    return ok;
}

static void configure(WGPUSurface surface, unsigned width, unsigned height) {
    WGPUSurfaceConfiguration config = WGPU_SURFACE_CONFIGURATION_INIT;
    config.device = device;
    config.format = format;
    config.alphaMode = alpha;
    config.width = width;
    config.height = height;
    config.presentMode = WGPUPresentMode_Fifo;
    wgpuSurfaceConfigure(surface, &config);
}

static int create_module(void) {
    WGPUShaderSourceWGSL source = WGPU_SHADER_SOURCE_WGSL_INIT;
    WGPUShaderModuleDescriptor desc = WGPU_SHADER_MODULE_DESCRIPTOR_INIT;
    source.code = view(SHADER);
    desc.nextInChain = &source.chain;
    module = wgpuDeviceCreateShaderModule(device, &desc);
    if (!module) { floor_fail(PROBE, "wgpuDeviceCreateShaderModule", 0); return 0; }
    return 1;
}

static int create_pipeline(void) {
    WGPURenderPipelineDescriptor desc = WGPU_RENDER_PIPELINE_DESCRIPTOR_INIT;
    WGPUFragmentState fragment = WGPU_FRAGMENT_STATE_INIT;
    WGPUColorTargetState target = WGPU_COLOR_TARGET_STATE_INIT;
    target.format = format;
    target.writeMask = WGPUColorWriteMask_All;
    fragment.module = module;
    fragment.entryPoint = view("fs_main");
    fragment.targetCount = 1;
    fragment.targets = &target;
    desc.vertex.module = module;
    desc.vertex.entryPoint = view("vs_main");
    desc.primitive.topology = WGPUPrimitiveTopology_TriangleStrip;
    desc.fragment = &fragment;
    pipeline = wgpuDeviceCreateRenderPipeline(device, &desc);
    if (!pipeline) { floor_fail(PROBE, "wgpuDeviceCreateRenderPipeline", 0); return 0; }
    return 1;
}

/* One quad per window. Returns 1 when presented, 2 when the surface reported Occluded (no
   texture, nothing to present), 0 on error. */
static int draw_and_present(unsigned index, unsigned* texture_status, unsigned* present_status) {
    WGPUSurfaceTexture surface_texture = WGPU_SURFACE_TEXTURE_INIT;
    WGPUTextureView target_view;
    WGPUCommandEncoder encoder;
    WGPURenderPassEncoder pass;
    WGPUCommandBuffer commands;
    WGPURenderPassColorAttachment color = WGPU_RENDER_PASS_COLOR_ATTACHMENT_INIT;
    WGPURenderPassDescriptor pass_desc = WGPU_RENDER_PASS_DESCRIPTOR_INIT;
    WGPUStatus present;
    wgpuSurfaceGetCurrentTexture(targets[index].surface, &surface_texture);
    *texture_status = (unsigned)surface_texture.status;
    *present_status = 0;
    if ((unsigned)surface_texture.status == (unsigned)WGPUSurfaceGetCurrentTextureStatus_Occluded) return 2;
    if (surface_texture.status != WGPUSurfaceGetCurrentTextureStatus_SuccessOptimal &&
        surface_texture.status != WGPUSurfaceGetCurrentTextureStatus_SuccessSuboptimal) {
        floor_fail(PROBE, "wgpuSurfaceGetCurrentTexture", (long)surface_texture.status);
        return 0;
    }
    /* Error paths leak the few objects already made: the probe exits right after (process teardown). */
    if (!surface_texture.texture) { floor_fail(PROBE, "surface texture null", 0); return 0; }
    target_view = wgpuTextureCreateView(surface_texture.texture, NULL);
    if (!target_view) { floor_fail(PROBE, "wgpuTextureCreateView", 0); return 0; }
    encoder = wgpuDeviceCreateCommandEncoder(device, NULL);
    if (!encoder) { floor_fail(PROBE, "wgpuDeviceCreateCommandEncoder", 0); return 0; }
    color.view = target_view;
    color.loadOp = WGPULoadOp_Clear;
    color.storeOp = WGPUStoreOp_Store;
    color.clearValue.r = 0.05; color.clearValue.g = 0.05; color.clearValue.b = 0.08; color.clearValue.a = 1.0;
    pass_desc.colorAttachmentCount = 1;
    pass_desc.colorAttachments = &color;
    pass = wgpuCommandEncoderBeginRenderPass(encoder, &pass_desc);
    if (!pass) { floor_fail(PROBE, "wgpuCommandEncoderBeginRenderPass", 0); return 0; }
    wgpuRenderPassEncoderSetPipeline(pass, pipeline);
    wgpuRenderPassEncoderDraw(pass, 4, 1, 0, 0);
    wgpuRenderPassEncoderEnd(pass);
    wgpuRenderPassEncoderRelease(pass);
    commands = wgpuCommandEncoderFinish(encoder, NULL);
    if (!commands) { floor_fail(PROBE, "wgpuCommandEncoderFinish", 0); return 0; }
    wgpuQueueSubmit(queue, 1, &commands);
    wgpuCommandBufferRelease(commands);
    wgpuCommandEncoderRelease(encoder);
    if (!floor_stage("first_submitted", index + 1)) return 0;
    present = wgpuSurfacePresent(targets[index].surface);
    *present_status = (unsigned)present;
    wgpuTextureViewRelease(target_view);
    wgpuTextureRelease(surface_texture.texture);
    if (present != WGPUStatus_Success) { floor_fail(PROBE, "wgpuSurfacePresent", (long)present); return 0; }
    if (!floor_stage("first_presented", index + 1)) return 0;
    return 1;
}

/* The device's effective bound (requested or wgpu default), read back. */
static unsigned device_bindings(void) {
    WGPULimits limits = WGPU_LIMITS_INIT;
    WGPUNativeLimits native_limits = WGPU_NATIVE_LIMITS_INIT;
    limits.nextInChain = &native_limits.chain;
    if (!device || wgpuDeviceGetLimits(device, &limits) != WGPUStatus_Success) return 0;
    return native_limits.maxNonSamplerBindings;
}

static void print_adapter(unsigned window) {
    WGPUAdapterInfo info = WGPU_ADAPTER_INFO_INIT;
    if (wgpuAdapterGetInfo(adapter, &info) != WGPUStatus_Success) return;
    printf("ADAPTER {\"window\":%u,\"backend\":%u,\"adapter_type\":%u,\"vendor_id\":%u,\"device_id\":%u,\"context_identity\":1,\"wgpu_version\":%u,"
           "\"gpu_memory_matches\":%u,\"gpu_match_luids\":%s,\"gpu_match_ns\":%llu,\"non_sampler_bindings\":%u}\n",
           window, (unsigned)info.backendType, (unsigned)info.adapterType, info.vendorID, info.deviceID, wgpuGetVersion(),
           gpu_matches, gpu_match_luids, (unsigned long long)gpu_match_ns, device_bindings());
    fflush(stdout);
    wgpuAdapterInfoFreeMembers(info);
}

static void release_all(unsigned windows) {
    unsigned i;
    if (device) (void)wgpuDevicePoll(device, 1, NULL);
    for (i = 0; i < windows; ++i) {
        if (targets[i].surface) { if (device) wgpuSurfaceUnconfigure(targets[i].surface); wgpuSurfaceRelease(targets[i].surface); }
        if (targets[i].window) DestroyWindow(targets[i].window);
    }
    if (pipeline) wgpuRenderPipelineRelease(pipeline);
    if (module) wgpuShaderModuleRelease(module);
    if (queue) wgpuQueueRelease(queue);
    if (device) wgpuDeviceRelease(device);
    if (adapter) wgpuAdapterRelease(adapter);
    if (instance) wgpuInstanceRelease(instance);
}

static int run(const FloorArgs* args) {
    unsigned i, occluded = 0, presents = 0;
    for (i = 0; i < args->windows; ++i) {
        RECT client;
        targets[i].window = floor_open_window(args->width, args->height);
        if (!targets[i].window) { floor_fail(PROBE, "CreateWindowEx", (long)GetLastError()); return 0; }
        if (!floor_stage("native_window_created", i + 1)) return 0;
        GetClientRect(targets[i].window, &client);
        if ((unsigned)client.right != args->width || (unsigned)client.bottom != args->height) { floor_fail(PROBE, "client size mismatch", 0); return 0; }
        if (i == 0) {
            if (!create_instance() || !floor_stage("instance_created", 1)) return 0;
        }
        targets[i].surface = create_surface(targets[i].window);
        if (!targets[i].surface) { floor_fail(PROBE, "wgpuInstanceCreateSurface", 0); return 0; }
        if (!floor_stage("surface_created", i + 1)) return 0;
        if (i == 0) {
            if (!request_adapter(targets[0].surface) || !match_gpu_memory() || !floor_stage("adapter_selected", 1)) return 0;
            if (!request_device() || !floor_stage("device_created", 1)) return 0;
            if (!choose_surface_format(targets[0].surface)) return 0;
        }
        configure(targets[i].surface, args->width, args->height);
        if (!floor_stage("surface_configured", i + 1)) return 0;
        if (i == 0) {
            if (!create_module() || !floor_stage("shader_module_created", 1)) return 0;
            if (!create_pipeline() || !floor_stage("pipeline_created", 1)) return 0;
        }
        print_adapter(i + 1);
    }
    for (i = 0; i < args->windows; ++i) {
        unsigned texture_status = 0, present_status = 0;
        int result = draw_and_present(i, &texture_status, &present_status);
        if (!result) return 0;
        if (result == 2) ++occluded; else ++presents;
        printf("FLOOR_PRESENT {\"window\":%u,\"texture_status\":%u,\"present_status\":%u,\"occluded\":%s}\n",
               i + 1, texture_status, present_status, result == 2 ? "true" : "false");
        fflush(stdout);
    }
    if (args->idle_seconds) {
        if (!floor_idle(args->idle_seconds, args->windows)) { floor_fail(PROBE, "idle wait", (long)GetLastError()); return 0; }
        if (!floor_stage("settled_idle", 0)) return 0;
    }
    floor_result(PROBE, args, presents, occluded);
    return 1;
}

int main(int argc, char** argv) {
    FloorArgs args;
    int ok;
    floor_clock_init();
    if (!floor_stage("main_entered", 0)) return 2;
    if (argc > 1 && !strcmp(argv[argc - 1], "--wgpu-default-bindings")) { non_sampler_bindings = 0; --argc; }
    if (!floor_parse_args(argc, argv, &args)) {
        fprintf(stderr, "usage: wgpu-floor-probe [--windows 1..16] [--size WxH<=8192] (--exit-after-first-present | --idle-seconds 1..120) [--wgpu-default-bindings]\n");
        return 64;
    }
    SetProcessDpiAwarenessContext(DPI_AWARENESS_CONTEXT_PER_MONITOR_AWARE_V2);
    ok = run(&args);
    release_all(args.windows);
    if (!floor_stage("renderer_released", 0)) return 2;
    floor_gpu_release();
    return ok ? 0 : 1;
}

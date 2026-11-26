/* E-RHI R1.1 oracle check: does wgpu-native (naga spv-in) accept build-shaders.py SPIR-V?
   Adapted from docs/architecture/gpu-rhi-evidence/wgpu_spv_test.c. Test-only, never shipped.
   argv: backend(dx12|vk) dir attribute_count stride then one or more pipelines as
   "vs_file:vs_entry:fs_file:fs_entry:dual(0|1)". Instance attributes are float32x4 at 16-byte steps
   (the fixture's generated layout). Prints the error count; exit 1 on any wgpu error. */
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include "webgpu/wgpu.h"

static WGPUAdapter adapter;
static WGPUDevice device;
static unsigned errors;

static void on_adapter(WGPURequestAdapterStatus s, WGPUAdapter a, WGPUStringView m, void* u1, void* u2)
{
    (void)m; (void)u1; (void)u2;
    if (s == WGPURequestAdapterStatus_Success) adapter = a;
}

static void on_device(WGPURequestDeviceStatus s, WGPUDevice d, WGPUStringView m, void* u1, void* u2)
{
    (void)m; (void)u1; (void)u2;
    if (s == WGPURequestDeviceStatus_Success) device = d;
}

static void on_error(WGPUDevice const* d, WGPUErrorType t, WGPUStringView m, void* u1, void* u2)
{
    (void)d; (void)u1; (void)u2;
    ++errors;
    printf("ERROR type=%u %.*s\n", (unsigned)t, (int)(m.length > 600 ? 600 : m.length), m.data);
}

static WGPUStringView sv(const char* t)
{
    WGPUStringView v;
    v.data = t;
    v.length = strlen(t);
    return v;
}

static WGPUShaderModule load(const char* dir, const char* name)
{
    char path[512];
    FILE* f;
    long n;
    uint32_t* words;
    WGPUShaderSourceSPIRV src = WGPU_SHADER_SOURCE_SPIRV_INIT;
    WGPUShaderModuleDescriptor desc = WGPU_SHADER_MODULE_DESCRIPTOR_INIT;
    WGPUShaderModule m;
    snprintf(path, sizeof(path), "%s/%s", dir, name);
    if (fopen_s(&f, path, "rb")) { printf("missing %s\n", path); exit(2); }
    fseek(f, 0, SEEK_END);
    n = ftell(f);
    fseek(f, 0, SEEK_SET);
    if (n <= 0 || n > (1 << 24) || n % 4) { printf("bad size %s\n", path); exit(2); }
    words = malloc((size_t)n);
    if (!words || fread(words, 1, (size_t)n, f) != (size_t)n) exit(2);
    fclose(f);
    src.codeSize = (uint32_t)(n / 4);
    src.code = words;
    desc.nextInChain = &src.chain;
    desc.label = sv(name);
    m = wgpuDeviceCreateShaderModule(device, &desc);
    free(words);
    printf("module %s -> %s (errors so far %u)\n", name, m ? "ok" : "null", errors);
    return m;
}

static WGPURenderPipeline pipeline(WGPUShaderModule vs, const char* ve, WGPUShaderModule fs, const char* fe, int dual,
                                   unsigned attribute_count, unsigned stride)
{
    WGPURenderPipelineDescriptor d = WGPU_RENDER_PIPELINE_DESCRIPTOR_INIT;
    WGPUFragmentState f = WGPU_FRAGMENT_STATE_INIT;
    WGPUColorTargetState t = WGPU_COLOR_TARGET_STATE_INIT;
    WGPUBlendState b = WGPU_BLEND_STATE_INIT;
    WGPUVertexAttribute attributes[16];
    WGPUVertexBufferLayout layout = WGPU_VERTEX_BUFFER_LAYOUT_INIT;
    unsigned i;
    if (!vs || !fs) return NULL;
    for (i = 0; i < attribute_count; ++i) {
        WGPUVertexAttribute a = WGPU_VERTEX_ATTRIBUTE_INIT;
        a.format = WGPUVertexFormat_Float32x4;
        a.offset = (uint64_t)i * 16;
        a.shaderLocation = i;
        attributes[i] = a;
    }
    layout.arrayStride = stride;
    layout.stepMode = WGPUVertexStepMode_Instance;
    layout.attributeCount = attribute_count;
    layout.attributes = attributes;
    t.format = WGPUTextureFormat_BGRA8UnormSrgb;
    if (dual) {
        b.color.srcFactor = WGPUBlendFactor_Src1;
        b.color.dstFactor = WGPUBlendFactor_OneMinusSrc1;
        b.alpha.srcFactor = WGPUBlendFactor_One;
        b.alpha.dstFactor = WGPUBlendFactor_OneMinusSrcAlpha;
        t.blend = &b;
        t.writeMask = WGPUColorWriteMask_Red | WGPUColorWriteMask_Green | WGPUColorWriteMask_Blue;
    }
    f.module = fs;
    f.entryPoint = sv(fe);
    f.targetCount = 1;
    f.targets = &t;
    d.vertex.module = vs;
    d.vertex.entryPoint = sv(ve);
    d.vertex.bufferCount = attribute_count ? 1 : 0;
    d.vertex.buffers = &layout;
    d.primitive.topology = WGPUPrimitiveTopology_TriangleStrip;
    d.fragment = &f;
    return wgpuDeviceCreateRenderPipeline(device, &d);
}

int main(int argc, char** argv)
{
    WGPUInstanceExtras extras;
    WGPUInstanceDescriptor id = WGPU_INSTANCE_DESCRIPTOR_INIT;
    WGPUInstance inst;
    WGPURequestAdapterOptions o = WGPU_REQUEST_ADAPTER_OPTIONS_INIT;
    WGPURequestAdapterCallbackInfo ac = WGPU_REQUEST_ADAPTER_CALLBACK_INFO_INIT;
    WGPUDeviceDescriptor dd = WGPU_DEVICE_DESCRIPTOR_INIT;
    WGPURequestDeviceCallbackInfo dc = WGPU_REQUEST_DEVICE_CALLBACK_INFO_INIT;
    WGPUFeatureName dual_feature = WGPUFeatureName_DualSourceBlending;
    unsigned attribute_count, stride;
    int vk, arg;
    setvbuf(stdout, NULL, _IONBF, 0);
    if (argc < 6) return 64;
    vk = !strcmp(argv[1], "vk");
    attribute_count = (unsigned)strtoul(argv[3], NULL, 10);
    stride = (unsigned)strtoul(argv[4], NULL, 10);
    if (attribute_count > 16 || stride > 2048 || stride < attribute_count * 16) return 64;
    memset(&extras, 0, sizeof(extras));
    extras.chain.sType = (WGPUSType)WGPUSType_InstanceExtras;
    extras.backends = vk ? WGPUInstanceBackend_Vulkan : WGPUInstanceBackend_DX12;
    id.nextInChain = &extras.chain;
    inst = wgpuCreateInstance(&id);
    o.backendType = vk ? WGPUBackendType_Vulkan : WGPUBackendType_D3D12;
    ac.mode = WGPUCallbackMode_AllowProcessEvents;
    ac.callback = on_adapter;
    (void)wgpuInstanceRequestAdapter(inst, &o, ac);
    wgpuInstanceProcessEvents(inst);
    if (!adapter) { printf("no adapter\n"); return 3; }
    dd.requiredFeatureCount = 1;
    dd.requiredFeatures = &dual_feature;
    dd.uncapturedErrorCallbackInfo.callback = on_error;
    dc.mode = WGPUCallbackMode_AllowProcessEvents;
    dc.callback = on_device;
    (void)wgpuAdapterRequestDevice(adapter, &dd, dc);
    wgpuInstanceProcessEvents(inst);
    if (!device) { printf("no device\n"); return 3; }
    for (arg = 5; arg < argc; ++arg) {
        char spec[512];
        char* parts[5];
        char* next = NULL;
        int n = 0;
        WGPURenderPipeline p;
        if (strlen(argv[arg]) >= sizeof(spec)) return 64;
        strcpy_s(spec, sizeof(spec), argv[arg]);
        for (char* tok = strtok_s(spec, ":", &next); tok && n < 5; tok = strtok_s(NULL, ":", &next)) parts[n++] = tok;
        if (n != 5) return 64;
        p = pipeline(load(argv[2], parts[0]), parts[1], load(argv[2], parts[2]), parts[3], atoi(parts[4]),
                     attribute_count, stride);
        printf("pipeline %s -> %s (errors %u)\n", argv[arg], p ? "ok" : "null", errors);
    }
    (void)wgpuDevicePoll(device, 1, NULL);
    wgpuInstanceProcessEvents(inst);
    printf("RESULT backend=%s errors=%u\n", argv[1], errors);
    return errors ? 1 : 0;
}

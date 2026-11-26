/* E-RHI scratch: does wgpu-native (prebuilt v29.0.1.1) accept Slang SPIR-V via WGPUShaderSourceSPIRV (naga spv-in)?
   argv[1] = dx12|vk, argv[2] = shader dir. Builds floor quad pipeline + dual-source pipeline; prints error count. */
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include "webgpu/wgpu.h"
static WGPUAdapter adapter; static WGPUDevice device; static unsigned errors;
static void on_adapter(WGPURequestAdapterStatus s, WGPUAdapter a, WGPUStringView m, void* u1, void* u2) { (void)m; (void)u1; (void)u2; if (s == WGPURequestAdapterStatus_Success) adapter = a; }
static void on_device(WGPURequestDeviceStatus s, WGPUDevice d, WGPUStringView m, void* u1, void* u2) { (void)m; (void)u1; (void)u2; if (s == WGPURequestDeviceStatus_Success) device = d; }
static void on_error(WGPUDevice const* d, WGPUErrorType t, WGPUStringView m, void* u1, void* u2) {
    (void)d; (void)u1; (void)u2; ++errors; printf("ERROR type=%u %.*s\n", (unsigned)t, (int)(m.length > 600 ? 600 : m.length), m.data);
}
static WGPUStringView sv(const char* t) { WGPUStringView v; v.data = t; v.length = strlen(t); return v; }
static WGPUShaderModule load(const char* dir, const char* name) {
    char path[512]; FILE* f; long n; uint32_t* words; WGPUShaderSourceSPIRV src = WGPU_SHADER_SOURCE_SPIRV_INIT;
    WGPUShaderModuleDescriptor desc = WGPU_SHADER_MODULE_DESCRIPTOR_INIT; WGPUShaderModule m;
    snprintf(path, sizeof(path), "%s/%s", dir, name);
    if (fopen_s(&f, path, "rb")) { printf("missing %s\n", path); exit(2); }
    fseek(f, 0, SEEK_END); n = ftell(f); fseek(f, 0, SEEK_SET);
    words = malloc((size_t)n); if (fread(words, 1, (size_t)n, f) != (size_t)n) exit(2); fclose(f);
    src.codeSize = (uint32_t)(n / 4); src.code = words; desc.nextInChain = &src.chain; desc.label = sv(name);
    m = wgpuDeviceCreateShaderModule(device, &desc); free(words);
    printf("module %s -> %s (errors so far %u)\n", name, m ? "ok" : "null", errors); return m;
}
static WGPURenderPipeline pipeline(WGPUShaderModule vs, const char* ve, WGPUShaderModule fs, const char* fe, int dual) {
    if (!vs || !fs) return NULL;
    WGPURenderPipelineDescriptor d = WGPU_RENDER_PIPELINE_DESCRIPTOR_INIT; WGPUFragmentState f = WGPU_FRAGMENT_STATE_INIT;
    WGPUColorTargetState t = WGPU_COLOR_TARGET_STATE_INIT; WGPUBlendState b = WGPU_BLEND_STATE_INIT;
    t.format = WGPUTextureFormat_BGRA8UnormSrgb;
    if (dual) { b.color.srcFactor = WGPUBlendFactor_Src1; b.color.dstFactor = WGPUBlendFactor_OneMinusSrc1; b.alpha.srcFactor = WGPUBlendFactor_One; b.alpha.dstFactor = WGPUBlendFactor_OneMinusSrcAlpha; t.blend = &b; t.writeMask = WGPUColorWriteMask_Red | WGPUColorWriteMask_Green | WGPUColorWriteMask_Blue; }
    f.module = fs; f.entryPoint = sv(fe); f.targetCount = 1; f.targets = &t;
    d.vertex.module = vs; d.vertex.entryPoint = sv(ve); d.primitive.topology = WGPUPrimitiveTopology_TriangleStrip; d.fragment = &f;
    return wgpuDeviceCreateRenderPipeline(device, &d);
}
int main(int argc, char** argv) {
    WGPUInstanceExtras extras; WGPUInstanceDescriptor id = WGPU_INSTANCE_DESCRIPTOR_INIT; WGPUInstance inst;
    WGPURequestAdapterOptions o = WGPU_REQUEST_ADAPTER_OPTIONS_INIT; WGPURequestAdapterCallbackInfo ac = WGPU_REQUEST_ADAPTER_CALLBACK_INFO_INIT;
    WGPUDeviceDescriptor dd = WGPU_DEVICE_DESCRIPTOR_INIT; WGPURequestDeviceCallbackInfo dc = WGPU_REQUEST_DEVICE_CALLBACK_INFO_INIT;
    WGPUFeatureName dual = WGPUFeatureName_DualSourceBlending; WGPURenderPipeline p1, p2; int vk;
    setvbuf(stdout, NULL, _IONBF, 0);
    if (argc < 3) return 64;
    vk = !strcmp(argv[1], "vk");
    memset(&extras, 0, sizeof(extras)); extras.chain.sType = (WGPUSType)WGPUSType_InstanceExtras;
    extras.backends = vk ? WGPUInstanceBackend_Vulkan : WGPUInstanceBackend_DX12; id.nextInChain = &extras.chain;
    inst = wgpuCreateInstance(&id);
    o.backendType = vk ? WGPUBackendType_Vulkan : WGPUBackendType_D3D12;
    ac.mode = WGPUCallbackMode_AllowProcessEvents; ac.callback = on_adapter; (void)wgpuInstanceRequestAdapter(inst, &o, ac); wgpuInstanceProcessEvents(inst);
    if (!adapter) { printf("no adapter\n"); return 1; }
    dd.requiredFeatureCount = 1; dd.requiredFeatures = &dual; dd.uncapturedErrorCallbackInfo.callback = on_error;
    dc.mode = WGPUCallbackMode_AllowProcessEvents; dc.callback = on_device; (void)wgpuAdapterRequestDevice(adapter, &dd, dc); wgpuInstanceProcessEvents(inst);
    if (!device) { printf("no device\n"); return 1; }
    p1 = pipeline(load(argv[2], "floor_vs.spv"), "vs_main", load(argv[2], "floor_ps.spv"), "ps_main", 0);
    printf("floor pipeline -> %s (errors %u)\n", p1 ? "ok" : "null", errors);
    p2 = pipeline(load(argv[2], "dual_vs.spv"), "vs", load(argv[2], "dual_fs.spv"), "fs", 1);
    printf("dual pipeline -> %s (errors %u)\n", p2 ? "ok" : "null", errors);
    (void)wgpuDevicePoll(device, 1, NULL); wgpuInstanceProcessEvents(inst);
    printf("RESULT backend=%s errors=%u\n", argv[1], errors);
    return errors ? 1 : 0;
}

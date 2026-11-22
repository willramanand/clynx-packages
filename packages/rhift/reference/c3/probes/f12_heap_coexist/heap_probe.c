/* 2.4h F12 probe (throwaway, outside src/; m4-t2.md 4.0 slice pulled into 2.4): can VK_EXT_descriptor_heap
   pipelines and descriptor-set pipelines coexist on ONE device, in ONE command buffer?
   Tier 1 (every adapter): VK_EXT_descriptor_heap / VK_EXT_descriptor_buffer offered + features.
   Tier 2 (adapters offering descriptorHeap): one device with descriptorHeap enabled; a set-mode compute pipeline
   whose layout holds a DYNAMIC uniform buffer (the Ptah T0 shape) + a heap-mode compute pipeline
   (VK_PIPELINE_CREATE_2_DESCRIPTOR_HEAP_BIT_EXT, no layout); one command buffer dispatches set-mode (descriptor set
   bound with a dynamic offset), heap-mode, set-mode again; submit + wait. Validation layer on when installed:
   any ERROR message = FAIL. Shaders are empty (`void main() {}`): the API-level mixing is what is probed, not
   descriptor reads through a heap (heap binding / vkCmdBindResourceHeapEXT untested).
   Built against the pinned SDK headers (dependencies.json vulkan_sdk); the loader is opened at run time.
   Exit 0 = probe ran (verdict printed per adapter), 1 = probe error. */
#include <stdio.h>
#include <string.h>
#include <stdlib.h>
#include <vulkan/vulkan_core.h>
#ifdef _WIN32
#include <windows.h>
#define LOAD() (void *)LoadLibraryA("vulkan-1.dll")
#define SYM(lib, name) (void *)GetProcAddress((HMODULE)(lib), name)
#else
#include <dlfcn.h>
#define LOAD() dlopen("libvulkan.so.1", RTLD_NOW)
#define SYM(lib, name) dlsym(lib, name)
#endif

static PFN_vkGetInstanceProcAddr gipa;
static int g_errors, g_warnings;

static VKAPI_ATTR VkBool32 VKAPI_CALL on_message(VkDebugUtilsMessageSeverityFlagBitsEXT severity,
                                                 VkDebugUtilsMessageTypeFlagsEXT type,
                                                 const VkDebugUtilsMessengerCallbackDataEXT *data, void *user)
{
    (void)user;
    if (!(type & VK_DEBUG_UTILS_MESSAGE_TYPE_VALIDATION_BIT_EXT)) {  /* loader / layer housekeeping: not counted */
        printf("    loader note: %s\n", data->pMessage);
        return VK_FALSE;
    }
    if (severity & VK_DEBUG_UTILS_MESSAGE_SEVERITY_ERROR_BIT_EXT) {
        g_errors++;
        printf("    VALIDATION ERROR: %s\n", data->pMessage);
    } else if (severity & VK_DEBUG_UTILS_MESSAGE_SEVERITY_WARNING_BIT_EXT) {
        g_warnings++;
        printf("    validation warning: %s\n", data->pMessage);
    }
    return VK_FALSE;
}

/* void main() {} compute, LocalSize 1 1 1, SPIR-V 1.6 (same module as tests/shaders/test_tools_real.py). */
static const uint32_t k_spirv[] = {
    0x07230203, 0x00010600, 0, 5, 0,
    (2u << 16) | 17, 1,                            /* OpCapability Shader */
    (3u << 16) | 14, 0, 1,                         /* OpMemoryModel Logical GLSL450 */
    (5u << 16) | 15, 5, 3, 0x6e69616d, 0,          /* OpEntryPoint GLCompute %3 "main" */
    (6u << 16) | 16, 3, 17, 1, 1, 1,               /* OpExecutionMode %3 LocalSize 1 1 1 */
    (2u << 16) | 19, 1,                            /* %1 = OpTypeVoid */
    (3u << 16) | 33, 2, 1,                         /* %2 = OpTypeFunction %1 */
    (5u << 16) | 54, 1, 3, 0, 2,                   /* %3 = OpFunction %1 None %2 */
    (2u << 16) | 248, 4,                           /* %4 = OpLabel */
    (1u << 16) | 253,                              /* OpReturn */
    (1u << 16) | 56,                               /* OpFunctionEnd */
};

static int has_ext(const VkExtensionProperties *e, uint32_t n, const char *name)
{
    for (uint32_t i = 0; i < n; i++)
        if (!strcmp(e[i].extensionName, name)) return 1;
    return 0;
}

#define CHECK(call) do { VkResult r_ = (call); if (r_ != VK_SUCCESS) { \
    printf("    FAIL %s = %d\n", #call, (int)r_); ok = 0; goto done; } } while (0)

/* Tier 2 on one physical device. 1 = coexistence held (no error), 0 = failed. */
static int tier2(VkInstance inst, VkPhysicalDevice pd)
{
    int ok = 1;
#define IFN(name) PFN_##name name = (PFN_##name)gipa(inst, #name)
    IFN(vkGetPhysicalDeviceQueueFamilyProperties);
    IFN(vkCreateDevice);
    IFN(vkGetDeviceProcAddr);
    uint32_t nf = 16;
    VkQueueFamilyProperties qf[16];
    vkGetPhysicalDeviceQueueFamilyProperties(pd, &nf, qf);
    uint32_t family = UINT32_MAX;
    for (uint32_t i = 0; i < nf && family == UINT32_MAX; i++)
        if (qf[i].queueFlags & VK_QUEUE_COMPUTE_BIT) family = i;
    if (family == UINT32_MAX) { printf("    no compute family\n"); return 0; }

    VkPhysicalDeviceDescriptorHeapFeaturesEXT heap = { VK_STRUCTURE_TYPE_PHYSICAL_DEVICE_DESCRIPTOR_HEAP_FEATURES_EXT };
    heap.descriptorHeap = VK_TRUE;
    VkPhysicalDeviceVulkan14Features f14 = { VK_STRUCTURE_TYPE_PHYSICAL_DEVICE_VULKAN_1_4_FEATURES, &heap };
    f14.maintenance5 = VK_TRUE;
    VkPhysicalDeviceVulkan13Features f13 = { VK_STRUCTURE_TYPE_PHYSICAL_DEVICE_VULKAN_1_3_FEATURES, &f14 };
    f13.synchronization2 = VK_TRUE;
    VkPhysicalDeviceVulkan12Features f12 = { VK_STRUCTURE_TYPE_PHYSICAL_DEVICE_VULKAN_1_2_FEATURES, &f13 };
    f12.bufferDeviceAddress = VK_TRUE;
    VkPhysicalDeviceFeatures2 f2 = { VK_STRUCTURE_TYPE_PHYSICAL_DEVICE_FEATURES_2, &f12 };
    float prio = 1.0f;
    VkDeviceQueueCreateInfo qi = { VK_STRUCTURE_TYPE_DEVICE_QUEUE_CREATE_INFO, NULL, 0, family, 1, &prio };
    const char *exts[] = { VK_EXT_DESCRIPTOR_HEAP_EXTENSION_NAME };
    VkDeviceCreateInfo di = { VK_STRUCTURE_TYPE_DEVICE_CREATE_INFO, &f2, 0, 1, &qi, 0, NULL, 1, exts, NULL };
    VkDevice dev = VK_NULL_HANDLE;
    VkDescriptorSetLayout dsl = VK_NULL_HANDLE;
    VkPipelineLayout layout = VK_NULL_HANDLE;
    VkShaderModule mod = VK_NULL_HANDLE;
    VkPipeline set_pipe = VK_NULL_HANDLE, heap_pipe = VK_NULL_HANDLE;
    VkDescriptorPool pool = VK_NULL_HANDLE;
    VkBuffer ub = VK_NULL_HANDLE;
    VkDeviceMemory mem = VK_NULL_HANDLE;
    VkCommandPool cpool = VK_NULL_HANDLE;
    VkResult cr = vkCreateDevice(pd, &di, NULL, &dev);
    if (cr != VK_SUCCESS) { printf("    FAIL vkCreateDevice = %d\n", (int)cr); return 0; }
    printf("    device with descriptorHeap: created\n");
#define DFN(name) PFN_##name name = (PFN_##name)vkGetDeviceProcAddr(dev, #name)
    DFN(vkCreateDescriptorSetLayout); DFN(vkDestroyDescriptorSetLayout);
    DFN(vkCreatePipelineLayout); DFN(vkDestroyPipelineLayout); DFN(vkCreateShaderModule); DFN(vkDestroyShaderModule);
    DFN(vkCreateComputePipelines); DFN(vkDestroyPipeline); DFN(vkCreateDescriptorPool); DFN(vkDestroyDescriptorPool);
    DFN(vkAllocateDescriptorSets); DFN(vkUpdateDescriptorSets); DFN(vkCreateBuffer); DFN(vkDestroyBuffer);
    DFN(vkGetBufferMemoryRequirements); DFN(vkAllocateMemory); DFN(vkFreeMemory); DFN(vkBindBufferMemory);
    DFN(vkCreateCommandPool); DFN(vkDestroyCommandPool); DFN(vkAllocateCommandBuffers); DFN(vkBeginCommandBuffer);
    DFN(vkEndCommandBuffer); DFN(vkCmdBindPipeline); DFN(vkCmdBindDescriptorSets); DFN(vkCmdDispatch);
    DFN(vkGetDeviceQueue); DFN(vkQueueSubmit); DFN(vkQueueWaitIdle);

    /* Set mode: layout = set 0 { binding 0 UNIFORM_BUFFER_DYNAMIC } (heap layouts may not hold one: F12 rule). */
    VkDescriptorSetLayoutBinding b = { 0, VK_DESCRIPTOR_TYPE_UNIFORM_BUFFER_DYNAMIC, 1, VK_SHADER_STAGE_COMPUTE_BIT, NULL };
    VkDescriptorSetLayoutCreateInfo dli = { VK_STRUCTURE_TYPE_DESCRIPTOR_SET_LAYOUT_CREATE_INFO, NULL, 0, 1, &b };
    CHECK(vkCreateDescriptorSetLayout(dev, &dli, NULL, &dsl));
    VkPipelineLayoutCreateInfo pli = { VK_STRUCTURE_TYPE_PIPELINE_LAYOUT_CREATE_INFO, NULL, 0, 1, &dsl, 0, NULL };
    CHECK(vkCreatePipelineLayout(dev, &pli, NULL, &layout));
    VkShaderModuleCreateInfo smi = { VK_STRUCTURE_TYPE_SHADER_MODULE_CREATE_INFO, NULL, 0, sizeof k_spirv, k_spirv };
    CHECK(vkCreateShaderModule(dev, &smi, NULL, &mod));
    VkComputePipelineCreateInfo cpi = { VK_STRUCTURE_TYPE_COMPUTE_PIPELINE_CREATE_INFO };
    cpi.stage.sType = VK_STRUCTURE_TYPE_PIPELINE_SHADER_STAGE_CREATE_INFO;
    cpi.stage.stage = VK_SHADER_STAGE_COMPUTE_BIT;
    cpi.stage.module = mod;
    cpi.stage.pName = "main";
    cpi.layout = layout;
    CHECK(vkCreateComputePipelines(dev, VK_NULL_HANDLE, 1, &cpi, NULL, &set_pipe));
    printf("    set-mode pipeline (dynamic UB layout): created\n");
    /* Heap mode: flags2 DESCRIPTOR_HEAP, no layout. */
    VkPipelineCreateFlags2CreateInfo f2i = { VK_STRUCTURE_TYPE_PIPELINE_CREATE_FLAGS_2_CREATE_INFO };
    f2i.flags = VK_PIPELINE_CREATE_2_DESCRIPTOR_HEAP_BIT_EXT;
    cpi.pNext = &f2i;
    cpi.layout = VK_NULL_HANDLE;
    CHECK(vkCreateComputePipelines(dev, VK_NULL_HANDLE, 1, &cpi, NULL, &heap_pipe));
    printf("    heap-mode pipeline (PIPELINE_CREATE_2_DESCRIPTOR_HEAP_BIT_EXT, no layout): created\n");

    /* Descriptor set with a dynamic UB. */
    VkDescriptorPoolSize ps = { VK_DESCRIPTOR_TYPE_UNIFORM_BUFFER_DYNAMIC, 1 };
    VkDescriptorPoolCreateInfo dpi = { VK_STRUCTURE_TYPE_DESCRIPTOR_POOL_CREATE_INFO, NULL, 0, 1, 1, &ps };
    CHECK(vkCreateDescriptorPool(dev, &dpi, NULL, &pool));
    VkDescriptorSetAllocateInfo dai = { VK_STRUCTURE_TYPE_DESCRIPTOR_SET_ALLOCATE_INFO, NULL, pool, 1, &dsl };
    VkDescriptorSet set;
    CHECK(vkAllocateDescriptorSets(dev, &dai, &set));
    VkBufferCreateInfo bi = { VK_STRUCTURE_TYPE_BUFFER_CREATE_INFO, NULL, 0, 65536, VK_BUFFER_USAGE_UNIFORM_BUFFER_BIT };
    CHECK(vkCreateBuffer(dev, &bi, NULL, &ub));
    VkMemoryRequirements req;
    vkGetBufferMemoryRequirements(dev, ub, &req);
    uint32_t type = 0;
    while (type < 32 && !(req.memoryTypeBits & (1u << type))) type++;
    VkMemoryAllocateInfo mai = { VK_STRUCTURE_TYPE_MEMORY_ALLOCATE_INFO, NULL, req.size, type };
    CHECK(vkAllocateMemory(dev, &mai, NULL, &mem));
    CHECK(vkBindBufferMemory(dev, ub, mem, 0));
    VkDescriptorBufferInfo dbi = { ub, 0, 256 };
    VkWriteDescriptorSet w = { VK_STRUCTURE_TYPE_WRITE_DESCRIPTOR_SET, NULL, set, 0, 0, 1,
                               VK_DESCRIPTOR_TYPE_UNIFORM_BUFFER_DYNAMIC, NULL, &dbi, NULL };
    vkUpdateDescriptorSets(dev, 1, &w, 0, NULL);

    VkCommandPoolCreateInfo cpci = { VK_STRUCTURE_TYPE_COMMAND_POOL_CREATE_INFO, NULL, 0, family };
    CHECK(vkCreateCommandPool(dev, &cpci, NULL, &cpool));
    VkCommandBufferAllocateInfo cbai = { VK_STRUCTURE_TYPE_COMMAND_BUFFER_ALLOCATE_INFO, NULL, cpool,
                                         VK_COMMAND_BUFFER_LEVEL_PRIMARY, 1 };
    VkCommandBuffer cb;
    CHECK(vkAllocateCommandBuffers(dev, &cbai, &cb));
    VkCommandBufferBeginInfo cbbi = { VK_STRUCTURE_TYPE_COMMAND_BUFFER_BEGIN_INFO };
    CHECK(vkBeginCommandBuffer(cb, &cbbi));
    uint32_t dyn = 256;
    vkCmdBindPipeline(cb, VK_PIPELINE_BIND_POINT_COMPUTE, set_pipe);
    vkCmdBindDescriptorSets(cb, VK_PIPELINE_BIND_POINT_COMPUTE, layout, 0, 1, &set, 1, &dyn);
    vkCmdDispatch(cb, 1, 1, 1);
    vkCmdBindPipeline(cb, VK_PIPELINE_BIND_POINT_COMPUTE, heap_pipe);
    vkCmdDispatch(cb, 1, 1, 1);
    vkCmdBindPipeline(cb, VK_PIPELINE_BIND_POINT_COMPUTE, set_pipe);
    vkCmdBindDescriptorSets(cb, VK_PIPELINE_BIND_POINT_COMPUTE, layout, 0, 1, &set, 1, &dyn);
    vkCmdDispatch(cb, 1, 1, 1);
    CHECK(vkEndCommandBuffer(cb));
    VkQueue q;
    vkGetDeviceQueue(dev, family, 0, &q);
    VkSubmitInfo si = { VK_STRUCTURE_TYPE_SUBMIT_INFO, NULL, 0, NULL, NULL, 1, &cb, 0, NULL };
    CHECK(vkQueueSubmit(q, 1, &si, VK_NULL_HANDLE));
    CHECK(vkQueueWaitIdle(q));
    printf("    one command buffer: set-mode dispatch, heap-mode dispatch, set-mode dispatch: submitted + idle\n");
done:
    if (dev) {
        if (cpool) vkDestroyCommandPool(dev, cpool, NULL);
        if (pool) vkDestroyDescriptorPool(dev, pool, NULL);
        if (ub) vkDestroyBuffer(dev, ub, NULL);
        if (mem) vkFreeMemory(dev, mem, NULL);
        if (heap_pipe) vkDestroyPipeline(dev, heap_pipe, NULL);
        if (set_pipe) vkDestroyPipeline(dev, set_pipe, NULL);
        if (mod) vkDestroyShaderModule(dev, mod, NULL);
        if (layout) vkDestroyPipelineLayout(dev, layout, NULL);
        if (dsl) vkDestroyDescriptorSetLayout(dev, dsl, NULL);
        PFN_vkDestroyDevice destroy = (PFN_vkDestroyDevice)vkGetDeviceProcAddr(dev, "vkDestroyDevice");
        destroy(dev, NULL);
    }
    return ok;
}

int main(void)
{
    setvbuf(stdout, NULL, _IONBF, 0);
    void *lib = LOAD();
    if (!lib) { printf("heap_probe: no Vulkan loader\n"); return 1; }
    gipa = (PFN_vkGetInstanceProcAddr)SYM(lib, "vkGetInstanceProcAddr");
    PFN_vkEnumerateInstanceLayerProperties enum_layers =
        (PFN_vkEnumerateInstanceLayerProperties)gipa(NULL, "vkEnumerateInstanceLayerProperties");
    PFN_vkCreateInstance create_instance = (PFN_vkCreateInstance)gipa(NULL, "vkCreateInstance");
    uint32_t nl = 0;
    enum_layers(&nl, NULL);
    VkLayerProperties *layers = calloc(nl ? nl : 1, sizeof *layers);
    enum_layers(&nl, layers);
    int validation = 0;
    for (uint32_t i = 0; i < nl; i++)
        if (!strcmp(layers[i].layerName, "VK_LAYER_KHRONOS_validation")) validation = 1;
    free(layers);
    const char *layer = "VK_LAYER_KHRONOS_validation";
    const char *iext = VK_EXT_DEBUG_UTILS_EXTENSION_NAME;
    VkApplicationInfo app = { VK_STRUCTURE_TYPE_APPLICATION_INFO, NULL, "f12_heap_probe", 1, NULL, 0, VK_API_VERSION_1_4 };
    VkDebugUtilsMessengerCreateInfoEXT mci = { VK_STRUCTURE_TYPE_DEBUG_UTILS_MESSENGER_CREATE_INFO_EXT };
    mci.messageSeverity = VK_DEBUG_UTILS_MESSAGE_SEVERITY_ERROR_BIT_EXT | VK_DEBUG_UTILS_MESSAGE_SEVERITY_WARNING_BIT_EXT;
    mci.messageType = VK_DEBUG_UTILS_MESSAGE_TYPE_GENERAL_BIT_EXT | VK_DEBUG_UTILS_MESSAGE_TYPE_VALIDATION_BIT_EXT;
    mci.pfnUserCallback = on_message;
    VkInstanceCreateInfo ici = { VK_STRUCTURE_TYPE_INSTANCE_CREATE_INFO, validation ? &mci : NULL, 0, &app,
                                 validation ? 1u : 0u, &layer, validation ? 1u : 0u, &iext };
    VkInstance inst;
    VkResult r = create_instance(&ici, NULL, &inst);
    if (r != VK_SUCCESS) { printf("heap_probe: vkCreateInstance = %d\n", (int)r); return 1; }
    printf("heap_probe: validation layer %s\n", validation ? "on" : "absent (tier 2 = runtime only, unvalidated)");
    PFN_vkCreateDebugUtilsMessengerEXT create_messenger =
        (PFN_vkCreateDebugUtilsMessengerEXT)gipa(inst, "vkCreateDebugUtilsMessengerEXT");
    PFN_vkDestroyDebugUtilsMessengerEXT destroy_messenger =
        (PFN_vkDestroyDebugUtilsMessengerEXT)gipa(inst, "vkDestroyDebugUtilsMessengerEXT");
    VkDebugUtilsMessengerEXT messenger = VK_NULL_HANDLE;
    if (validation) create_messenger(inst, &mci, NULL, &messenger);
    PFN_vkEnumeratePhysicalDevices enum_pd = (PFN_vkEnumeratePhysicalDevices)gipa(inst, "vkEnumeratePhysicalDevices");
    PFN_vkGetPhysicalDeviceProperties props_fn = (PFN_vkGetPhysicalDeviceProperties)gipa(inst, "vkGetPhysicalDeviceProperties");
    PFN_vkGetPhysicalDeviceFeatures2 feat_fn = (PFN_vkGetPhysicalDeviceFeatures2)gipa(inst, "vkGetPhysicalDeviceFeatures2");
    PFN_vkEnumerateDeviceExtensionProperties enum_ext =
        (PFN_vkEnumerateDeviceExtensionProperties)gipa(inst, "vkEnumerateDeviceExtensionProperties");
    uint32_t npd = 8;
    VkPhysicalDevice pds[8];
    enum_pd(inst, &npd, pds);
    int coexist_yes = 0, coexist_no = 0;
    for (uint32_t i = 0; i < npd; i++) {
        VkPhysicalDeviceProperties p;
        props_fn(pds[i], &p);
        uint32_t ne = 0;
        enum_ext(pds[i], NULL, &ne, NULL);
        VkExtensionProperties *e = calloc(ne ? ne : 1, sizeof *e);
        enum_ext(pds[i], NULL, &ne, e);
        int has_heap = has_ext(e, ne, VK_EXT_DESCRIPTOR_HEAP_EXTENSION_NAME);
        int has_buf = has_ext(e, ne, VK_EXT_DESCRIPTOR_BUFFER_EXTENSION_NAME);
        free(e);
        VkPhysicalDeviceDescriptorBufferFeaturesEXT db = { VK_STRUCTURE_TYPE_PHYSICAL_DEVICE_DESCRIPTOR_BUFFER_FEATURES_EXT };
        VkPhysicalDeviceDescriptorHeapFeaturesEXT dh = { VK_STRUCTURE_TYPE_PHYSICAL_DEVICE_DESCRIPTOR_HEAP_FEATURES_EXT };
        void *chain = NULL;
        if (has_buf) { db.pNext = chain; chain = &db; }
        if (has_heap) { dh.pNext = chain; chain = &dh; }
        VkPhysicalDeviceFeatures2 f2 = { VK_STRUCTURE_TYPE_PHYSICAL_DEVICE_FEATURES_2, chain };
        feat_fn(pds[i], &f2);
        printf("[%u] %s (api %u.%u.%u, driver 0x%x)\n", i, p.deviceName, VK_API_VERSION_MAJOR(p.apiVersion),
               VK_API_VERSION_MINOR(p.apiVersion), VK_API_VERSION_PATCH(p.apiVersion), p.driverVersion);
        printf("    tier 1: VK_EXT_descriptor_heap %s (descriptorHeap %u), VK_EXT_descriptor_buffer %s (descriptorBuffer %u)\n",
               has_heap ? "offered" : "absent", dh.descriptorHeap, has_buf ? "offered" : "absent", db.descriptorBuffer);
        if (!has_heap || !dh.descriptorHeap || VK_API_VERSION_MINOR(p.apiVersion) < 4) {
            printf("    tier 2: skipped (no descriptorHeap or < Vulkan 1.4)\n");
            continue;
        }
        int e0 = g_errors;
        int t2 = tier2(inst, pds[i]);
        int clean = t2 && g_errors == e0;
        printf("    tier 2: coexistence %s (%d validation errors)\n", clean ? "YES" : "NO / unproven", g_errors - e0);
        if (clean) coexist_yes++; else coexist_no++;
    }
    if (messenger) destroy_messenger(inst, messenger, NULL);
    PFN_vkDestroyInstance destroy_instance = (PFN_vkDestroyInstance)gipa(inst, "vkDestroyInstance");
    destroy_instance(inst, NULL);
    printf("heap_probe: %u adapters, tier 2 coexistence yes %d / no %d, validation errors %d, warnings %d\n", npd,
           coexist_yes, coexist_no, g_errors, g_warnings);
    return 0;
}

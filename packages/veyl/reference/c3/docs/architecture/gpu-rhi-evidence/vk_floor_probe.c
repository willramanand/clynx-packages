/* E-RHI scratch P-vk floor probe (test-only; mirrors SB4 d3d12/wgpu probes, same log schema).
   Raw Vulkan 1.3: loader instance -> win32 surface per hidden window -> physical device -> device
   (dynamic rendering + sync2) -> FIFO sRGB swapchain -> one pipeline from offline SPIR-V (Slang)
   -> one quad -> present. Env: PTAH_VK_VALIDATE=1 enables Khronos validation (correctness run only);
   PTAH_VK_ALPHA=premul requests PRE_MULTIPLIED composite alpha (transparency check). */
#include "floor_probe_common.h"
#define VK_USE_PLATFORM_WIN32_KHR
#include <vulkan/vulkan.h>
#include "floor_quad_vs_spv.h"
#include "floor_quad_ps_spv.h"

#define PROBE "vk"
#define MAX_IMAGES 8u

typedef struct Target {
    HWND window;
    VkSurfaceKHR surface;
    VkSwapchainKHR swapchain;
    uint32_t image_count;
    VkImage images[MAX_IMAGES];
    VkImageView views[MAX_IMAGES];
    VkSemaphore acquired;
    VkSemaphore rendered[MAX_IMAGES];
    VkExtent2D extent;
} Target;

static VkInstance instance;
static VkPhysicalDevice physical;
static VkDevice device;
static VkQueue queue;
static uint32_t family = UINT32_MAX;
static VkCommandPool pool;
static VkCommandBuffer cmd;
static VkFence fence;
static VkShaderModule vs, ps;
static VkPipelineLayout layout;
static VkPipeline pipeline;
static VkFormat format = VK_FORMAT_UNDEFINED;
static VkCompositeAlphaFlagBitsKHR alpha_mode = VK_COMPOSITE_ALPHA_OPAQUE_BIT_KHR;
static unsigned alpha_supported;
static int want_premul, validate;
static Target targets[FLOOR_MAX_WINDOWS];
static unsigned gpu_matches;
static char gpu_match_luids[128];
static VkPhysicalDeviceProperties props;

#define CHECK(expr, what) do { VkResult r_ = (expr); if (r_ != VK_SUCCESS) { floor_fail(PROBE, what, (long)r_); return 0; } } while (0)

static int env_flag(const char* name, const char* value) {
    char buffer[16];
    DWORD n = GetEnvironmentVariableA(name, buffer, sizeof(buffer));
    return n > 0 && n < sizeof(buffer) && !strcmp(buffer, value);
}

static int create_instance(void) {
    const char* extensions[] = { VK_KHR_SURFACE_EXTENSION_NAME, VK_KHR_WIN32_SURFACE_EXTENSION_NAME };
    const char* layers[] = { "VK_LAYER_KHRONOS_validation" };
    VkApplicationInfo app;
    VkInstanceCreateInfo info;
    memset(&app, 0, sizeof(app)); memset(&info, 0, sizeof(info));
    app.sType = VK_STRUCTURE_TYPE_APPLICATION_INFO;
    app.pApplicationName = "ptah-floor-probe";
    app.apiVersion = VK_API_VERSION_1_3;
    info.sType = VK_STRUCTURE_TYPE_INSTANCE_CREATE_INFO;
    info.pApplicationInfo = &app;
    info.enabledExtensionCount = 2;
    info.ppEnabledExtensionNames = extensions;
    if (validate) { info.enabledLayerCount = 1; info.ppEnabledLayerNames = layers; }
    CHECK(vkCreateInstance(&info, NULL, &instance), "vkCreateInstance");
    return 1;
}

static int create_surface(Target* target) {
    VkWin32SurfaceCreateInfoKHR info;
    memset(&info, 0, sizeof(info));
    info.sType = VK_STRUCTURE_TYPE_WIN32_SURFACE_CREATE_INFO_KHR;
    info.hinstance = GetModuleHandleW(NULL);
    info.hwnd = target->window;
    CHECK(vkCreateWin32SurfaceKHR(instance, &info, NULL, &target->surface), "vkCreateWin32SurfaceKHR");
    return 1;
}

/* First discrete, else first integrated, else first non-CPU device with a graphics+present family. */
static int select_physical(VkSurfaceKHR surface) {
    VkPhysicalDevice devices[16];
    uint32_t count = 16, pass, i, f;
    VkResult r = vkEnumeratePhysicalDevices(instance, &count, devices);
    if (r != VK_SUCCESS && r != VK_INCOMPLETE) { floor_fail(PROBE, "vkEnumeratePhysicalDevices", (long)r); return 0; }
    for (pass = 0; pass < 3; ++pass) {
        for (i = 0; i < count; ++i) {
            VkPhysicalDeviceProperties p;
            VkQueueFamilyProperties families[32];
            uint32_t family_count = 32;
            vkGetPhysicalDeviceProperties(devices[i], &p);
            if (p.apiVersion < VK_API_VERSION_1_3 || p.deviceType == VK_PHYSICAL_DEVICE_TYPE_CPU) continue;
            if (pass == 0 && p.deviceType != VK_PHYSICAL_DEVICE_TYPE_DISCRETE_GPU) continue;
            if (pass == 1 && p.deviceType != VK_PHYSICAL_DEVICE_TYPE_INTEGRATED_GPU) continue;
            vkGetPhysicalDeviceQueueFamilyProperties(devices[i], &family_count, families);
            for (f = 0; f < family_count; ++f) {
                VkBool32 present = VK_FALSE;
                if (!(families[f].queueFlags & VK_QUEUE_GRAPHICS_BIT)) continue;
                if (vkGetPhysicalDeviceSurfaceSupportKHR(devices[i], f, surface, &present) != VK_SUCCESS || !present) continue;
                physical = devices[i]; family = f; props = p;
                gpu_matches = floor_gpu_match(p.vendorID, p.deviceID, gpu_match_luids, sizeof(gpu_match_luids));
                return 1;
            }
        }
    }
    floor_fail(PROBE, "no Vulkan 1.3 GPU with graphics+present", 0);
    return 0;
}

static int create_device(void) {
    const char* extensions[] = { VK_KHR_SWAPCHAIN_EXTENSION_NAME };
    float priority = 1.0f;
    VkDeviceQueueCreateInfo queue_info;
    VkPhysicalDeviceVulkan11Features features11;
    VkPhysicalDeviceVulkan13Features features13;
    VkDeviceCreateInfo info;
    VkCommandPoolCreateInfo pool_info;
    VkCommandBufferAllocateInfo alloc;
    VkFenceCreateInfo fence_info;
    memset(&queue_info, 0, sizeof(queue_info)); memset(&features13, 0, sizeof(features13)); memset(&info, 0, sizeof(info));
    queue_info.sType = VK_STRUCTURE_TYPE_DEVICE_QUEUE_CREATE_INFO;
    queue_info.queueFamilyIndex = family; queue_info.queueCount = 1; queue_info.pQueuePriorities = &priority;
    features13.sType = VK_STRUCTURE_TYPE_PHYSICAL_DEVICE_VULKAN_1_3_FEATURES;
    features13.dynamicRendering = VK_TRUE; features13.synchronization2 = VK_TRUE;
    /* Slang SV_VertexID -> SPIR-V VertexIndex - BaseVertex (D3D parity) -> DrawParameters capability. */
    memset(&features11, 0, sizeof(features11));
    features11.sType = VK_STRUCTURE_TYPE_PHYSICAL_DEVICE_VULKAN_1_1_FEATURES;
    features11.shaderDrawParameters = VK_TRUE;
    features13.pNext = &features11;
    info.sType = VK_STRUCTURE_TYPE_DEVICE_CREATE_INFO;
    info.pNext = &features13;
    info.queueCreateInfoCount = 1; info.pQueueCreateInfos = &queue_info;
    info.enabledExtensionCount = 1; info.ppEnabledExtensionNames = extensions;
    CHECK(vkCreateDevice(physical, &info, NULL, &device), "vkCreateDevice");
    vkGetDeviceQueue(device, family, 0, &queue);
    memset(&pool_info, 0, sizeof(pool_info));
    pool_info.sType = VK_STRUCTURE_TYPE_COMMAND_POOL_CREATE_INFO;
    pool_info.flags = VK_COMMAND_POOL_CREATE_RESET_COMMAND_BUFFER_BIT;
    pool_info.queueFamilyIndex = family;
    CHECK(vkCreateCommandPool(device, &pool_info, NULL, &pool), "vkCreateCommandPool");
    memset(&alloc, 0, sizeof(alloc));
    alloc.sType = VK_STRUCTURE_TYPE_COMMAND_BUFFER_ALLOCATE_INFO;
    alloc.commandPool = pool; alloc.level = VK_COMMAND_BUFFER_LEVEL_PRIMARY; alloc.commandBufferCount = 1;
    CHECK(vkAllocateCommandBuffers(device, &alloc, &cmd), "vkAllocateCommandBuffers");
    memset(&fence_info, 0, sizeof(fence_info));
    fence_info.sType = VK_STRUCTURE_TYPE_FENCE_CREATE_INFO;
    CHECK(vkCreateFence(device, &fence_info, NULL, &fence), "vkCreateFence");
    return 1;
}

/* Engine rule (renderer.c3 srgb_surface): BGRA8 sRGB, else RGBA8 sRGB. */
static int choose_format(VkSurfaceKHR surface) {
    VkSurfaceFormatKHR formats[64];
    uint32_t count = 64, i;
    VkResult r = vkGetPhysicalDeviceSurfaceFormatsKHR(physical, surface, &count, formats);
    if (r != VK_SUCCESS && r != VK_INCOMPLETE) { floor_fail(PROBE, "vkGetPhysicalDeviceSurfaceFormatsKHR", (long)r); return 0; }
    for (i = 0; i < count && format == VK_FORMAT_UNDEFINED; ++i)
        if (formats[i].colorSpace == VK_COLOR_SPACE_SRGB_NONLINEAR_KHR &&
            (formats[i].format == VK_FORMAT_B8G8R8A8_SRGB || formats[i].format == VK_FORMAT_R8G8B8A8_SRGB)) format = formats[i].format;
    if (format == VK_FORMAT_UNDEFINED) { floor_fail(PROBE, "no sRGB surface format", 0); return 0; }
    return 1;
}

static int create_swapchain(Target* target, unsigned width, unsigned height) {
    VkSurfaceCapabilitiesKHR caps;
    VkSwapchainCreateInfoKHR info;
    VkSemaphoreCreateInfo sem;
    uint32_t i;
    CHECK(vkGetPhysicalDeviceSurfaceCapabilitiesKHR(physical, target->surface, &caps), "vkGetPhysicalDeviceSurfaceCapabilitiesKHR");
    alpha_supported = caps.supportedCompositeAlpha;
    if (want_premul) {
        if (!(caps.supportedCompositeAlpha & VK_COMPOSITE_ALPHA_PRE_MULTIPLIED_BIT_KHR)) { floor_fail(PROBE, "PRE_MULTIPLIED unsupported", (long)caps.supportedCompositeAlpha); return 0; }
        alpha_mode = VK_COMPOSITE_ALPHA_PRE_MULTIPLIED_BIT_KHR;
    }
    target->extent.width = caps.currentExtent.width != UINT32_MAX ? caps.currentExtent.width : width;
    target->extent.height = caps.currentExtent.height != UINT32_MAX ? caps.currentExtent.height : height;
    memset(&info, 0, sizeof(info));
    info.sType = VK_STRUCTURE_TYPE_SWAPCHAIN_CREATE_INFO_KHR;
    info.surface = target->surface;
    info.minImageCount = caps.minImageCount > 2 ? caps.minImageCount : 2; /* dx probe parity: 2 buffers */
    info.imageFormat = format;
    info.imageColorSpace = VK_COLOR_SPACE_SRGB_NONLINEAR_KHR;
    info.imageExtent = target->extent;
    info.imageArrayLayers = 1;
    info.imageUsage = VK_IMAGE_USAGE_COLOR_ATTACHMENT_BIT;
    info.imageSharingMode = VK_SHARING_MODE_EXCLUSIVE;
    info.preTransform = VK_SURFACE_TRANSFORM_IDENTITY_BIT_KHR;
    info.compositeAlpha = alpha_mode;
    info.presentMode = VK_PRESENT_MODE_FIFO_KHR;
    info.clipped = VK_TRUE;
    CHECK(vkCreateSwapchainKHR(device, &info, NULL, &target->swapchain), "vkCreateSwapchainKHR");
    target->image_count = MAX_IMAGES;
    CHECK(vkGetSwapchainImagesKHR(device, target->swapchain, &target->image_count, target->images), "vkGetSwapchainImagesKHR");
    memset(&sem, 0, sizeof(sem));
    sem.sType = VK_STRUCTURE_TYPE_SEMAPHORE_CREATE_INFO;
    CHECK(vkCreateSemaphore(device, &sem, NULL, &target->acquired), "vkCreateSemaphore");
    for (i = 0; i < target->image_count; ++i) {
        VkImageViewCreateInfo view;
        memset(&view, 0, sizeof(view));
        view.sType = VK_STRUCTURE_TYPE_IMAGE_VIEW_CREATE_INFO;
        view.image = target->images[i];
        view.viewType = VK_IMAGE_VIEW_TYPE_2D;
        view.format = format;
        view.subresourceRange.aspectMask = VK_IMAGE_ASPECT_COLOR_BIT;
        view.subresourceRange.levelCount = 1; view.subresourceRange.layerCount = 1;
        CHECK(vkCreateImageView(device, &view, NULL, &target->views[i]), "vkCreateImageView");
        CHECK(vkCreateSemaphore(device, &sem, NULL, &target->rendered[i]), "vkCreateSemaphore");
    }
    return 1;
}

static int create_modules(void) {
    VkShaderModuleCreateInfo info;
    memset(&info, 0, sizeof(info));
    info.sType = VK_STRUCTURE_TYPE_SHADER_MODULE_CREATE_INFO;
    info.codeSize = sizeof(floor_quad_vs_spv); info.pCode = floor_quad_vs_spv;
    CHECK(vkCreateShaderModule(device, &info, NULL, &vs), "vkCreateShaderModule vs");
    info.codeSize = sizeof(floor_quad_ps_spv); info.pCode = floor_quad_ps_spv;
    CHECK(vkCreateShaderModule(device, &info, NULL, &ps), "vkCreateShaderModule ps");
    return 1;
}

static int create_pipeline(void) {
    VkPipelineLayoutCreateInfo layout_info;
    VkPipelineShaderStageCreateInfo stages[2];
    VkPipelineVertexInputStateCreateInfo vertex;
    VkPipelineInputAssemblyStateCreateInfo assembly;
    VkPipelineViewportStateCreateInfo viewport;
    VkPipelineRasterizationStateCreateInfo raster;
    VkPipelineMultisampleStateCreateInfo multisample;
    VkPipelineColorBlendAttachmentState attachment;
    VkPipelineColorBlendStateCreateInfo blend;
    VkDynamicState dynamic_states[2] = { VK_DYNAMIC_STATE_VIEWPORT, VK_DYNAMIC_STATE_SCISSOR };
    VkPipelineDynamicStateCreateInfo dynamic;
    VkPipelineRenderingCreateInfo rendering;
    VkGraphicsPipelineCreateInfo info;
    memset(&layout_info, 0, sizeof(layout_info));
    layout_info.sType = VK_STRUCTURE_TYPE_PIPELINE_LAYOUT_CREATE_INFO;
    CHECK(vkCreatePipelineLayout(device, &layout_info, NULL, &layout), "vkCreatePipelineLayout");
    memset(stages, 0, sizeof(stages));
    stages[0].sType = stages[1].sType = VK_STRUCTURE_TYPE_PIPELINE_SHADER_STAGE_CREATE_INFO;
    stages[0].stage = VK_SHADER_STAGE_VERTEX_BIT; stages[0].module = vs; stages[0].pName = "main";
    stages[1].stage = VK_SHADER_STAGE_FRAGMENT_BIT; stages[1].module = ps; stages[1].pName = "main";
    memset(&vertex, 0, sizeof(vertex)); vertex.sType = VK_STRUCTURE_TYPE_PIPELINE_VERTEX_INPUT_STATE_CREATE_INFO;
    memset(&assembly, 0, sizeof(assembly)); assembly.sType = VK_STRUCTURE_TYPE_PIPELINE_INPUT_ASSEMBLY_STATE_CREATE_INFO;
    assembly.topology = VK_PRIMITIVE_TOPOLOGY_TRIANGLE_STRIP;
    memset(&viewport, 0, sizeof(viewport)); viewport.sType = VK_STRUCTURE_TYPE_PIPELINE_VIEWPORT_STATE_CREATE_INFO;
    viewport.viewportCount = 1; viewport.scissorCount = 1;
    memset(&raster, 0, sizeof(raster)); raster.sType = VK_STRUCTURE_TYPE_PIPELINE_RASTERIZATION_STATE_CREATE_INFO;
    raster.polygonMode = VK_POLYGON_MODE_FILL; raster.cullMode = VK_CULL_MODE_NONE; raster.lineWidth = 1.0f;
    memset(&multisample, 0, sizeof(multisample)); multisample.sType = VK_STRUCTURE_TYPE_PIPELINE_MULTISAMPLE_STATE_CREATE_INFO;
    multisample.rasterizationSamples = VK_SAMPLE_COUNT_1_BIT;
    memset(&attachment, 0, sizeof(attachment));
    attachment.colorWriteMask = VK_COLOR_COMPONENT_R_BIT | VK_COLOR_COMPONENT_G_BIT | VK_COLOR_COMPONENT_B_BIT | VK_COLOR_COMPONENT_A_BIT;
    memset(&blend, 0, sizeof(blend)); blend.sType = VK_STRUCTURE_TYPE_PIPELINE_COLOR_BLEND_STATE_CREATE_INFO;
    blend.attachmentCount = 1; blend.pAttachments = &attachment;
    memset(&dynamic, 0, sizeof(dynamic)); dynamic.sType = VK_STRUCTURE_TYPE_PIPELINE_DYNAMIC_STATE_CREATE_INFO;
    dynamic.dynamicStateCount = 2; dynamic.pDynamicStates = dynamic_states;
    memset(&rendering, 0, sizeof(rendering)); rendering.sType = VK_STRUCTURE_TYPE_PIPELINE_RENDERING_CREATE_INFO;
    rendering.colorAttachmentCount = 1; rendering.pColorAttachmentFormats = &format;
    memset(&info, 0, sizeof(info)); info.sType = VK_STRUCTURE_TYPE_GRAPHICS_PIPELINE_CREATE_INFO;
    info.pNext = &rendering;
    info.stageCount = 2; info.pStages = stages;
    info.pVertexInputState = &vertex; info.pInputAssemblyState = &assembly; info.pViewportState = &viewport;
    info.pRasterizationState = &raster; info.pMultisampleState = &multisample; info.pColorBlendState = &blend;
    info.pDynamicState = &dynamic; info.layout = layout;
    CHECK(vkCreateGraphicsPipelines(device, VK_NULL_HANDLE, 1, &info, NULL, &pipeline), "vkCreateGraphicsPipelines");
    return 1;
}

static void image_barrier(VkImage image, VkImageLayout from, VkImageLayout to, VkPipelineStageFlags2 src_stage,
                          VkAccessFlags2 src_access, VkPipelineStageFlags2 dst_stage, VkAccessFlags2 dst_access) {
    VkImageMemoryBarrier2 barrier;
    VkDependencyInfo dependency;
    memset(&barrier, 0, sizeof(barrier)); memset(&dependency, 0, sizeof(dependency));
    barrier.sType = VK_STRUCTURE_TYPE_IMAGE_MEMORY_BARRIER_2;
    barrier.srcStageMask = src_stage; barrier.srcAccessMask = src_access;
    barrier.dstStageMask = dst_stage; barrier.dstAccessMask = dst_access;
    barrier.oldLayout = from; barrier.newLayout = to;
    barrier.srcQueueFamilyIndex = barrier.dstQueueFamilyIndex = VK_QUEUE_FAMILY_IGNORED;
    barrier.image = image;
    barrier.subresourceRange.aspectMask = VK_IMAGE_ASPECT_COLOR_BIT;
    barrier.subresourceRange.levelCount = 1; barrier.subresourceRange.layerCount = 1;
    dependency.sType = VK_STRUCTURE_TYPE_DEPENDENCY_INFO;
    dependency.imageMemoryBarrierCount = 1; dependency.pImageMemoryBarriers = &barrier;
    vkCmdPipelineBarrier2(cmd, &dependency);
}

static int draw_and_present(unsigned index, int* acquire_result, int* present_result) {
    Target* target = &targets[index];
    uint32_t image = 0;
    VkCommandBufferBeginInfo begin;
    VkRenderingAttachmentInfo color;
    VkRenderingInfo rendering;
    VkViewport vp;
    VkRect2D scissor;
    VkSemaphoreSubmitInfo wait, signal;
    VkCommandBufferSubmitInfo command;
    VkSubmitInfo2 submit;
    VkPresentInfoKHR present;
    VkResult r;
    if (index) { CHECK(vkWaitForFences(device, 1, &fence, VK_TRUE, UINT64_MAX), "vkWaitForFences"); CHECK(vkResetFences(device, 1, &fence), "vkResetFences"); }
    r = vkAcquireNextImageKHR(device, target->swapchain, UINT64_MAX, target->acquired, VK_NULL_HANDLE, &image);
    *acquire_result = (int)r; *present_result = 0;
    if (r != VK_SUCCESS && r != VK_SUBOPTIMAL_KHR) { floor_fail(PROBE, "vkAcquireNextImageKHR", (long)r); return 0; }
    CHECK(vkResetCommandBuffer(cmd, 0), "vkResetCommandBuffer");
    memset(&begin, 0, sizeof(begin)); begin.sType = VK_STRUCTURE_TYPE_COMMAND_BUFFER_BEGIN_INFO;
    begin.flags = VK_COMMAND_BUFFER_USAGE_ONE_TIME_SUBMIT_BIT;
    CHECK(vkBeginCommandBuffer(cmd, &begin), "vkBeginCommandBuffer");
    image_barrier(target->images[image], VK_IMAGE_LAYOUT_UNDEFINED, VK_IMAGE_LAYOUT_COLOR_ATTACHMENT_OPTIMAL,
                  VK_PIPELINE_STAGE_2_COLOR_ATTACHMENT_OUTPUT_BIT, 0,
                  VK_PIPELINE_STAGE_2_COLOR_ATTACHMENT_OUTPUT_BIT, VK_ACCESS_2_COLOR_ATTACHMENT_WRITE_BIT);
    memset(&color, 0, sizeof(color)); color.sType = VK_STRUCTURE_TYPE_RENDERING_ATTACHMENT_INFO;
    color.imageView = target->views[image]; color.imageLayout = VK_IMAGE_LAYOUT_COLOR_ATTACHMENT_OPTIMAL;
    color.loadOp = VK_ATTACHMENT_LOAD_OP_CLEAR; color.storeOp = VK_ATTACHMENT_STORE_OP_STORE;
    color.clearValue.color.float32[0] = 0.05f; color.clearValue.color.float32[1] = 0.05f;
    color.clearValue.color.float32[2] = 0.08f; color.clearValue.color.float32[3] = 1.0f;
    memset(&rendering, 0, sizeof(rendering)); rendering.sType = VK_STRUCTURE_TYPE_RENDERING_INFO;
    rendering.renderArea.extent = target->extent; rendering.layerCount = 1;
    rendering.colorAttachmentCount = 1; rendering.pColorAttachments = &color;
    vkCmdBeginRendering(cmd, &rendering);
    vkCmdBindPipeline(cmd, VK_PIPELINE_BIND_POINT_GRAPHICS, pipeline);
    vp.x = 0; vp.y = 0; vp.width = (float)target->extent.width; vp.height = (float)target->extent.height; vp.minDepth = 0; vp.maxDepth = 1;
    scissor.offset.x = 0; scissor.offset.y = 0; scissor.extent = target->extent;
    vkCmdSetViewport(cmd, 0, 1, &vp);
    vkCmdSetScissor(cmd, 0, 1, &scissor);
    vkCmdDraw(cmd, 4, 1, 0, 0);
    vkCmdEndRendering(cmd);
    image_barrier(target->images[image], VK_IMAGE_LAYOUT_COLOR_ATTACHMENT_OPTIMAL, VK_IMAGE_LAYOUT_PRESENT_SRC_KHR,
                  VK_PIPELINE_STAGE_2_COLOR_ATTACHMENT_OUTPUT_BIT, VK_ACCESS_2_COLOR_ATTACHMENT_WRITE_BIT,
                  VK_PIPELINE_STAGE_2_NONE, 0);
    CHECK(vkEndCommandBuffer(cmd), "vkEndCommandBuffer");
    memset(&wait, 0, sizeof(wait)); memset(&signal, 0, sizeof(signal)); memset(&command, 0, sizeof(command)); memset(&submit, 0, sizeof(submit));
    wait.sType = signal.sType = VK_STRUCTURE_TYPE_SEMAPHORE_SUBMIT_INFO;
    wait.semaphore = target->acquired; wait.stageMask = VK_PIPELINE_STAGE_2_COLOR_ATTACHMENT_OUTPUT_BIT;
    signal.semaphore = target->rendered[image]; signal.stageMask = VK_PIPELINE_STAGE_2_COLOR_ATTACHMENT_OUTPUT_BIT;
    command.sType = VK_STRUCTURE_TYPE_COMMAND_BUFFER_SUBMIT_INFO; command.commandBuffer = cmd;
    submit.sType = VK_STRUCTURE_TYPE_SUBMIT_INFO_2;
    submit.waitSemaphoreInfoCount = 1; submit.pWaitSemaphoreInfos = &wait;
    submit.commandBufferInfoCount = 1; submit.pCommandBufferInfos = &command;
    submit.signalSemaphoreInfoCount = 1; submit.pSignalSemaphoreInfos = &signal;
    CHECK(vkQueueSubmit2(queue, 1, &submit, fence), "vkQueueSubmit2");
    if (!floor_stage("first_submitted", index + 1)) return 0;
    memset(&present, 0, sizeof(present)); present.sType = VK_STRUCTURE_TYPE_PRESENT_INFO_KHR;
    present.waitSemaphoreCount = 1; present.pWaitSemaphores = &target->rendered[image];
    present.swapchainCount = 1; present.pSwapchains = &target->swapchain; present.pImageIndices = &image;
    r = vkQueuePresentKHR(queue, &present);
    *present_result = (int)r;
    if (r != VK_SUCCESS && r != VK_SUBOPTIMAL_KHR) { floor_fail(PROBE, "vkQueuePresentKHR", (long)r); return 0; }
    if (!floor_stage("first_presented", index + 1)) return 0;
    return 1;
}

static void print_adapter(unsigned window) {
    printf("ADAPTER {\"window\":%u,\"backend\":6,\"adapter_type\":%u,\"vendor_id\":%u,\"device_id\":%u,\"context_identity\":1,"
           "\"api_version\":%u,\"driver_version\":%u,\"gpu_memory_matches\":%u,\"gpu_match_luids\":%s,"
           "\"composite_alpha_supported\":%u,\"composite_alpha_used\":%u,\"validation\":%s}\n",
           window, (unsigned)props.deviceType, props.vendorID, props.deviceID, props.apiVersion, props.driverVersion,
           gpu_matches, gpu_match_luids, alpha_supported, (unsigned)alpha_mode, validate ? "true" : "false");
    fflush(stdout);
}

static void release_all(unsigned windows) {
    unsigned i, j;
    if (device) (void)vkDeviceWaitIdle(device);
    for (i = 0; i < windows; ++i) {
        Target* t = &targets[i];
        if (device) {
            for (j = 0; j < t->image_count; ++j) {
                if (t->views[j]) vkDestroyImageView(device, t->views[j], NULL);
                if (t->rendered[j]) vkDestroySemaphore(device, t->rendered[j], NULL);
            }
            if (t->acquired) vkDestroySemaphore(device, t->acquired, NULL);
            if (t->swapchain) vkDestroySwapchainKHR(device, t->swapchain, NULL);
        }
        if (t->surface) vkDestroySurfaceKHR(instance, t->surface, NULL);
        if (t->window) DestroyWindow(t->window);
    }
    if (device) {
        if (pipeline) vkDestroyPipeline(device, pipeline, NULL);
        if (layout) vkDestroyPipelineLayout(device, layout, NULL);
        if (vs) vkDestroyShaderModule(device, vs, NULL);
        if (ps) vkDestroyShaderModule(device, ps, NULL);
        if (fence) vkDestroyFence(device, fence, NULL);
        if (pool) vkDestroyCommandPool(device, pool, NULL);
        vkDestroyDevice(device, NULL);
    }
    if (instance) vkDestroyInstance(instance, NULL);
}

static int run(const FloorArgs* args) {
    unsigned i, presents = 0;
    for (i = 0; i < args->windows; ++i) {
        RECT client;
        targets[i].window = floor_open_window(args->width, args->height);
        if (!targets[i].window) { floor_fail(PROBE, "CreateWindowEx", (long)GetLastError()); return 0; }
        if (!floor_stage("native_window_created", i + 1)) return 0;
        GetClientRect(targets[i].window, &client);
        if ((unsigned)client.right != args->width || (unsigned)client.bottom != args->height) { floor_fail(PROBE, "client size mismatch", 0); return 0; }
        if (i == 0 && (!create_instance() || !floor_stage("instance_created", 1))) return 0;
        if (!create_surface(&targets[i]) || !floor_stage("surface_created", i + 1)) return 0;
        if (i == 0) {
            if (!select_physical(targets[0].surface) || !floor_stage("adapter_selected", 1)) return 0;
            if (!create_device() || !floor_stage("device_created", 1)) return 0;
            if (!choose_format(targets[0].surface)) return 0;
        }
        if (!create_swapchain(&targets[i], args->width, args->height) || !floor_stage("surface_configured", i + 1)) return 0;
        if (i == 0) {
            if (!create_modules() || !floor_stage("shader_module_created", 1)) return 0;
            if (!create_pipeline() || !floor_stage("pipeline_created", 1)) return 0;
        }
        print_adapter(i + 1);
    }
    for (i = 0; i < args->windows; ++i) {
        int acquire_result = 0, present_result = 0;
        if (!draw_and_present(i, &acquire_result, &present_result)) return 0;
        ++presents;
        printf("FLOOR_PRESENT {\"window\":%u,\"acquire_result\":%d,\"present_result\":%d,\"occluded\":false}\n",
               i + 1, acquire_result, present_result);
        fflush(stdout);
    }
    if (args->idle_seconds) {
        if (!floor_idle(args->idle_seconds, args->windows)) { floor_fail(PROBE, "idle wait", (long)GetLastError()); return 0; }
        if (!floor_stage("settled_idle", 0)) return 0;
    }
    floor_result(PROBE, args, presents, 0);
    return 1;
}

int main(int argc, char** argv) {
    FloorArgs args;
    int ok;
    floor_clock_init();
    if (!floor_stage("main_entered", 0)) return 2;
    if (!floor_parse_args(argc, argv, &args)) {
        fprintf(stderr, "usage: vk-floor-probe [--windows 1..16] [--size WxH<=8192] (--exit-after-first-present | --idle-seconds 1..120)\n");
        return 64;
    }
    validate = env_flag("PTAH_VK_VALIDATE", "1");
    want_premul = env_flag("PTAH_VK_ALPHA", "premul");
    SetProcessDpiAwarenessContext(DPI_AWARENESS_CONTEXT_PER_MONITOR_AWARE_V2);
    ok = run(&args);
    release_all(args.windows);
    if (!floor_stage("renderer_released", 0)) return 2;
    floor_gpu_release();
    return ok ? 0 : 1;
}

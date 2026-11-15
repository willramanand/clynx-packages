// Feasibility probe (c): pure C3 -> vulkan-1 (loader import lib), no C shim. Declarations come from
// generated/vulkan.c3 (tools/bindings/vulkan.py). Exit 0 = 1.3 instance + device with dynamicRendering,
// synchronization2, timelineSemaphore + host timeline signal/wait OK.
module rhift_probe::vulkan_min;
import std::io;
import rhift_probe::vulkan;

const uint API_1_3 = (1u << 22) | (3u << 12);
const uint MAX_DEVICES = 16;
const uint MAX_QUEUE_FAMILIES = 32;
const ulong WAIT_TIMEOUT_NS = 2_000_000_000;

fn bool failed(String what, vulkan::VkResult result)
{
    if (result == vulkan::VK_SUCCESS) return false;
    io::eprintfn("vulkan_min: %s failed VkResult=%d", what, result);
    return true;
}

fn uint version_major(uint v) => (v >> 22) & 0x7F;  // VK_API_VERSION_MAJOR (variant in bits 29-31)
fn uint version_minor(uint v) => (v >> 12) & 0x3FF;

struct Candidate
{
    vulkan::VkPhysicalDevice device;
    vulkan::VkPhysicalDeviceProperties props;
    uint queue_family;
}

fn bool suitable(vulkan::VkPhysicalDevice device, Candidate* out)
{
    out.device = device;
    vulkan::vkGetPhysicalDeviceProperties(device, &out.props);
    ZString name = (ZString)&out.props.deviceName[0];
    if (out.props.apiVersion < API_1_3)
    {
        io::printfn("vulkan_min:   skip %s (api %d.%d < 1.3)", name, version_major(out.props.apiVersion),
            version_minor(out.props.apiVersion));
        return false;
    }
    vulkan::VkPhysicalDeviceVulkan13Features f13 = { .sType = vulkan::VK_STRUCTURE_TYPE_PHYSICAL_DEVICE_VULKAN_1_3_FEATURES };
    vulkan::VkPhysicalDeviceVulkan12Features f12 = { .sType = vulkan::VK_STRUCTURE_TYPE_PHYSICAL_DEVICE_VULKAN_1_2_FEATURES, .pNext = &f13 };
    vulkan::VkPhysicalDeviceFeatures2 f2 = { .sType = vulkan::VK_STRUCTURE_TYPE_PHYSICAL_DEVICE_FEATURES_2, .pNext = &f12 };
    vulkan::vkGetPhysicalDeviceFeatures2(device, &f2);
    if (!f13.dynamicRendering || !f13.synchronization2 || !f12.timelineSemaphore)
    {
        io::printfn("vulkan_min:   skip %s (dynamicRendering=%d synchronization2=%d timelineSemaphore=%d)", name,
            f13.dynamicRendering, f13.synchronization2, f12.timelineSemaphore);
        return false;
    }
    uint count = MAX_QUEUE_FAMILIES;
    vulkan::VkQueueFamilyProperties[MAX_QUEUE_FAMILIES] families;
    vulkan::vkGetPhysicalDeviceQueueFamilyProperties(device, &count, &families[0]);
    for (uint i = 0; i < count && i < MAX_QUEUE_FAMILIES; i++)
    {
        if (families[i].queueFlags & vulkan::VK_QUEUE_GRAPHICS_BIT && families[i].queueCount > 0)
        {
            out.queue_family = i;
            return true;
        }
    }
    io::printfn("vulkan_min:   skip %s (no graphics queue)", name);
    return false;
}

fn int run()
{
    uint loader_version;
    if (failed("vkEnumerateInstanceVersion", vulkan::vkEnumerateInstanceVersion(&loader_version))) return 1;
    if (loader_version < API_1_3) { io::eprintfn("vulkan_min: loader %d.%d < 1.3", version_major(loader_version), version_minor(loader_version)); return 1; }

    vulkan::VkApplicationInfo app = {
        .sType = vulkan::VK_STRUCTURE_TYPE_APPLICATION_INFO,
        .pApplicationName = "rhift-feasibility",
        .pEngineName = "rhift",
        .apiVersion = API_1_3,
    };
    vulkan::VkInstanceCreateInfo instance_info = { .sType = vulkan::VK_STRUCTURE_TYPE_INSTANCE_CREATE_INFO, .pApplicationInfo = &app };
    vulkan::VkInstance instance;
    if (failed("vkCreateInstance(1.3)", vulkan::vkCreateInstance(&instance_info, null, &instance))) return 1;
    defer vulkan::vkDestroyInstance(instance, null);

    uint count = MAX_DEVICES;
    vulkan::VkPhysicalDevice[MAX_DEVICES] devices;
    vulkan::VkResult listed = vulkan::vkEnumeratePhysicalDevices(instance, &count, &devices[0]);
    if (listed != vulkan::VK_SUCCESS && listed != vulkan::VK_INCOMPLETE) { failed("vkEnumeratePhysicalDevices", listed); return 1; }
    io::printfn("vulkan_min: %d physical device(s)", count);
    Candidate pick;
    bool found;
    for (uint i = 0; i < count && !found; i++) found = suitable(devices[i], &pick);
    if (!found) { io::eprintn("vulkan_min: no device with Vulkan 1.3 + dynamicRendering + synchronization2 + timelineSemaphore"); return 1; }

    float priority = 1.0f;
    vulkan::VkDeviceQueueCreateInfo queue_info = {
        .sType = vulkan::VK_STRUCTURE_TYPE_DEVICE_QUEUE_CREATE_INFO,
        .queueFamilyIndex = pick.queue_family,
        .queueCount = 1,
        .pQueuePriorities = &priority,
    };
    vulkan::VkPhysicalDeviceVulkan13Features f13 = {
        .sType = vulkan::VK_STRUCTURE_TYPE_PHYSICAL_DEVICE_VULKAN_1_3_FEATURES, .dynamicRendering = 1, .synchronization2 = 1 };
    vulkan::VkPhysicalDeviceVulkan12Features f12 = {
        .sType = vulkan::VK_STRUCTURE_TYPE_PHYSICAL_DEVICE_VULKAN_1_2_FEATURES, .pNext = &f13, .timelineSemaphore = 1 };
    vulkan::VkPhysicalDeviceFeatures2 f2 = { .sType = vulkan::VK_STRUCTURE_TYPE_PHYSICAL_DEVICE_FEATURES_2, .pNext = &f12 };
    vulkan::VkDeviceCreateInfo device_info = {
        .sType = vulkan::VK_STRUCTURE_TYPE_DEVICE_CREATE_INFO,
        .pNext = &f2,
        .queueCreateInfoCount = 1,
        .pQueueCreateInfos = &queue_info,
    };
    vulkan::VkDevice device;
    if (failed("vkCreateDevice", vulkan::vkCreateDevice(pick.device, &device_info, null, &device))) return 1;
    defer vulkan::vkDestroyDevice(device, null);

    vulkan::VkSemaphoreTypeCreateInfo type_info = {
        .sType = vulkan::VK_STRUCTURE_TYPE_SEMAPHORE_TYPE_CREATE_INFO,
        .semaphoreType = vulkan::VK_SEMAPHORE_TYPE_TIMELINE,
        .initialValue = 0,
    };
    vulkan::VkSemaphoreCreateInfo semaphore_info = { .sType = vulkan::VK_STRUCTURE_TYPE_SEMAPHORE_CREATE_INFO, .pNext = &type_info };
    vulkan::VkSemaphore timeline;
    if (failed("vkCreateSemaphore(timeline)", vulkan::vkCreateSemaphore(device, &semaphore_info, null, &timeline))) return 1;
    defer vulkan::vkDestroySemaphore(device, timeline, null);

    vulkan::VkSemaphoreSignalInfo signal = { .sType = vulkan::VK_STRUCTURE_TYPE_SEMAPHORE_SIGNAL_INFO, .semaphore = timeline, .value = 1 };
    if (failed("vkSignalSemaphore", vulkan::vkSignalSemaphore(device, &signal))) return 1;
    ulong wait_value = 1;
    vulkan::VkSemaphoreWaitInfo wait = {
        .sType = vulkan::VK_STRUCTURE_TYPE_SEMAPHORE_WAIT_INFO,
        .semaphoreCount = 1,
        .pSemaphores = &timeline,
        .pValues = &wait_value,
    };
    if (failed("vkWaitSemaphores", vulkan::vkWaitSemaphores(device, &wait, WAIT_TIMEOUT_NS))) return 1;
    ulong value;
    if (failed("vkGetSemaphoreCounterValue", vulkan::vkGetSemaphoreCounterValue(device, timeline, &value))) return 1;
    if (value != 1) { io::eprintfn("vulkan_min: timeline value %d != 1", value); return 1; }
    io::printfn("vulkan_min: device '%s' (api %d.%d, type %d), queue family %d, timeline signal+wait ok",
        (ZString)&pick.props.deviceName[0], version_major(pick.props.apiVersion), version_minor(pick.props.apiVersion),
        pick.props.deviceType, pick.queue_family);
    return 0;
}

fn int main() => run();

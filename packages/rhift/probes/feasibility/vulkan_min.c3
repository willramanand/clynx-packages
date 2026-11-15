// Feasibility probe (c), rebuilt in 0.2b on the no-stdlib PAL: pure C3 -> Vulkan loader, no C shim, no C3
// stdlib. Declarations come from generated/vulkan.c3 (tools/bindings/vulkan.py). vulkan-1.dll is loaded through
// pal::lib_open and every command is resolved via vkGetInstanceProcAddr / vkGetDeviceProcAddr (no import lib →
// exe imports KERNEL32 only; a D3D12-only host never needs a Vulkan loader). Exit 0 = 1.3 instance + device with
// dynamicRendering, synchronization2, timelineSemaphore + host timeline signal/wait OK.
module rhift_probe::vulkan_min;
import rhift::pal, rhift::core::text, rhift_probe::vulkan;

const uint API_1_3 = (1u << 22) | (3u << 12);
const uint MAX_DEVICES = 16;
const uint MAX_QUEUE_FAMILIES = 32;
const ulong WAIT_TIMEOUT_NS = 2_000_000_000;

// Loader entry points: hand alias here (probe only; the 0.4 generator emits PFN types). Every other pointer type
// comes from the generated externs via $Typeof, which never references the extern (no link dependency).
alias PfnGetInstanceProcAddr = fn void*(vulkan::VkInstance instance, char* name);
alias PfnGetDeviceProcAddr = fn void*(vulkan::VkDevice device, char* name);

struct Vk
{
    $Typeof(&vulkan::vkEnumerateInstanceVersion) enumerate_instance_version;
    $Typeof(&vulkan::vkCreateInstance) create_instance;
    $Typeof(&vulkan::vkDestroyInstance) destroy_instance;
    $Typeof(&vulkan::vkEnumeratePhysicalDevices) enumerate_physical_devices;
    $Typeof(&vulkan::vkGetPhysicalDeviceProperties) get_physical_device_properties;
    $Typeof(&vulkan::vkGetPhysicalDeviceQueueFamilyProperties) get_physical_device_queue_family_properties;
    $Typeof(&vulkan::vkGetPhysicalDeviceFeatures2) get_physical_device_features2;
    $Typeof(&vulkan::vkCreateDevice) create_device;
    $Typeof(&vulkan::vkDestroyDevice) destroy_device;
    $Typeof(&vulkan::vkCreateSemaphore) create_semaphore;
    $Typeof(&vulkan::vkDestroySemaphore) destroy_semaphore;
    $Typeof(&vulkan::vkSignalSemaphore) signal_semaphore;
    $Typeof(&vulkan::vkWaitSemaphores) wait_semaphores;
    $Typeof(&vulkan::vkGetSemaphoreCounterValue) get_semaphore_counter_value;
}

Vk vk;

fn char[] cstr(char* s)
{
    usz n;
    while (s[n]) n++;
    return s[:n];
}

fn void say(char[] a, char[] b = "", long n = -1, char[] c = "")
{
    TextBuf t;
    t.put("vulkan_min: ");
    t.put(a);
    t.put(b);
    if (n >= 0) t.put_int(n);
    t.put(c);
    t.put("\n");
    pal::stderr_write(t.view());
}

macro bool @load(#field, void* fp, char* name)
{
    #field = ($Typeof(#field))fp;
    if (#field) return true;
    say("missing command ", cstr(name));
    return false;
}

fn bool failed(char[] what, vulkan::VkResult result)
{
    if (result == vulkan::VK_SUCCESS) return false;
    TextBuf t;
    t.put("vulkan_min: ");
    t.put(what);
    t.put(" failed VkResult=");
    t.put_int(result);
    t.put("\n");
    pal::stderr_write(t.view());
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

fn char[] device_name(vulkan::VkPhysicalDeviceProperties* props)
{
    usz n;
    while (n < props.deviceName.len && props.deviceName[n]) n++;
    return ((char*)&props.deviceName[0])[:n];
}

fn bool suitable(vulkan::VkPhysicalDevice device, Candidate* out)
{
    out.device = device;
    vk.get_physical_device_properties(device, &out.props);
    char[] name = device_name(&out.props);
    if (out.props.apiVersion < API_1_3)
    {
        say("  skip ", name, version_minor(out.props.apiVersion), " (api 1.minor < 1.3)");
        return false;
    }
    vulkan::VkPhysicalDeviceVulkan13Features f13 = { .sType = vulkan::VK_STRUCTURE_TYPE_PHYSICAL_DEVICE_VULKAN_1_3_FEATURES };
    vulkan::VkPhysicalDeviceVulkan12Features f12 = { .sType = vulkan::VK_STRUCTURE_TYPE_PHYSICAL_DEVICE_VULKAN_1_2_FEATURES, .pNext = &f13 };
    vulkan::VkPhysicalDeviceFeatures2 f2 = { .sType = vulkan::VK_STRUCTURE_TYPE_PHYSICAL_DEVICE_FEATURES_2, .pNext = &f12 };
    vk.get_physical_device_features2(device, &f2);
    if (!f13.dynamicRendering || !f13.synchronization2 || !f12.timelineSemaphore)
    {
        say("  skip ", name, -1, " (missing dynamicRendering / synchronization2 / timelineSemaphore)");
        return false;
    }
    uint count = MAX_QUEUE_FAMILIES;
    vulkan::VkQueueFamilyProperties[MAX_QUEUE_FAMILIES] families;
    vk.get_physical_device_queue_family_properties(device, &count, &families[0]);
    for (uint i = 0; i < count && i < MAX_QUEUE_FAMILIES; i++)
    {
        if (families[i].queueFlags & vulkan::VK_QUEUE_GRAPHICS_BIT && families[i].queueCount > 0)
        {
            out.queue_family = i;
            return true;
        }
    }
    say("  skip ", name, -1, " (no graphics queue)");
    return false;
}

fn int run()
{
    pal::Library loader = pal::lib_open("vulkan-1.dll") ?? (pal::Library)null;
    if (!loader) { say("lib_open(vulkan-1.dll) failed"); return 1; }
    defer pal::lib_close(loader);
    PfnGetInstanceProcAddr gipa = (PfnGetInstanceProcAddr)pal::lib_symbol(loader, "vkGetInstanceProcAddr");
    if (!gipa) { say("vkGetInstanceProcAddr not exported"); return 1; }
    if (!@load(vk.enumerate_instance_version, gipa((vulkan::VkInstance)null, "vkEnumerateInstanceVersion"), "vkEnumerateInstanceVersion")) return 1;
    if (!@load(vk.create_instance, gipa((vulkan::VkInstance)null, "vkCreateInstance"), "vkCreateInstance")) return 1;

    uint loader_version;
    if (failed("vkEnumerateInstanceVersion", vk.enumerate_instance_version(&loader_version))) return 1;
    if (loader_version < API_1_3) { say("loader < 1.3, minor ", "", version_minor(loader_version)); return 1; }

    vulkan::VkApplicationInfo app = {
        .sType = vulkan::VK_STRUCTURE_TYPE_APPLICATION_INFO,
        .pApplicationName = "rhift-feasibility",
        .pEngineName = "rhift",
        .apiVersion = API_1_3,
    };
    vulkan::VkInstanceCreateInfo instance_info = { .sType = vulkan::VK_STRUCTURE_TYPE_INSTANCE_CREATE_INFO, .pApplicationInfo = &app };
    vulkan::VkInstance instance;
    if (failed("vkCreateInstance(1.3)", vk.create_instance(&instance_info, null, &instance))) return 1;
    if (!@load(vk.destroy_instance, gipa(instance, "vkDestroyInstance"), "vkDestroyInstance")) return 1;
    defer vk.destroy_instance(instance, null);
    if (!@load(vk.enumerate_physical_devices, gipa(instance, "vkEnumeratePhysicalDevices"), "vkEnumeratePhysicalDevices")) return 1;
    if (!@load(vk.get_physical_device_properties, gipa(instance, "vkGetPhysicalDeviceProperties"), "vkGetPhysicalDeviceProperties")) return 1;
    if (!@load(vk.get_physical_device_queue_family_properties, gipa(instance, "vkGetPhysicalDeviceQueueFamilyProperties"), "vkGetPhysicalDeviceQueueFamilyProperties")) return 1;
    if (!@load(vk.get_physical_device_features2, gipa(instance, "vkGetPhysicalDeviceFeatures2"), "vkGetPhysicalDeviceFeatures2")) return 1;
    if (!@load(vk.create_device, gipa(instance, "vkCreateDevice"), "vkCreateDevice")) return 1;
    PfnGetDeviceProcAddr gdpa = (PfnGetDeviceProcAddr)gipa(instance, "vkGetDeviceProcAddr");
    if (!gdpa) { say("missing command vkGetDeviceProcAddr"); return 1; }

    uint count = MAX_DEVICES;
    vulkan::VkPhysicalDevice[MAX_DEVICES] devices;
    vulkan::VkResult listed = vk.enumerate_physical_devices(instance, &count, &devices[0]);
    if (listed != vulkan::VK_SUCCESS && listed != vulkan::VK_INCOMPLETE) { failed("vkEnumeratePhysicalDevices", listed); return 1; }
    say("physical device(s): ", "", count);
    Candidate pick;
    bool found;
    for (uint i = 0; i < count && !found; i++) found = suitable(devices[i], &pick);
    if (!found) { say("no device with Vulkan 1.3 + dynamicRendering + synchronization2 + timelineSemaphore"); return 1; }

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
    if (failed("vkCreateDevice", vk.create_device(pick.device, &device_info, null, &device))) return 1;
    if (!@load(vk.destroy_device, gdpa(device, "vkDestroyDevice"), "vkDestroyDevice")) return 1;
    defer vk.destroy_device(device, null);
    if (!@load(vk.create_semaphore, gdpa(device, "vkCreateSemaphore"), "vkCreateSemaphore")) return 1;
    if (!@load(vk.destroy_semaphore, gdpa(device, "vkDestroySemaphore"), "vkDestroySemaphore")) return 1;
    if (!@load(vk.signal_semaphore, gdpa(device, "vkSignalSemaphore"), "vkSignalSemaphore")) return 1;
    if (!@load(vk.wait_semaphores, gdpa(device, "vkWaitSemaphores"), "vkWaitSemaphores")) return 1;
    if (!@load(vk.get_semaphore_counter_value, gdpa(device, "vkGetSemaphoreCounterValue"), "vkGetSemaphoreCounterValue")) return 1;

    vulkan::VkSemaphoreTypeCreateInfo type_info = {
        .sType = vulkan::VK_STRUCTURE_TYPE_SEMAPHORE_TYPE_CREATE_INFO,
        .semaphoreType = vulkan::VK_SEMAPHORE_TYPE_TIMELINE,
        .initialValue = 0,
    };
    vulkan::VkSemaphoreCreateInfo semaphore_info = { .sType = vulkan::VK_STRUCTURE_TYPE_SEMAPHORE_CREATE_INFO, .pNext = &type_info };
    vulkan::VkSemaphore timeline;
    if (failed("vkCreateSemaphore(timeline)", vk.create_semaphore(device, &semaphore_info, null, &timeline))) return 1;
    defer vk.destroy_semaphore(device, timeline, null);

    vulkan::VkSemaphoreSignalInfo signal = { .sType = vulkan::VK_STRUCTURE_TYPE_SEMAPHORE_SIGNAL_INFO, .semaphore = timeline, .value = 1 };
    if (failed("vkSignalSemaphore", vk.signal_semaphore(device, &signal))) return 1;
    ulong wait_value = 1;
    vulkan::VkSemaphoreWaitInfo wait = {
        .sType = vulkan::VK_STRUCTURE_TYPE_SEMAPHORE_WAIT_INFO,
        .semaphoreCount = 1,
        .pSemaphores = &timeline,
        .pValues = &wait_value,
    };
    if (failed("vkWaitSemaphores", vk.wait_semaphores(device, &wait, WAIT_TIMEOUT_NS))) return 1;
    ulong value;
    if (failed("vkGetSemaphoreCounterValue", vk.get_semaphore_counter_value(device, timeline, &value))) return 1;
    if (value != 1) { say("timeline value != 1: ", "", (long)value); return 1; }
    say("device '", device_name(&pick.props), -1, "'");
    say("api 1.", "", version_minor(pick.props.apiVersion), ", timeline signal+wait ok via PAL-loaded vulkan-1.dll");
    return 0;
}

fn int main_entry(int argc, char** argv) @export("main") => run();

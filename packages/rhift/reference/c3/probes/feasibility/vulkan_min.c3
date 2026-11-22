// Feasibility probe (c), rebuilt in 0.2b on the no-stdlib PAL, retargeted in 0.4 onto the production bindings:
// pure C3 -> Vulkan loader, no C shim, no C3 stdlib. Types, constants and loader tables come from
// src/backend/vulkan/gen/vulkan.c3 (tools/bindings/vulkan.py, cl-checked vs the pinned SDK). vulkan-1.dll is
// loaded through pal::lib_open and every command is resolved by the generated VkGlobalFns / VkInstanceFns /
// VkDeviceFns load() via vkGetInstanceProcAddr / vkGetDeviceProcAddr (no import lib -> exe imports KERNEL32 only;
// a D3D12-only host never needs a Vulkan loader). Exit 0 = 1.3 instance + device with dynamicRendering,
// synchronization2, timelineSemaphore + host timeline signal/wait OK.
module rhift_probe::vulkan_min;
import rhift::pal, rhift::core::text, rhift::backend::vulkan::gen;

const uint MAX_DEVICES = 16;
const uint MAX_QUEUE_FAMILIES = 32;
const ulong WAIT_TIMEOUT_NS = 2_000_000_000;

gen::VkGlobalFns vkg;
gen::VkInstanceFns vki;
gen::VkDeviceFns vkd;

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

fn bool failed(char[] what, gen::VkResult result)
{
    if (result == gen::VK_SUCCESS) return false;
    TextBuf t;
    t.put("vulkan_min: ");
    t.put(what);
    t.put(" failed VkResult=");
    t.put_int(result);
    t.put("\n");
    pal::stderr_write(t.view());
    return true;
}

fn char[] cstr(char* s)
{
    usz n;
    while (s[n]) n++;
    return s[:n];
}

fn uint version_major(uint v) => (v >> 22) & 0x7F;  // VK_API_VERSION_MAJOR (variant in bits 29-31)
fn uint version_minor(uint v) => (v >> 12) & 0x3FF;

struct Candidate
{
    gen::VkPhysicalDevice device;
    gen::VkPhysicalDeviceProperties props;
    uint queue_family;
}

fn char[] device_name(gen::VkPhysicalDeviceProperties* props)
{
    usz n;
    while (n < props.deviceName.len && props.deviceName[n]) n++;
    return ((char*)&props.deviceName[0])[:n];
}

fn bool suitable(gen::VkPhysicalDevice device, Candidate* out)
{
    out.device = device;
    vki.getPhysicalDeviceProperties(device, &out.props);
    char[] name = device_name(&out.props);
    if (out.props.apiVersion < gen::VK_API_VERSION_1_3)
    {
        say("  skip ", name, version_minor(out.props.apiVersion), " (api 1.minor < 1.3)");
        return false;
    }
    gen::VkPhysicalDeviceVulkan13Features f13 = { .sType = gen::VK_STRUCTURE_TYPE_PHYSICAL_DEVICE_VULKAN_1_3_FEATURES };
    gen::VkPhysicalDeviceVulkan12Features f12 = { .sType = gen::VK_STRUCTURE_TYPE_PHYSICAL_DEVICE_VULKAN_1_2_FEATURES, .pNext = &f13 };
    gen::VkPhysicalDeviceFeatures2 f2 = { .sType = gen::VK_STRUCTURE_TYPE_PHYSICAL_DEVICE_FEATURES_2, .pNext = &f12 };
    vki.getPhysicalDeviceFeatures2(device, &f2);
    if (!f13.dynamicRendering || !f13.synchronization2 || !f12.timelineSemaphore)
    {
        say("  skip ", name, -1, " (missing dynamicRendering / synchronization2 / timelineSemaphore)");
        return false;
    }
    uint count = MAX_QUEUE_FAMILIES;
    gen::VkQueueFamilyProperties[MAX_QUEUE_FAMILIES] families;
    vki.getPhysicalDeviceQueueFamilyProperties(device, &count, &families[0]);
    for (uint i = 0; i < count && i < MAX_QUEUE_FAMILIES; i++)
    {
        if (families[i].queueFlags & gen::VK_QUEUE_GRAPHICS_BIT && families[i].queueCount > 0)
        {
            out.queue_family = i;
            return true;
        }
    }
    say("  skip ", name, -1, " (no graphics queue)");
    return false;
}

const char* LOADER @if($feat(WIN32)) = "vulkan-1.dll";
const char* LOADER @if(!$feat(WIN32)) = "libvulkan.so.1";

fn bool contains(char[] hay, char[] needle)
{
    if (needle.len > hay.len) return false;
    for (usz i = 0; i + needle.len <= hay.len; i++)
    {
        if (hay[i:needle.len] == needle) return true;
    }
    return false;
}

// `want_device` (argv[1], optional): the picked device name must contain it (Linux gate: "llvmpipe" = lavapipe).
fn int run(char* want_device)
{
    pal::Library loader = pal::lib_open(LOADER) ?? (pal::Library)null;
    if (!loader) { say("lib_open(", cstr(LOADER), -1, ") failed"); return 1; }
    defer pal::lib_close(loader);
    gen::PFN_vkGetInstanceProcAddr gipa = (gen::PFN_vkGetInstanceProcAddr)pal::lib_symbol(loader, "vkGetInstanceProcAddr");
    if (!gipa) { say("vkGetInstanceProcAddr not exported"); return 1; }
    uint missing = vkg.load(gipa);
    if (missing) { say("global commands missing: ", "", missing); return 1; }

    uint loader_version;
    if (failed("vkEnumerateInstanceVersion", vkg.enumerateInstanceVersion(&loader_version))) return 1;
    if (loader_version < gen::VK_API_VERSION_1_3) { say("loader < 1.3, minor ", "", version_minor(loader_version)); return 1; }

    gen::VkApplicationInfo app = {
        .sType = gen::VK_STRUCTURE_TYPE_APPLICATION_INFO,
        .pApplicationName = "rhift-feasibility",
        .pEngineName = "rhift",
        .apiVersion = gen::VK_API_VERSION_1_3,
    };
    gen::VkInstanceCreateInfo instance_info = { .sType = gen::VK_STRUCTURE_TYPE_INSTANCE_CREATE_INFO, .pApplicationInfo = &app };
    gen::VkInstance instance;
    if (failed("vkCreateInstance(1.3)", vkg.createInstance(&instance_info, null, &instance))) return 1;
    missing = vki.load(gipa, instance);
    if (!vki.destroyInstance) { say("missing command vkDestroyInstance"); return 1; }
    defer vki.destroyInstance(instance, null);
    if (missing) { say("instance commands missing: ", "", missing); return 1; }

    uint count = MAX_DEVICES;
    gen::VkPhysicalDevice[MAX_DEVICES] devices;
    gen::VkResult listed = vki.enumeratePhysicalDevices(instance, &count, &devices[0]);
    if (listed != gen::VK_SUCCESS && listed != gen::VK_INCOMPLETE) { failed("vkEnumeratePhysicalDevices", listed); return 1; }
    say("physical device(s): ", "", count);
    Candidate pick;
    bool found;
    for (uint i = 0; i < count && !found; i++) found = suitable(devices[i], &pick);
    if (!found) { say("no device with Vulkan 1.3 + dynamicRendering + synchronization2 + timelineSemaphore"); return 1; }

    float priority = 1.0f;
    gen::VkDeviceQueueCreateInfo queue_info = {
        .sType = gen::VK_STRUCTURE_TYPE_DEVICE_QUEUE_CREATE_INFO,
        .queueFamilyIndex = pick.queue_family,
        .queueCount = 1,
        .pQueuePriorities = &priority,
    };
    gen::VkPhysicalDeviceVulkan13Features f13 = {
        .sType = gen::VK_STRUCTURE_TYPE_PHYSICAL_DEVICE_VULKAN_1_3_FEATURES, .dynamicRendering = 1, .synchronization2 = 1 };
    gen::VkPhysicalDeviceVulkan12Features f12 = {
        .sType = gen::VK_STRUCTURE_TYPE_PHYSICAL_DEVICE_VULKAN_1_2_FEATURES, .pNext = &f13, .timelineSemaphore = 1 };
    gen::VkPhysicalDeviceFeatures2 f2 = { .sType = gen::VK_STRUCTURE_TYPE_PHYSICAL_DEVICE_FEATURES_2, .pNext = &f12 };
    gen::VkDeviceCreateInfo device_info = {
        .sType = gen::VK_STRUCTURE_TYPE_DEVICE_CREATE_INFO,
        .pNext = &f2,
        .queueCreateInfoCount = 1,
        .pQueueCreateInfos = &queue_info,
    };
    gen::VkDevice device;
    if (failed("vkCreateDevice", vki.createDevice(pick.device, &device_info, null, &device))) return 1;
    missing = vkd.load(vki.getDeviceProcAddr, device);
    if (!vkd.destroyDevice) { say("missing command vkDestroyDevice"); return 1; }
    defer vkd.destroyDevice(device, null);
    if (missing) { say("device commands missing: ", "", missing); return 1; }

    gen::VkSemaphoreTypeCreateInfo type_info = {
        .sType = gen::VK_STRUCTURE_TYPE_SEMAPHORE_TYPE_CREATE_INFO,
        .semaphoreType = gen::VK_SEMAPHORE_TYPE_TIMELINE,
        .initialValue = 0,
    };
    gen::VkSemaphoreCreateInfo semaphore_info = { .sType = gen::VK_STRUCTURE_TYPE_SEMAPHORE_CREATE_INFO, .pNext = &type_info };
    gen::VkSemaphore timeline;
    if (failed("vkCreateSemaphore(timeline)", vkd.createSemaphore(device, &semaphore_info, null, &timeline))) return 1;
    defer vkd.destroySemaphore(device, timeline, null);

    gen::VkSemaphoreSignalInfo signal = { .sType = gen::VK_STRUCTURE_TYPE_SEMAPHORE_SIGNAL_INFO, .semaphore = timeline, .value = 1 };
    if (failed("vkSignalSemaphore", vkd.signalSemaphore(device, &signal))) return 1;
    ulong wait_value = 1;
    gen::VkSemaphoreWaitInfo wait = {
        .sType = gen::VK_STRUCTURE_TYPE_SEMAPHORE_WAIT_INFO,
        .semaphoreCount = 1,
        .pSemaphores = &timeline,
        .pValues = &wait_value,
    };
    if (failed("vkWaitSemaphores", vkd.waitSemaphores(device, &wait, WAIT_TIMEOUT_NS))) return 1;
    ulong value;
    if (failed("vkGetSemaphoreCounterValue", vkd.getSemaphoreCounterValue(device, timeline, &value))) return 1;
    if (value != 1) { say("timeline value != 1: ", "", (long)value); return 1; }
    say("device '", device_name(&pick.props), -1, "'");
    if (want_device && !contains(device_name(&pick.props), cstr(want_device)))
    {
        say("picked device lacks '", cstr(want_device), -1, "'");
        return 1;
    }
    say("api 1.", "", version_minor(pick.props.apiVersion), ", timeline signal+wait ok via PAL-loaded loader");
    say("loader ", cstr(LOADER));
    return 0;
}

fn int main_entry(int argc, char** argv) @export("main") => run(argc > 1 ? argv[1] : null);

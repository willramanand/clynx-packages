/* Current-process diagnostic only. No production/public platform ABI. */
#define WIN32_LEAN_AND_MEAN
#define PSAPI_VERSION 2
#include <windows.h>
#include <psapi.h>
#include <stdint.h>
#include "../../../.local/wgpu/include/webgpu/wgpu.h"
static WGPUInstance isolated_instance(WGPUInstanceBackend backends) {
    WGPUInstanceExtras extras = {0};
    extras.chain.sType = (WGPUSType)WGPUSType_InstanceExtras;
    extras.backends = backends;
    WGPUInstanceDescriptor descriptor = WGPU_INSTANCE_DESCRIPTOR_INIT;
    descriptor.nextInChain = &extras.chain;
    return wgpuCreateInstance(&descriptor);
}
void* prototype_dx12_instance(void) { return isolated_instance(WGPUInstanceBackend_DX12); }
void* prototype_vulkan_instance(void) { return isolated_instance(WGPUInstanceBackend_Vulkan); }
void* prototype_all_instance(void) { return isolated_instance(WGPUInstanceBackend_All); }
int prototype_process_snapshot(uint64_t* values, uint32_t count) {
    if (!values || count != 4) return 0;
    PROCESS_MEMORY_COUNTERS_EX memory = {0};
    FILETIME created, exited, kernel, user;
    if (!GetProcessMemoryInfo(GetCurrentProcess(), (PROCESS_MEMORY_COUNTERS*)&memory, sizeof(memory)) ||
        !GetProcessTimes(GetCurrentProcess(), &created, &exited, &kernel, &user)) return 0;
    ULARGE_INTEGER k = {.LowPart=kernel.dwLowDateTime,.HighPart=kernel.dwHighDateTime};
    ULARGE_INTEGER u = {.LowPart=user.dwLowDateTime,.HighPart=user.dwHighDateTime};
    values[0] = GetTickCount64();
    values[1] = k.QuadPart + u.QuadPart;
    values[2] = (uint64_t)memory.WorkingSetSize;
    values[3] = (uint64_t)memory.PrivateUsage;
    return 1;
}

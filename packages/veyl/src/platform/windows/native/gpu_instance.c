/* Private Windows instance policy. Native extras never enter the public C3 API. */
#include "../../../../.local/wgpu/include/webgpu/wgpu.h"

WGPUInstance gpui_windows_d3d12_instance(void) {
    WGPUInstanceExtras extras = {0};
    extras.chain.sType = (WGPUSType)WGPUSType_InstanceExtras;
    extras.backends = WGPUInstanceBackend_DX12;
    /* Explicit zero native flags match the measured restricted-instance case.
       C3's checked runtime lifetime policy is independent of these GPU flags. */
    WGPUInstanceDescriptor descriptor = WGPU_INSTANCE_DESCRIPTOR_INIT;
    descriptor.nextInChain = &extras.chain;
    return wgpuCreateInstance(&descriptor);
}

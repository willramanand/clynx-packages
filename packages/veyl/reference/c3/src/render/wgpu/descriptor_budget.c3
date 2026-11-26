// Device descriptor budget (docs/architecture/engine-startup-idle-budgets.md, L4a).
// wgpu-native leaves maxNonSamplerBindings at 1,000,000, which wgpu-hal dx12
// turns into one shader-visible CBV/SRV/UAV heap per device (~30.5 MiB at
// 32 B per descriptor). The renderer binds far fewer, so it asks for a bound
// derived from what it actually creates. Vulkan accepts and reports the value;
// no heap effect expected or measured there.
module gpu;
import image,wgpu::raw @public;
alias budget_w=module wgpu::raw;

// Every renderer bind group: atlas, image and coverage views (create_pipeline,
// create_image_page). No samplers, buffers or storage bindings.
const uint DESCRIPTORS_PER_GROUP @private=3;
// Submissions whose retired bind groups wgpu-core may still hold: surface
// frame latency (wgpu default 2) plus the frame being encoded.
const uint RETIRED_FRAME_BOUND @private=3;
// Per State peak: the atlas group, EXTRA_PAGE_LIMIT live pages, the same number
// of candidates built before the old pages close (prepare_image_pages), and
// pages replaced in each in-flight frame. Conservative: it charges every State
// its peak at once, though only one State (main thread) builds candidates.
const uint GROUPS_PER_STATE_PEAK @private=1+image::EXTRA_PAGE_LIMIT*(2+RETIRED_FRAME_BOUND);
// States sharing one device: matching_device_context opens a new device past
// it. Covers the App's CURRENT_WINDOW_LIMIT ($assert in window_backend.c3).
const uint DESCRIPTOR_STATE_BUDGET @private=256;
// Descriptors wgpu takes per device before any renderer group (measured on the
// pinned dx12 backend; the focused descriptor_heap check pins it).
const uint WGPU_RESERVED_DESCRIPTORS @private=1;
const uint NON_SAMPLER_BINDING_NEED @private=WGPU_RESERVED_DESCRIPTORS+DESCRIPTORS_PER_GROUP*GROUPS_PER_STATE_PEAK*DESCRIPTOR_STATE_BUDGET;
// Next power of two above the need (27649); the rest is margin.
// 32768 x 32 B = 1 MiB heap instead of 30.5 MiB.
const uint NON_SAMPLER_BINDINGS @private=32768;
$assert NON_SAMPLER_BINDINGS>=NON_SAMPLER_BINDING_NEED : "Descriptor heap bound below the renderer's live need";
// Test seam values for State.non_sampler_bindings. 0 = engine bound above;
// WGPU_DEFAULT_BINDINGS = chain nothing (wgpu default, for A/B and baselines).
const uint WGPU_DEFAULT_BINDINGS @private=uint::max;

fn uint effective_non_sampler_bindings(uint requested) @private => requested ? requested : NON_SAMPLER_BINDINGS;
// Test seam for State.descriptor_state_budget: 0 = DESCRIPTOR_STATE_BUDGET.
// matching_device_context admits no more States than this per device.
fn uint effective_state_budget(uint requested) @private => requested ? requested : DESCRIPTOR_STATE_BUDGET;

// Fills limits + native for the device descriptor; returns the pointer to pass
// as requiredLimits, or null to keep wgpu defaults. Both stay on the caller's
// stack until wgpuAdapterRequestDevice returns (synchronous in this release).
fn budget_w::WGPULimits* required_limits(budget_w::WGPULimits* limits,budget_w::WGPUNativeLimits* native,uint requested) @private
{
    uint bindings=effective_non_sampler_bindings(requested);
    if(bindings==WGPU_DEFAULT_BINDINGS)return null;
    *limits=budget_w::init_limits();
    *native=budget_w::init_native_limits();
    native.maxNonSamplerBindings=bindings;
    limits.nextInChain=&native.chain;
    return limits;
}

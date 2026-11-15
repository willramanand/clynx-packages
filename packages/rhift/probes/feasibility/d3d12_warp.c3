// Feasibility probe (b): pure C3 -> DXGI/D3D12 COM on WARP, no C shim. Slots, IIDs, signatures and the queue
// desc come from generated/d3d12.c3 (tools/bindings/d3d12.py). Exit 0 = device + queue + fence signal/wait OK.
module rhift_probe::d3d12_warp;
import std::io;
import rhift_probe::d3d12;

// kernel32 (plain Win32, not a COM binding).
extern fn void* create_event_w(void* attributes, int manual_reset, int initial_state, void* name) @cname("CreateEventW");
extern fn uint wait_for_single_object(void* handle, uint milliseconds) @cname("WaitForSingleObject");
extern fn int close_handle(void* handle) @cname("CloseHandle");

const uint WAIT_OBJECT_0 = 0;
const uint WAIT_TIMEOUT_MS = 5000;
const ulong FENCE_VALUE = 1;

struct ComObject { void** vtbl; }

macro void* slot(void* object, usz index) => ((ComObject*)object).vtbl[index];

fn void release(void** object, usz release_slot)
{
    if (!*object) return;
    ((d3d12::FnID3D12Fence_Release)slot(*object, release_slot))(*object);
    *object = null;
}

fn bool failed(String what, int hr)
{
    if (hr >= 0) return false;
    io::eprintfn("d3d12_warp: %s failed hr=0x%08x", what, (uint)hr);
    return true;
}

fn int run()
{
    void* factory;
    void* adapter;
    void* device;
    void* queue;
    void* fence;
    void* event;
    defer
    {
        if (event) close_handle(event);
        release(&fence, d3d12::ID3D12FENCE_RELEASE);
        release(&queue, d3d12::ID3D12COMMANDQUEUE_RELEASE);
        release(&device, d3d12::ID3D12DEVICE_RELEASE);
        release(&adapter, d3d12::IDXGIADAPTER1_RELEASE);
        release(&factory, d3d12::IDXGIFACTORY4_RELEASE);
    }

    if (failed("CreateDXGIFactory2", d3d12::create_dxgi_factory2(0, &d3d12::iid_IDXGIFactory4, &factory))) return 1;
    int hr = ((d3d12::FnIDXGIFactory4_EnumWarpAdapter)slot(factory, d3d12::IDXGIFACTORY4_ENUMWARPADAPTER))(
        factory, &d3d12::iid_IDXGIAdapter1, &adapter);
    if (failed("IDXGIFactory4::EnumWarpAdapter", hr)) return 1;
    hr = d3d12::d3d12_create_device(adapter, d3d12::D3D_FEATURE_LEVEL_11_0, &d3d12::iid_ID3D12Device, &device);
    if (failed("D3D12CreateDevice(FL11_0, WARP)", hr)) return 1;

    d3d12::D3D12CommandQueueDesc desc = {
        .type = d3d12::D3D12_COMMAND_LIST_TYPE_DIRECT,
        .priority = d3d12::D3D12_COMMAND_QUEUE_PRIORITY_NORMAL,
        .flags = d3d12::D3D12_COMMAND_QUEUE_FLAG_NONE,
        .nodeMask = 0,
    };
    hr = ((d3d12::FnID3D12Device_CreateCommandQueue)slot(device, d3d12::ID3D12DEVICE_CREATECOMMANDQUEUE))(
        device, &desc, &d3d12::iid_ID3D12CommandQueue, &queue);
    if (failed("ID3D12Device::CreateCommandQueue", hr)) return 1;
    hr = ((d3d12::FnID3D12Device_CreateFence)slot(device, d3d12::ID3D12DEVICE_CREATEFENCE))(
        device, 0, d3d12::D3D12_FENCE_FLAG_NONE, &d3d12::iid_ID3D12Fence, &fence);
    if (failed("ID3D12Device::CreateFence", hr)) return 1;

    event = create_event_w(null, 0, 0, null);
    if (!event) { io::eprintn("d3d12_warp: CreateEventW failed"); return 1; }
    hr = ((d3d12::FnID3D12CommandQueue_Signal)slot(queue, d3d12::ID3D12COMMANDQUEUE_SIGNAL))(queue, fence, FENCE_VALUE);
    if (failed("ID3D12CommandQueue::Signal", hr)) return 1;
    hr = ((d3d12::FnID3D12Fence_SetEventOnCompletion)slot(fence, d3d12::ID3D12FENCE_SETEVENTONCOMPLETION))(
        fence, FENCE_VALUE, event);
    if (failed("ID3D12Fence::SetEventOnCompletion", hr)) return 1;
    uint wait = wait_for_single_object(event, WAIT_TIMEOUT_MS);
    if (wait != WAIT_OBJECT_0) { io::eprintfn("d3d12_warp: fence wait returned %d", wait); return 1; }
    ulong completed = ((d3d12::FnID3D12Fence_GetCompletedValue)slot(fence, d3d12::ID3D12FENCE_GETCOMPLETEDVALUE))(fence);
    if (completed < FENCE_VALUE) { io::eprintfn("d3d12_warp: fence completed=%d < %d", completed, FENCE_VALUE); return 1; }
    io::printfn("d3d12_warp: WARP device FL11_0, queue, fence signal+wait ok (completed=%d)", completed);
    return 0;
}

fn int main() => run();

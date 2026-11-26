// Must fail: GPU resource families cannot be silently interchanged.
module raw_handle_invalid;
import wgpu::raw @public;
fn void invalid()
{
    raw::WGPUDevice device;
    raw::wgpuBufferRelease(device);
}

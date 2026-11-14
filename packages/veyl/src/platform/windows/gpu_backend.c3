// Windows implementation of the private renderer instance-policy boundary.
module gpu::backend @private;
import wgpu::raw @public;
extern fn wgpu::raw::WGPUInstance preferred_instance() @cname("ptah_windows_d3d12_instance");

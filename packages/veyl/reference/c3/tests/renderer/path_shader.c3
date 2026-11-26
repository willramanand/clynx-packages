module path_shader_check;
import gpu, std::io;
fn int main()
{
    if (catch err=gpu::validate_pipeline_headless()) { io::eprintfn("Headless pipeline validation failed: %s",err); return 1; }
    io::printn("Actual wgpu-native WGSL/pipeline validation passed on a headless device; no window, surface or presentation");
    return 0;
}

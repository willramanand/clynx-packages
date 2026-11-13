module fw::a;
extern fn void ptah_app_run();
extern fn int dev_tick(void* d) @cname("wgpuDeviceTick");
fn void g() @export("gpui_c3_g") {}

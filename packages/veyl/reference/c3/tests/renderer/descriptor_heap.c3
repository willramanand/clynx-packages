// L4a descriptor heap bound (docs/architecture/engine-startup-idle-budgets.md):
// the device gets exactly the engine bound and nothing else, the bound covers
// the renderer's live need, and an exhausted heap fails as a reported error.
module descriptor_heap_checks;
import gpu @public,wgpu::raw @public,image,gpui,std::io,libc;
alias w=module wgpu::raw;
uint checks;
fn void check(bool value,String message){checks++;if(!value){io::eprintfn("DESCRIPTOR HEAP FAILED: %s",message);libc::exit(1);}}
macro bool @fault_is(#expression,fault expected){if(catch error=#expression)return error==expected;return false;}

struct DeviceLimits {w::WGPULimits base;uint non_sampler_bindings;}
fn DeviceLimits limits_of(gpu::Offscreen* device)
{
    // Zeroed and filled in place (no struct copy): same_base compares bytes,
    // so padding must stay zero.
    DeviceLimits result;w::WGPUNativeLimits native=w::init_native_limits();
    result.base.nextInChain=&native.chain;
    check(w::wgpuDeviceGetLimits(device.state.device,&result.base)==w::STATUS_SUCCESS,"Device limits readable");
    result.base.nextInChain=null;result.non_sampler_bindings=native.maxNonSamplerBindings;
    return result;
}
fn bool same_base(w::WGPULimits* a,w::WGPULimits* b)
{
    char* x=(char*)a;char* y=(char*)b;
    for(usz i=0;i<w::WGPULimits::size;i++)if(x[i]!=y[i])return false;
    return true;
}
gpu::PixelBackend current;
fn gpu::PixelBackend with_bindings(uint bindings){gpu::PixelBackend selected=current;selected.non_sampler_bindings=bindings;return selected;}

// Seven extra pages; alternating sizes force every capture to replace all of
// them (candidates built before the old pages close).
char[4*4*4] page_pixels;
image::Page[image::EXTRA_PAGE_LIMIT] pages;
fn image::Page[] page_set(uint round)
{
    uint side=round%2?2:4;
    foreach(&page:pages){page.width=side;page.height=side;page.pixels=page_pixels[:(sz)side*side*4];}
    return pages[..];
}
fn void? capture_round(gpu::Offscreen* device,uint round)
{
    char[8*8*4] output;
    device.capture({},output[..],{},{},{0,0,0,1},page_set(round))!;
}

fn void constants()
{
    check(gpu::NON_SAMPLER_BINDING_NEED==gpu::WGPU_RESERVED_DESCRIPTORS+gpu::DESCRIPTORS_PER_GROUP*(1+image::EXTRA_PAGE_LIMIT*(2+gpu::RETIRED_FRAME_BOUND))*gpu::DESCRIPTOR_STATE_BUDGET,"Need formula uses reserve, live groups, candidates and retired frames");
    check(gpu::DESCRIPTOR_STATE_BUDGET>=gpui::CURRENT_WINDOW_LIMIT,"State budget covers every App window on one device");
    check(gpu::NON_SAMPLER_BINDINGS>=gpu::NON_SAMPLER_BINDING_NEED,"Engine bound covers the derived live need");
    check(gpu::NON_SAMPLER_BINDINGS<1000000,"Engine bound stays below the wgpu default heap");
}

fn void engine_bound()
{
    gpu::Offscreen engine,wgpu_default;
    gpu::open_offscreen_backend(&engine,8,8,with_bindings(0))!!;
    gpu::open_offscreen_backend(&wgpu_default,8,8,with_bindings(gpu::WGPU_DEFAULT_BINDINGS))!!;
    DeviceLimits a=limits_of(&engine);DeviceLimits b=limits_of(&wgpu_default);
    io::printfn("DESCRIPTOR_LIMITS backend=%d engine=%d wgpu_default=%d",(uint)current.backend,a.non_sampler_bindings,b.non_sampler_bindings);
    check(a.non_sampler_bindings==gpu::NON_SAMPLER_BINDINGS,"Device reports exactly the engine bound");
    check(b.non_sampler_bindings>gpu::NON_SAMPLER_BINDINGS,"Unchained device keeps the larger wgpu default");
    check(same_base(&a.base,&b.base),"Chaining the bound changes no standard limit");
    for(uint round=0;round<24;round++)capture_round(&engine,round)!!;
    check(!engine.state.context.errors.load() && !engine.state.diagnostics.validation_errors && !engine.state.diagnostics.out_of_memory_errors,"Seven-page churn at the engine bound records no error");
    engine.close()!!;wgpu_default.close()!!;
}

// A full heap fails the bind group as out of memory; wgpu-core then loses the
// device. The engine must report both (RENDER_FAILED, lost) and must never
// reach wgpuQueueSubmit on the lost device (wgpu-native aborts there).
fn void expect_heap_full(gpu::Offscreen* device,uint round,String message)
{
    check(@fault_is(capture_round(device,round),gpu::RENDER_FAILED),message);
    check(device.state.diagnostics.out_of_memory_errors+device.state.diagnostics.validation_errors>0,"Heap exhaustion is captured by the page scope");
    char[8*8*4] output;
    check(@fault_is(device.capture({},output[..]),gpu::RENDER_FAILED),"The next frame on the lost device fails as RENDER_FAILED, not a process abort");
    check(device.state.context.lost.load()>0,"Heap exhaustion is reported as device loss");
}

// D3D12 only: the bound sizes its shader-visible heap. Vulkan ignores it.
fn void heap_full()
{
    uint reserve=gpu::WGPU_RESERVED_DESCRIPTORS;
    uint group=gpu::DESCRIPTORS_PER_GROUP;
    // Construction: wgpu's reserve plus the atlas group. One below fails as
    // INITIALIZATION_FAILED (uncaptured error, construction rollback).
    gpu::Offscreen low;
    check(@fault_is(gpu::open_offscreen_backend(&low,8,8,with_bindings(reserve+group-1)),gpu::INITIALIZATION_FAILED),"Heap one below the atlas group fails construction as INITIALIZATION_FAILED");
    gpu::Offscreen exact;
    gpu::open_offscreen_backend(&exact,8,8,with_bindings(reserve+group))!!;
    check(limits_of(&exact).non_sampler_bindings==reserve+group,"Exact atlas-group bound opens");
    char[8*8*4] output;
    exact.capture({},output[..])!!;
    expect_heap_full(&exact,0,"Page groups beyond the heap fail as RENDER_FAILED");
    exact.close()!!;
    // Live pages: atlas group + seven pages. Live-1 fails the first set; live
    // fits it, but the next replacement (candidates) does not.
    uint live=reserve+group*(1+image::EXTRA_PAGE_LIMIT);
    gpu::Offscreen short_live;gpu::open_offscreen_backend(&short_live,8,8,with_bindings(live-1))!!;
    expect_heap_full(&short_live,0,"One below the live pages fails as RENDER_FAILED");
    short_live.close()!!;
    gpu::Offscreen tight;gpu::open_offscreen_backend(&tight,8,8,with_bindings(live))!!;
    capture_round(&tight,0)!!;
    expect_heap_full(&tight,1,"Replacement without candidate room fails as RENDER_FAILED");
    tight.close()!!;
    // Candidates: live + seven more groups built before the old pages close.
    // Offscreen capture waits for the GPU, so no retired group outlives its frame.
    uint candidates=reserve+group*(1+2*image::EXTRA_PAGE_LIMIT);
    gpu::Offscreen almost;gpu::open_offscreen_backend(&almost,8,8,with_bindings(candidates-1))!!;
    capture_round(&almost,0)!!;
    expect_heap_full(&almost,1,"One below candidate room fails the replacement");
    almost.close()!!;
    for(uint extra=0;extra<2;extra++)
    {
        gpu::Offscreen roomy;gpu::open_offscreen_backend(&roomy,8,8,with_bindings(candidates+extra))!!;
        for(uint round=0;round<24;round++)capture_round(&roomy,round)!!;
        check(!roomy.state.context.lost.load(),"Candidate room (and one more) churns without loss");
        roomy.close()!!;
    }
    // The heap is per device: two States sharing one device hold both live
    // sets, and one State at a time (main thread) builds candidates.
    for(uint shortfall=0;shortfall<2;shortfall++)
    {
        uint bound=reserve+2*(live-reserve)+group*image::EXTRA_PAGE_LIMIT-shortfall;
        gpu::Offscreen a,b;
        gpu::open_offscreen_device(&a,8,8,with_bindings(bound),true)!!;
        gpu::open_offscreen_device(&b,8,8,with_bindings(bound),true)!!;
        check(a.state.context==b.state.context,"Equal bounds share one device");
        bool failed;
        for(uint round=0;round<8;round++)
        {
            if(catch f=capture_round(&a,round))failed=true;
            if(catch f=capture_round(&b,round))failed=true;
        }
        check(failed==(shortfall!=0),shortfall?"Shared device one below two live sets plus one candidate set fails":"Shared device with two live sets plus one candidate set churns cleanly");
        check((a.state.context.lost.load()>0)==(shortfall!=0),"Shared heap exhaustion is reported as loss of the shared device");
        a.close()!!;b.close()!!;
    }
    gpu::Offscreen engine;gpu::open_offscreen_device(&engine,8,8,with_bindings(0),true)!!;
    gpu::Offscreen other;gpu::open_offscreen_device(&other,8,8,with_bindings(reserve+group),true)!!;
    check(engine.state.context!=other.state.context,"A different bound never reuses a device");
    engine.close()!!;other.close()!!;
}

// The heap is sized for DESCRIPTOR_STATE_BUDGET States per device and the pool
// is per thread across Apps, so admission stops at the budget (seam lowers it
// to 2): limit-1 States joins, the State at the limit opens a new device.
fn gpu::PixelBackend with_budget(uint budget){gpu::PixelBackend selected=current;selected.descriptor_state_budget=budget;return selected;}
fn void state_budget()
{
    gpu::Offscreen a,b,c,d,e;
    gpu::open_offscreen_device(&a,8,8,with_budget(2),true)!!;
    gpu::open_offscreen_device(&b,8,8,with_budget(2),true)!!;
    check(a.state.context==b.state.context && a.state.context.references==2,"Budget-1 States on a device admits one more State");
    gpu::open_offscreen_device(&c,8,8,with_budget(2),true)!!;
    check(c.state.context!=a.state.context && a.state.context.references==2,"A device at its State budget admits no more; the next State opens a device");
    gpu::open_offscreen_device(&d,8,8,with_budget(2),true)!!;
    check(d.state.context==c.state.context,"The new device admits States up to its own budget");
    b.close()!!;
    gpu::open_offscreen_device(&e,8,8,with_budget(2),true)!!;
    check(e.state.context==a.state.context && a.state.context.references==2,"A State closing frees one admission");
    gpu::Offscreen engine;gpu::open_offscreen_device(&engine,8,8,with_budget(0),true)!!;
    check(engine.state.context!=a.state.context && engine.state.context!=c.state.context,"A different State budget never reuses a device");
    gpu::Offscreen engine2;gpu::open_offscreen_device(&engine2,8,8,with_budget(0),true)!!;
    check(engine2.state.context==engine.state.context && engine.state.context.state_budget==gpu::DESCRIPTOR_STATE_BUDGET,"Engine budget States share one device");
    a.close()!!;c.close()!!;d.close()!!;e.close()!!;engine.close()!!;engine2.close()!!;
}

fn void run(gpu::PixelBackend backend)
{
    current=backend;engine_bound();state_budget();
    if(backend.backend==w::BACKEND_TYPE_D3_D12)heap_full();
}
fn int main(String[] args)
{
    constants();
    gpu::PixelBackend dx12;dx12.backend=w::BACKEND_TYPE_D3_D12;run(dx12);
    gpu::PixelBackend vulkan;vulkan.backend=w::BACKEND_TYPE_VULKAN;run(vulkan);
    io::printfn("DESCRIPTOR_HEAP passed: %d checks (DX12 + Vulkan)",checks);
    return 0;
}

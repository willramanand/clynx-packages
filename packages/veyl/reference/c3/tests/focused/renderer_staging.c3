module renderer_staging_checks;
import gpu @public,platform,std::io,libc;
fn void check(bool value,String message)
{if(!value){io::eprintfn("RENDERER STAGING FAILED: %s",message);libc::exit(1);}}
macro bool @fault_is(#expression,fault expected)
{if(catch error=#expression)return error==expected;return false;}
fn int main()
{
    gpu::State* state=mem::new(gpu::State);state.thread=platform::thread_id();
    gpu::stage_scene(state,32,16,{});
    check(!state.staging.len&&!state.staging.ptr,"Empty scene allocates no CPU conversion storage");
    gpu::Quad[2] small={{.x=8,.y=4,.width=16,.height=8,.r=1,.a=1},
        {.x=8,.y=4,.width=16,.height=8,.r=1,.a=1,.paint_mode=5,
        .shape_x=8,.shape_y=4,.shape_width=16,.shape_height=8,.radius=8,.stroke=4,.corner_tl=3}};
    gpu::stage_scene(state,32,16,small[..]);
    check(state.staging.len==64,"Small scene reserves64quads rather than8192");
    gpu::Quad* first=state.staging.ptr;
    check(state.staging[0].x==-0.5f&&state.staging[0].y==0.5f&&state.staging[0].width==1&&state.staging[0].height==-1,
        "Logical rectangle converts to unchanged clip coordinates");
    check(state.staging[1].shape_x==-0.5f&&state.staging[1].shape_y==0.5f&&state.staging[1].shape_width==1&&
        state.staging[1].shape_height==-1&&state.staging[1].radius==0.5f&&state.staging[1].stroke==-0.5f&&state.staging[1].corner_tl==3,
        "Affine vertices convert while client-pixel clipping remains copied");
    state.staging[63].r=123;gpu::stage_scene(state,32,16,small[:1]);
    check(state.staging.ptr==first&&state.staging[63].r==123,"Smaller draw reuses capacity and writes actual quad count only");
    gpu::Quad[] large=mem::new_array(gpu::Quad,gpu::QUAD_CAPACITY+1);defer mem::free(large);
    foreach(&quad:large)*quad={.width=1,.height=1,.b=1,.a=1};
    gpu::stage_scene(state,32,16,large[:65]);
    check(state.staging.len==128&&state.staging[64].b==1,"Crossing high water grows geometrically and publishes all new entries");
    gpu::stage_scene(state,32,16,large[:gpu::QUAD_CAPACITY]);
    check(state.staging.len==gpu::QUAD_CAPACITY&&state.staging[gpu::QUAD_CAPACITY-1].b==1,"Maximum admitted draw retains existing capacity support");
    gpu::Quad* maximum=state.staging.ptr;gpu::stage_scene(state,32,16,{});
    check(state.staging.ptr==maximum&&state.staging.len==gpu::QUAD_CAPACITY,"Empty follow-up neither grows nor retires live scratch");
    check(@fault_is(gpu::validate_scene(large),gpu::INVALID_SCENE)&&state.staging.ptr==maximum,
        "Oversized public scene rejects before upload scratch changes");
    // Mirror recovery's explicit copy+clear transfer and retirement, without
    // creating a native device. Candidate storage and retired storage differ.
    gpu::State* candidate=mem::new(gpu::State);candidate.thread=state.thread;
    gpu::stage_scene(candidate,32,16,small[..]);gpu::Quad* replacement=candidate.staging.ptr;
    gpu::State* retired=mem::new(gpu::State);
    mem::copy(retired,state,gpu::State::size);mem::copy(state,candidate,gpu::State::size);
    mem::clear(candidate,gpu::State::size);candidate.thread=state.thread;
    gpu::destroy(retired);gpu::destroy(candidate);
    check(state.staging.ptr==replacement&&state.staging[1].corner_tl==3,"Recovery transfer preserves sole replacement storage after old and cleared candidate retire");
    usz fixed_bytes=gpu::State::size-gpu::Quad[]::size+gpu::Quad::size*gpu::QUAD_CAPACITY;
    io::printfn("STAGING_BYTES {\"old_state\":%d,\"new_state\":%d,\"small_retained\":%d,\"maximum_retained\":%d}",
        fixed_bytes,gpu::State::size,state.staging.len*gpu::Quad::size,gpu::QUAD_CAPACITY*gpu::Quad::size);
    gpu::destroy(state);
    io::printn("Renderer staging passed: zero/grow/reuse/max bounds, clip transforms and explicit State transfer/retirement");return 0;
}

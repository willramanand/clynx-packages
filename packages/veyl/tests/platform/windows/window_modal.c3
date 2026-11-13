// C3/native boundary with copied fake packets only. No HWND or GPU is created.
module native_window_modal_checks;
import gpu @public,gpui @public,gpui::desktop @public,gpui::desktop::modal,platform;
import platform::desktop @public,platform::window @public,platform::windows::raw @public,platform::wake @public;
import input,ownership,window_modal_checks @public,std::io;
alias checks=module window_modal_checks;alias raw=module platform::windows::raw;
alias desktop=module gpui::desktop;alias driver=module platform::desktop;alias window=module platform::window;
excuse { EXPECTED_EXTENT_ERROR,EXPECTED_REPAINT_ERROR }
input::Size extent;uint queries,polls,calls;bool bad_abi,fail_extent,fail_callback,release_original,idle_tick;
gpu::RendererOwner original;gpu::State* active;char marker;
fn input::Size? query_extent(window::Window value)
{queries++;checks::check(value.state==&marker,"Extent query uses checked native Window value");if(fail_extent)return EXPECTED_EXTENT_ERROR~;return extent;}
fn uint fact(uint field){if(bad_abi)return 999;return raw::modal_fact(field);}
fn driver::ModalPaint? repaint(void* context,desktop::ModalTick tick)
{
    checks::check(context==&marker&&tick.size.width==800&&tick.size.height==500&&tick.dpi==144&&tick.native_dirty,"Raw modal packet normalizes once into copied C3 values");calls++;
    if(fail_callback)return EXPECTED_REPAINT_ERROR~;return{true,false};
}
fn int native_poll(raw::NativeWindow* native,int wait,uint timeout,void* signal,raw::Input* output,raw::ModalCall call,void* context,uint* error)
{
    (void)wait;(void)timeout;(void)signal;polls++;checks::check((void*)native==&marker,"Scoped native poll addresses checked Window");
    if(release_original){original.release()!!;checks::check(active.modal_polling,"Explicit bridge pin keeps renderer State live after caller lease release");}
    raw::ModalPacket tick={1,800,500,144,idle_tick ? 0U : 1U,1};int result=call(context,&tick);
    checks::check(checks::@fault_is(gpu::poll_signal(original,null,false,0,{}),gpu::INVALID_SCENE)||!original.registry,"Reentry does not reach a second native input poll");
    *output={.width=800,.height=500,.count=1};output.events[0]={.kind=11,.scalar='a'};*error=result<0?2U:0U;
    if(release_original)active.window={};return 1;
}
fn desktop::ModalScene? prepare(uint* value,gpui::App* app,platform::windowing::State state,bool dirty){(*value)++;return{};}
fn void run()
{
    gpu::ClientExtentQuery previous=gpu::client_extent_query;defer gpu::client_extent_query=previous;gpu::client_extent_query=&query_extent;
    raw::ModalNativeApi native_before=raw::modal_native;defer raw::modal_native=native_before;raw::modal_native={&native_poll,&fact};
    checks::check(raw::verify_modal_abi(),"Private C/C3 modal version,size,revision offset and timer interval agree");
    gpu::RendererRegistry registry;gpu::State* state=mem::new(gpu::State);state.thread=platform::thread_id();state.window={&marker,state.thread};active=state;
    gpu::RendererOwner owner=registry.new({state})!!;original=owner;
    extent={900,600};state.input={10,20};input::Size fresh=gpu::refresh_surface_extent(state)!!;
    checks::check(fresh.width==900&&state.input.width==900&&state.input.height==600&&queries==1&&!polls,"Fresh queried extent replaces stale post-open/poll size without input polling");
    fail_extent=true;checks::check(checks::@fault_is(gpu::refresh_surface_extent(state),EXPECTED_EXTENT_ERROR)&&state.input.width==900,"Extent query error preserves cached client size");fail_extent=false;
    extent={20000,1};checks::check(checks::@fault_is(gpu::refresh_surface_extent(state),gpu::INVALID_SCENE)&&state.input.width==900,"Invalid native extent rejects before surface/input mutation");
    extent={16,16};checks::check(checks::@fault_is(gpu::draw(owner,{}),gpu::INITIALIZATION_FAILED),"Nonzero draw rejects absent device context before native GPU calls");
    extent={0,0};checks::check(!gpu::draw(owner,{})!!&&!state.input.width&&!state.input.height&&!state.config.width,"Zero/minimized draw skips device-context access and configure/acquire/present");
    input::Batch* output=mem::new(input::Batch);defer mem::free(output);output.size.width=777;
    bad_abi=true;checks::check(checks::@fault_is(gpu::poll_modal_signal(owner,output,false,0,{},&repaint,&marker),window::WINDOW_FAILED)&&!polls&&output.size.width==777&&!state.modal_polling,"Wrong private packet version rejects before poll/output and releases temporary bridge pin");bad_abi=false;
    desktop::ModalResult result=gpu::poll_modal_signal(owner,output,false,0,{},&repaint,&marker)!!;
    checks::check(result.alive&&result.captured&&!result.repaint_error&&calls==1&&output.count==1&&output.storage[0].scalar==(input::Scalar)'a'&&state.input.width==800&&!state.modal_polling,"Successful bridge captures exact native output and revokes modal guard");
    fail_callback=true;result=gpu::poll_modal_signal(owner,output,false,0,{},&repaint,&marker)!!;
    checks::check(result.captured&&result.repaint_error==EXPECTED_REPAINT_ERROR&&output.count==1&&!state.modal_polling,"Exact callback fault accompanies a valid captured output rather than discarding input");fail_callback=false;
    gpu::ModalInvocation invocation={.state=state,.repaint=&repaint,.context=&marker};raw::ModalPacket malformed={1,800,500,144,1,0};uint before=calls;
    checks::check(gpu::modal_tick(&invocation,&malformed)==-1&&invocation.error==gpu::INVALID_SCENE&&calls==before,"Malformed revision never invokes borrowed app callback");
    invocation.running=true;checks::check(!gpu::modal_tick(&invocation,&malformed)&&calls==before,"Reentrant private callback defers without App invocation");
    gpui::App app;app.init()!!;uint payload;
    checks::check(checks::@fault_is(modal::poll{uint}(&app,owner,output,null,&prepare),gpui::INVALID_CALLBACK),"Standalone typed poll validates borrowed payload before native admission");
    app.active_scopes++;checks::check(checks::@fault_is(modal::poll{uint}(&app,owner,output,&payload,&prepare),desktop::MODAL_BUSY),"Standalone typed API defers inside App scopes");app.active_scopes--;
    state.thread++;checks::check(checks::@fault_is(modal::poll{uint}(&app,owner,output,&payload,&prepare),gpu::WRONG_THREAD),"Standalone renderer thread validation survives optimized builds");state.thread--;
    (void)app.flush()!!;(void)app.take_redraw()!!;idle_tick=true;
    result=modal::poll{uint}(&app,owner,output,&payload,&prepare,false,0)!!;idle_tick=false;
    checks::check(result.alive&&result.captured&&!result.repaint_error&&!payload&&!state.modal_polling,"Valid typed standalone poll captures input but idle timer does not prepare/present or retain payload");app.close()!!;
    release_original=true;gpu::RendererOwner alias_copy=owner;result=gpu::poll_modal_signal(owner,output,false,0,{},&repaint,&marker)!!;
    checks::check(result.captured&&checks::@fault_is(alias_copy.clone(),ownership::STALE_HANDLE),"One explicit poll pin keeps State alive until return, then final caller release retires aliases");
    registry.close()!!;io::printn("V224 native C3 bridge passed: packet admission, extent refresh/no input polling, zero draw, explicit renderer pin, callback faults with captured output, typed standalone instantiation and optimized guards; no native window/GPU");
}

module testing;
import platform,gpui @public,ownership,ui::windows @public,ui::views @public,ui;
alias windows=module ui::windows;
alias views=module ui::views;
fn State*? context_state(Context* context,bool allow_busy=false) @private
{
    if(!context || !context.anchor || context.closed || !context.state)return CONTEXT_CLOSED~;
    if(context.anchor!=context)return CONTEXT_MOVED~;
    if(context.thread!=platform::thread_id())return gpui::WRONG_THREAD~;
    State* state=context.state;
    if(state.identity!=context.identity || state.clock_slot>=8 || clocks[state.clock_slot].owner!=context.identity)return WRONG_CONTEXT~;
    gpui::validate_app(&state.app)!;
    if(!allow_busy && state.busy)return CONTEXT_BUSY~;
    return state;
}
fn void? Context.init(&self,ulong now_ms=0)
{
    if(self.anchor)return gpui::ALREADY_INITIALIZED~;
    if(next_context==ulong::max)return gpui::GENERATION_EXHAUSTED~;
    ulong identity=next_context++;uint slot=reserve_clock(identity,now_ms)!;defer catch clocks[slot]={};
    State* state=mem::new(State);defer catch mem::free(state);state.identity=identity;state.clock_slot=slot;
    state.app.init(clock_functions[slot])!;defer catch state.app.close()!!;
    state.views.init(&state.app)!;defer catch state.views.close()!!;
    state.windows.init(&state.app)!;
    *self={self,state,identity,state.app.thread,false};
}
fn void? Context.close(&self)
{
    State* state=context_state(self)!;
    if(state.windows.mutating)return windows::WINDOW_BUSY~;
    if(state.windows.count)return ownership::OWNERS_REMAIN~;
    // Lease close is a non-mutating ownership scan, unlike registry teardown.
    state.views.strong.close()!;state.views.weak.close()!;
    gpui::close_preflight(&state.app,2)!;
    state.busy=true;defer catch state.busy=false;
    state.windows.close()!;state.views.close()!;state.app.close()!;
    clocks[state.clock_slot]={};mem::free(state);self.state=null;self.closed=true;
}
fn void Context.dispose(&self){if(self.anchor && !self.closed)self.close()!!;}
macro void? Context.@app(&self;@body(gpui::App* app))
{
    State* state=context_state(self)!;state.busy=true;defer state.busy=false;
    @body(&state.app);
}
fn Status? Context.status(&self)
{
    State* state=context_state(self,true)!;
    return {clocks[state.clock_slot].now,state.steps,state.flushes,state.renders,state.presentations,state.events,state.windows.count,state.busy,state.last_error};
}
fn Failure? Context.failure(&self)=>context_state(self,true)!.failure;
fn Visual? Context.open(&self,views::AnyView* root,ui::Rect bounds={0,0,640,480})
{
    State* state=context_state(self)!;state.busy=true;defer state.busy=false;
    windows::AnyWindowHandle handle=state.windows.create(root,bounds)!;
    return {self,self.identity,handle};
}
fn void? Context.clear_windows(&self)
{
    State* state=context_state(self)!;state.busy=true;defer state.busy=false;
    state.windows.remove_all()!;state.cache={};
}
fn State*? visual_state(Visual visual) @private
{
    State* state=context_state(visual.context)!;
    if(visual.identity!=state.identity || visual.window.registry!=&state.windows)return WRONG_CONTEXT~;
    (void)visual.window.info(&state.app)!;return state;
}
fn windows::AnyWindowHandle? Visual.handle(self){(void)visual_state(self)!;return self.window;}
fn void? Visual.remove(self)
{State* state=visual_state(self)!;state.busy=true;defer state.busy=false;self.window.remove()!;state.cache[self.window.id.slot-1]={};}

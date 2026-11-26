module ui::dynamic;
import ui,ui::elements @public,ui::layout,gpui @public,gpu,image,std::math;
alias el=module ui::elements;
alias ly=module ui::layout;
fn Data*? manual_data(ManualElement element,bool mutating=true) @private
{
    Data* data=access({element.registry,element.token})!;
    if (data.info.value_type!=ManualState || !data.payload) return TYPE_MISMATCH~;
    if (mutating && data.info.busy) return ELEMENT_BUSY~;
    if (mutating && element.registry.app.global_mutating) return gpui::GLOBAL_BUSY~;
    return data;
}
fn void drop_manual(void* pointer) @private
{
    ManualState* state=pointer;
    if (state.frame.tree && state.tree.state.active) el::abort(state.frame);
    state.source.dispose(); state.tree.close()!!;
}
fn void free_manual(void* pointer) @private { mem::free(pointer); }
fn el::Node? refuse_manual_attach(Data* data,el::Frame frame,el::Node parent) @private => el::WRONG_PHASE~;
fn AnyElement? manual_pin(AnyElement* source,gpui::App* app) @private
{
    if (!source) return el::INVALID_ELEMENT~;
    Data* data=access(*source)!;
    if (source.registry.app!=app) return gpui::WRONG_APP~;
    if (data.info.busy) return ELEMENT_BUSY~;
    if (data.info.state!=ElementState.PREPARED || data.info.value_type==ManualState) return el::WRONG_PHASE~;
    if (!data.info.has_value) return ELEMENT_EMPTY~;
    return {source.registry,source.token.clone()!};
}
fn ManualElement? AnyElement.into_manual(&self,ManualOptions options)
{
    Data* data=access(*self)!;
    if (self.registry.app.global_mutating) return gpui::GLOBAL_BUSY~;
    options=options.canonical()!;
    AnyElement pin=manual_pin(self,self.registry.app)!; defer pin.dispose();
    ManualState* state=mem::new(ManualState); defer catch mem::free(state);
    state.tree.init(self.registry.app)!; defer catch state.tree.close()!!;
    state.options=options;
    Description* copy=description(self.registry,el::box((el::Key)1,0).column(0,0))!; defer catch drop_description(copy);
    AnyElement owner=register_value(self.registry,ManualState,copy,state,{.attach=&refuse_manual_attach,.drop_value=&drop_manual,.free_box=&free_manual})!;
    state.source=pin.take();
    // A fresh explicit lease owns the source; previous assignment aliases expire.
    self.token.release()!!; *self={};
    return {owner.registry,owner.token};
}
fn ManualElement ManualElement.take(&self) { ManualElement result=*self; *self={}; return result; }
fn void? ManualElement.release(&self)
{ (void)manual_data(*self)!; self.token.release()!; *self={}; }
fn void ManualElement.dispose(&self) { if (self.registry) self.release()!!; }
fn ManualInfo? ManualElement.info(self)
{
    Data* data=manual_data(self,false)!; ManualState* state=data.payload;
    return {state.phase,state.layout,state.size,state.bounds,state.computations,data.info.busy,state.has_layout,state.committed,state.error};
}
fn Data*? begin_manual(ManualElement owner) @private
{ Data* data=manual_data(owner)!; data.info.busy=true; data.operation=Operation.ATTACH; return data; }
fn void end_manual(Data* data) @private { data.info.busy=false; data.operation=Operation.NONE; }
fn void fail_manual(ManualState* state,fault error) @private
{
    if (state.frame.tree && state.tree.state.active) el::abort(state.frame);
    state.source.dispose(); state.phase=ManualPhase.FAILED; state.error=error;
}
fn void? do_request(ManualState* state) @private
{
    state.tree.state.device_scale=state.options.scale;
    state.frame=el::begin(&state.tree,state.options.viewport,el::box((el::Key)1,0).column(0,0))!;
    state.root=state.source.attach(state.frame,state.frame.root()!)!;
    el::prepare_customs(state.tree.state)!;
    state.layout={state.tree.identity,state.frame.epoch,state.root.index+1};
    state.phase=ManualPhase.REQUESTED;
}
fn bool same_space(ly::SpaceSize a,ly::SpaceSize b) @private
{ return a.width.kind==b.width.kind && a.height.kind==b.height.kind && a.width.pixels==b.width.pixels && a.height.pixels==b.height.pixels; }
fn void? do_layout(ManualState* state,ly::SpaceSize available) @private
{
    if (state.phase==ManualPhase.PREPARED) do_request(state)!;
    if (state.has_layout && same_space(state.available,available)) return;
    if (state.computations==uint::max) return el::GENERATION_EXHAUSTED~;
    state.size=el::manual_layout_root(state.frame,state.root,available)!;
    state.available=available; state.has_layout=true; state.computations++;
    state.bounds=state.tree.state.nodes[state.root.index].layout_bounds;
    state.phase=ManualPhase.LAYOUT;
}
fn bool layout_phase(ManualPhase phase) @private => phase==ManualPhase.PREPARED || phase==ManualPhase.REQUESTED || phase==ManualPhase.LAYOUT;
fn void? validate_origin(ManualPoint origin) @private
{ if (!math::is_finite(origin.x) || !math::is_finite(origin.y) || math::abs(origin.x)>1000000 || math::abs(origin.y)>1000000) return INVALID_MANUAL_OPTIONS~; }
fn void? do_prepaint(ManualState* state,ManualPoint origin) @private
{
    el::apply_manual_offset(state.frame,origin);
    state.frame.prepaint()!;
    state.bounds=state.tree.state.nodes[state.root.index].bounds;
    state.phase=ManualPhase.PREPAINTED;
}
fn void? do_paint(ManualState* state) @private { state.frame.paint()!; state.phase=ManualPhase.PAINTED; }
fn void? do_commit(ManualState* state) @private
{ state.frame.commit()!; state.phase=ManualPhase.COMMITTED; state.committed=true; state.committed_bounds=state.bounds; }
fn ManualLayoutId? ManualElement.request_layout(self)
{
    Data* data=begin_manual(self)!; defer end_manual(data); ManualState* state=data.payload;
    if (state.phase!=ManualPhase.PREPARED) return el::WRONG_PHASE~;
    if (catch err=do_request(state)) { fail_manual(state,err); return err~; }
    return state.layout;
}
fn ly::Size? ManualElement.layout_as_root(self,ly::SpaceSize available)
{
    Data* data=begin_manual(self)!; defer end_manual(data); ManualState* state=data.payload;
    if (!layout_phase(state.phase)) return el::WRONG_PHASE~;
    available.validate()!;
    if (catch err=do_layout(state,available)) { fail_manual(state,err); return err~; }
    return state.size;
}
fn ui::Rect? ManualElement.layout_bounds(self,ManualLayoutId layout)
{
    ManualState* state=manual_data(self,false)!.payload;
    if (layout.tree!=state.tree.identity || layout.epoch!=state.layout.epoch || layout.node!=state.layout.node || !layout.node) return STALE_MANUAL_LAYOUT~;
    if (!state.has_layout || state.phase==ManualPhase.FAILED) return el::WRONG_PHASE~;
    return state.bounds;
}
fn void? ManualElement.prepaint_at(self,ManualPoint origin)
{
    Data* data=begin_manual(self)!; defer end_manual(data); ManualState* state=data.payload;
    if (state.phase!=ManualPhase.LAYOUT) return el::WRONG_PHASE~;
    el::preflight_manual_offset(state.frame,origin)!;
    if (catch err=do_prepaint(state,origin)) { fail_manual(state,err); return err~; }
}
fn void? ManualElement.prepaint_as_root(self,ManualPoint origin,ly::SpaceSize available)
{
    Data* data=begin_manual(self)!; defer end_manual(data); ManualState* state=data.payload;
    if (!layout_phase(state.phase)) return el::WRONG_PHASE~;
    available.validate()!; validate_origin(origin)!;
    if (catch err=do_layout(state,available)) { fail_manual(state,err); return err~; }
    el::preflight_manual_offset(state.frame,origin)!;
    if (catch err=do_prepaint(state,origin)) { fail_manual(state,err); return err~; }
}
fn void? ManualElement.paint(self)
{
    Data* data=begin_manual(self)!; defer end_manual(data); ManualState* state=data.payload;
    if (state.phase!=ManualPhase.PREPAINTED) return el::WRONG_PHASE~;
    if (catch err=do_paint(state)) { fail_manual(state,err); return err~; }
}
fn void? ManualElement.commit(self)
{
    Data* data=begin_manual(self)!; defer end_manual(data); ManualState* state=data.payload;
    if (state.phase!=ManualPhase.PAINTED) return el::WRONG_PHASE~;
    if (catch err=do_commit(state)) { fail_manual(state,err); return err~; }
}
fn ui::Rect? ManualElement.draw(self,ManualPoint origin,ly::SpaceSize available)
{
    Data* data=begin_manual(self)!; defer end_manual(data); ManualState* state=data.payload;
    if (!layout_phase(state.phase)) return el::WRONG_PHASE~;
    available.validate()!; validate_origin(origin)!;
    if (catch err=do_layout(state,available)) { fail_manual(state,err); return err~; }
    el::preflight_manual_offset(state.frame,origin)!;
    if (catch err=do_prepaint(state,origin)) { fail_manual(state,err); return err~; }
    if (catch err=do_paint(state)) { fail_manual(state,err); return err~; }
    if (catch err=do_commit(state)) { fail_manual(state,err); return err~; }
    return state.bounds;
}
fn void? ManualElement.replace(self,AnyElement* source)
{
    Data* data=begin_manual(self)!; defer end_manual(data); ManualState* state=data.payload;
    if (state.phase!=ManualPhase.PREPARED && state.phase!=ManualPhase.COMMITTED && state.phase!=ManualPhase.FAILED) return el::WRONG_PHASE~;
    AnyElement pin=manual_pin(source,self.registry.app)!; defer pin.dispose();
    AnyElement previous=state.source; state.source=pin.take();
    source.token.release()!!; *source={};
    state.phase=ManualPhase.PREPARED; state.has_layout=false; state.layout={}; state.available={};
    state.size={}; state.bounds={}; state.computations=0; state.error={};
    previous.dispose();
}
fn void? ManualElement.configure(self,ManualOptions options)
{
    Data* data=begin_manual(self)!; defer end_manual(data); ManualState* state=data.payload;
    if (state.phase!=ManualPhase.PREPARED && state.phase!=ManualPhase.COMMITTED && state.phase!=ManualPhase.FAILED) return el::WRONG_PHASE~;
    state.options=options.canonical()!;
}
fn el::Tree*? manual_output(ManualElement owner) @private
{
    Data* data=manual_data(owner)!; ManualState* state=data.payload;
    if (!state.committed) return MANUAL_NOT_COMMITTED~;
    return &state.tree;
}
fn gpu::Quad[]? ManualElement.quads(self) => manual_output(self)!.quads();
fn char[]? ManualElement.text_pixels(self) => manual_output(self)!.text_pixels();
fn char[]? ManualElement.image_pixels(self) => manual_output(self)!.image_pixels();
// Borrowed until the next successful manual commit or final release.
fn image::Page[]? ManualElement.image_pages(self) => manual_output(self)!.image_pages();
fn el::Hit? ManualElement.hit(self,float x,float y) => manual_output(self)!.hit(x,y);
fn ui::Rect? ManualElement.committed_bounds(self)
{
    (void)manual_output(self)!; return ((ManualState*)manual_data(self,false)!.payload).committed_bounds;
}

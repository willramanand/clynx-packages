module testing;
import ui::windows @public,ui::elements @public,ui,gpu,input,gpui;
alias windows=module ui::windows;
alias el=module ui::elements;
struct Inspection @private {State* state;windows::Context scope;el::Tree* tree;}
fn Inspection? begin_inspection(Visual visual) @private
{
    State* state=visual_state(visual)!;state.busy=true;defer catch state.busy=false;
    windows::Context scope=windows::begin_context(visual.window,&state.app)!;
    return {state,scope,&windows::context_data(scope)!.tree};
}
fn void end_inspection(Inspection inspection) @private
{windows::end_context(inspection.scope);inspection.state.busy=false;}
fn el::ElementId? Visual.find(self,el::Key[] path)
{Inspection read=begin_inspection(self)!;defer end_inspection(read);return read.tree.find(path);}
fn el::Hit? Visual.hit(self,float x,float y)
{Inspection read=begin_inspection(self)!;defer end_inspection(read);return read.tree.hit(x,y);}
fn el::ElementId? Visual.focused(self)
{Inspection read=begin_inspection(self)!;defer end_inspection(read);return read.tree.focused();}
fn ui::Rect? Visual.caret(self,el::ElementId id)
{Inspection read=begin_inspection(self)!;defer end_inspection(read);return read.tree.text_caret(id);}
fn ulong? Visual.activations(self,el::ElementId id)
{Inspection read=begin_inspection(self)!;defer end_inspection(read);return read.tree.activations(id);}
fn windows::Info? Visual.info(self){(void)visual_state(self)!;return self.window.info();}
fn Geometry? Visual.geometry(self,el::ElementId id)
{
    Inspection read=begin_inspection(self)!;defer end_inspection(read);
    (void)el::resolve(read.tree,id)!;
    el::State* tree=el::validate_tree(read.tree)!;
    WindowCache* cache=&read.state.cache[self.window.id.slot-1];
    if(!cache.id.equals(self.window.id) || !cache.epoch || cache.epoch!=tree.committed_epoch)return STALE_INSPECTION~;
    foreach(node:cache.nodes[:cache.count])if(node.id.equals(id))return node;
    return el::STALE_ELEMENT~;
}
fn usz? Visual.copy_text(self,el::ElementId id,char[] output)
{
    Inspection read=begin_inspection(self)!;defer end_inspection(read);
    String text=read.tree.text_value(id)!;if(output.len<text.len)return gpui::CAPACITY~;
    foreach(i,byte:text)output[i]=byte;return text.len;
}
fn SceneInfo? Visual.scene_info(self)
{
    Inspection read=begin_inspection(self)!;defer end_inspection(read);
    usz image_bytes=(usz)read.tree.image_pixels()!.len;
    foreach(page:read.tree.image_pages()!)image_bytes+=(usz)page.pixels.len;
    return {el::validate_tree(read.tree)!.committed_epoch,(uint)read.tree.quads()!.len,read.tree.text_pixels()!.len,image_bytes};
}
fn uint? Visual.copy_quads(self,gpu::Quad[] output)
{
    Inspection read=begin_inspection(self)!;defer end_inspection(read);
    gpu::Quad[] source=read.tree.quads()!;if(output.len<source.len)return gpui::CAPACITY~;
    foreach(i,value:source)output[i]=value;return (uint)source.len;
}
fn void? Visual.resize(self,ui::Rect bounds)
{State* state=visual_state(self)!;state.busy=true;defer state.busy=false;self.window.set_bounds(bounds)!;}
fn ui::Action? Visual.dispatch(self,input::Event event)
{
    if(!event.valid())return input::INVALID_EVENT~;
    Inspection read=begin_inspection(self)!;defer end_inspection(read);
    if(read.state.events==ulong::max)return gpui::GENERATION_EXHAUSTED~;
    ui::Action action=read.tree.dispatch(event)!;read.state.events++;self.window.refresh()!;return action;
}
fn ui::Action? Visual.click(self,float x,float y,input::Modifiers modifiers=(input::Modifiers)0)
{
    (void)self.dispatch({.kind=input::Kind.PRESS,.x=x,.y=y,.modifiers=modifiers,.button=input::MouseButton.LEFT,.click_count=1})!;
    (void)self.context.run_until_parked()!;
    ui::Action action=self.dispatch({.kind=input::Kind.RELEASE,.x=x,.y=y,.modifiers=modifiers,.button=input::MouseButton.LEFT,.click_count=1})!;
    (void)self.context.run_until_parked()!;return action;
}

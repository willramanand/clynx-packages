// Original C3 adaptation of Element phase-state ownership. Reference: pinned
// crates/gpui/src/element.rs, c9ec80acfa97f33def66f5361b22015871960aa3.
module ui::elements;
import ui, ui::layout,gpui @public;
import ui::path, image, text;
excuse { CUSTOM_INVALID, CUSTOM_FAILED, STALE_CUSTOM_SCOPE }
enum CustomStep { REQUEST, MEASURE, POST_LAYOUT, PREPAINT, PAINT, DROP }
struct CustomContext { Frame frame; ulong serial; uint index; CustomStep step; uint compose_depth; }
alias CustomRequest @private = fn void?(void* payload, CustomContext context, ui::layout::Size* intrinsic);
alias CustomMeasure @private = fn ui::layout::Size?(void* payload, CustomContext context, ui::layout::Measurement input);
alias CustomPhase @private = fn void?(void* payload, CustomContext context);
alias CustomDrop @private = fn void(void* payload);
struct CustomRecord @private
{
    void* payload;
    CustomRequest request;
    CustomMeasure measure;
    CustomPhase prepaint;
    CustomPhase paint;
    CustomPhase post_layout;
    CustomDrop drop;
    ui::layout::Size intrinsic;
    bool requested, post_laid_out, prepainted, painted;
}
fn NodeData*? custom_scope(CustomContext context) @private
{
    State* state=validate_frame(context.frame)!;
    if (state.compose_depth != context.compose_depth || !state.custom_busy || state.custom_serial != context.serial || state.custom_node != context.index ||
        state.custom_step != context.step || context.index >= state.node_count) return STALE_CUSTOM_SCOPE~;
    return &state.nodes[context.index];
}
fn CustomContext? begin_custom(State* state, uint index, CustomStep step) @private
{
    if (state.custom_busy) return WRONG_PHASE~;
    if (state.custom_failed) return CUSTOM_FAILED~;
    if (state.custom_serial == ulong::max) return GENERATION_EXHAUSTED~;
    state.custom_serial++; state.custom_node=index; state.custom_step=step; state.custom_busy=true;
    return {{state.owner,state.epoch},state.custom_serial,index,step,state.compose_depth};
}
fn ui::Rect? CustomContext.bounds(self)
{
    NodeData* node=custom_scope(self)!;
    if (self.step != CustomStep.POST_LAYOUT && self.step != CustomStep.PREPAINT && self.step != CustomStep.PAINT) return WRONG_PHASE~;
    return node.bounds;
}
fn ElementId? CustomContext.id(self)
{
    NodeData* node=custom_scope(self)!;
    if (self.step != CustomStep.PREPAINT && self.step != CustomStep.PAINT) return WRONG_PHASE~;
    return node.id;
}
fn bool? CustomContext.is_measurement(self) { (void)custom_scope(self)!; return self.frame.tree.state.measurement; }
// Bounds/primitives remain logical; physical GlyphScene callers use this scale.
fn float? CustomContext.scale(self) { (void)custom_scope(self)!; return self.frame.tree.state.device_scale; }
fn ui::Rect? CustomContext.child_bounds(self, Node child)
{
    NodeData* parent=custom_scope(self)!;
    if (self.step != CustomStep.PREPAINT && self.step != CustomStep.PAINT) return WRONG_PHASE~;
    NodeData* node=validate_node(self.frame,child)!;
    if (!path_ancestor(&parent.path,&node.path)) return CUSTOM_INVALID~;
    return node.bounds;
}
fn ComposeContext? begin_custom_children(CustomContext context) @private
{
    (void)custom_scope(context)!;
    if (context.step != CustomStep.REQUEST && context.step != CustomStep.POST_LAYOUT) return WRONG_PHASE~;
    State* state=context.frame.tree.state;
    if (state.compose_depth == DEPTH) return CAPACITY~;
    if (state.compose_serial == ulong::max) return GENERATION_EXHAUSTED~;
    ulong serial=++state.compose_serial;
    state.compose_stack[state.compose_depth++]={serial,context.index};
    state.custom_busy=false;
    return {context.frame,serial,state.compose_depth};
}
fn void end_custom_children(CustomContext context, ComposeContext builder) @private
{
    end_composition(builder)!!;
    State* state=validate_frame(context.frame)!!;
    state.custom_busy=true;
}
macro void? CustomContext.@children(self; @body(ComposeContext builder))
{
    ComposeContext builder=begin_custom_children(self)!;
    defer end_custom_children(self,builder);
    defer catch validate_frame(self.frame)!!.custom_failed=true;
    @body(builder);
}
fn void? CustomContext.quad(self, ui::Rect local, ui::Color color)
{
    NodeData* node=custom_scope(self)!;
    if (self.step != CustomStep.PAINT) return WRONG_PHASE~;
    if (!finite_rect(local) || !finite_color(color)) return CUSTOM_INVALID~;
    local.x+=node.bounds.x; local.y+=node.bounds.y;
    self.frame.tree.state.staging.quad(local,color)!;
}
fn void? CustomContext.rounded(self, ui::Rect local, ui::Color color, float radius, float stroke=0)
{
    NodeData* node=custom_scope(self)!;
    if (self.step != CustomStep.PAINT) return WRONG_PHASE~;
    if (!finite_rect(local) || !finite_color(color)) return CUSTOM_INVALID~;
    local.x+=node.bounds.x; local.y+=node.bounds.y;
    self.frame.tree.state.staging.rounded(local,color,radius,stroke)!;
}
fn void? CustomContext.gradient(self,ui::Rect local,ui::LinearGradient gradient,float radius=0,float stroke=0)
{
    NodeData* node=custom_scope(self)!;
    if (self.step != CustomStep.PAINT) return WRONG_PHASE~;
    if (!finite_rect(local) || !gradient.valid()) return CUSTOM_INVALID~;
    local.x+=node.bounds.x; local.y+=node.bounds.y;
    self.frame.tree.state.staging.gradient(local,gradient,radius,stroke)!;
}
fn void? CustomContext.shadow(self,ui::Rect local,ui::BoxShadow shadow,float radius=0)
{
    NodeData* node=custom_scope(self)!;
    if (self.step != CustomStep.PAINT) return WRONG_PHASE~;
    if (!finite_rect(local) || !shadow.valid()) return CUSTOM_INVALID~;
    local.x+=node.bounds.x; local.y+=node.bounds.y;
    self.frame.tree.state.staging.shadow(local,shadow,radius)!;
}
fn void? CustomContext.rounded_corners(self,ui::Rect local,ui::Color color,ui::Corners radii)
{
    NodeData* node=custom_scope(self)!;
    if (self.step != CustomStep.PAINT) return WRONG_PHASE~;
    if (!finite_rect(local) || !finite_color(color) || !radii.valid()) return CUSTOM_INVALID~;
    local.x+=node.bounds.x; local.y+=node.bounds.y;
    self.frame.tree.state.staging.rounded_corners(local,color,radii)!;
}
fn void? CustomContext.gradient_corners(self,ui::Rect local,ui::LinearGradient gradient,ui::Corners radii)
{
    NodeData* node=custom_scope(self)!;
    if (self.step != CustomStep.PAINT) return WRONG_PHASE~;
    if (!finite_rect(local) || !gradient.valid() || !radii.valid()) return CUSTOM_INVALID~;
    local.x+=node.bounds.x; local.y+=node.bounds.y;
    self.frame.tree.state.staging.gradient_corners(local,gradient,radii)!;
}
fn void? CustomContext.border(self,ui::Rect local,ui::Color color,ui::BorderWidths widths,ui::Corners radii={},ui::BorderStyle style=ui::BorderStyle.SOLID)
{
    NodeData* node=custom_scope(self)!;
    if (self.step != CustomStep.PAINT) return WRONG_PHASE~;
    if (!finite_rect(local) || !finite_color(color) || !widths.valid() || !radii.valid() || !style.valid()) return CUSTOM_INVALID~;
    local.x+=node.bounds.x; local.y+=node.bounds.y;
    self.frame.tree.state.staging.border(local,color,widths,radii,style)!;
}
fn void? CustomContext.underline(self,float x,float y,float width,text::Decoration style,ui::Color foreground,ui::HorizontalSpan[] exclusions={})
{
    NodeData* node=custom_scope(self)!;
    if (self.step != CustomStep.PAINT) return WRONG_PHASE~;
    if (exclusions.len>ui::UNDERLINE_EXCLUSIONS) return CUSTOM_INVALID~;
    ui::HorizontalSpan[ui::UNDERLINE_EXCLUSIONS] shifted;
    foreach (i,span : exclusions) shifted[i]={span.start+node.bounds.x,span.end+node.bounds.x};
    self.frame.tree.state.staging.underline(x+node.bounds.x,y+node.bounds.y,width,style,foreground,shifted[:exclusions.len])!;
}
fn void? CustomContext.shadow_corners(self,ui::Rect local,ui::BoxShadow shadow,ui::Corners radii)
{
    NodeData* node=custom_scope(self)!;
    if (self.step != CustomStep.PAINT) return WRONG_PHASE~;
    if (!finite_rect(local) || !shadow.valid() || !radii.valid()) return CUSTOM_INVALID~;
    local.x+=node.bounds.x; local.y+=node.bounds.y;
    self.frame.tree.state.staging.shadow_corners(local,shadow,radii)!;
}
fn void? CustomContext.path(self,ui::path::Path path,ui::path::Point origin,ui::Color color)
{
    NodeData* node=custom_scope(self)!;
    if (self.step != CustomStep.PAINT) return WRONG_PHASE~;
    origin.x+=node.bounds.x; origin.y+=node.bounds.y;
    self.frame.tree.state.staging.path(path,origin,color)!;
}
// Borrows a checked image owner for this call; admitted atlas pixels are copied.
fn void? CustomContext.sprite(self,image::Owner owner,ui::Rect local,ui::Color tint={1,1,1,1},ui::SpriteTransform transform={1,0,0,1,0,0},bool grayscale=false,uint frame=0)
{
    NodeData* node=custom_scope(self)!;
    if (self.step != CustomStep.PAINT) return WRONG_PHASE~;
    if (!finite_rect(local) || !finite_color(tint) || !transform.valid()) return CUSTOM_INVALID~;
    if(!transform.is_identity())
    {
        // Apply the caller's transform locally, then translate to this node.
        transform.dx+=node.bounds.x-transform.m11*node.bounds.x-transform.m12*node.bounds.y;
        transform.dy+=node.bounds.y-transform.m21*node.bounds.x-transform.m22*node.bounds.y;
    }
    local.x+=node.bounds.x; local.y+=node.bounds.y;
    self.frame.tree.state.staging.sprite(owner,local,tint,transform,grayscale,frame)!;
}
fn void drop_customs(State* state) @private
{
    bool busy=state.custom_busy; state.custom_busy=true; defer state.custom_busy=busy;
    state.custom_step=CustomStep.DROP;
    for (uint i=state.node_count;i > 0;i--)
    {
        CustomRecord record=state.nodes[i-1].custom;
        state.nodes[i-1].custom={};
        if (record.payload) record.drop(record.payload);
    }
}
fn void? prepare_customs(State* state) @private
{
    for (uint i=0;i < state.node_count;i++)
    {
        CustomRecord* record=&state.nodes[i].custom;
        if (!record.payload || record.requested) continue;
        CustomContext context=begin_custom(state,i,CustomStep.REQUEST)!;
        defer state.custom_busy=false;
        gpui::DependencyReadObserver observer;bool observed=begin_cache_callback(state,i,&observer)!;
        defer end_cache_callback(state,i,&observer,observed)!!;
        if (catch err=record.request(record.payload,context,&record.intrinsic)) { state.custom_failed=true; return err~; }
        if (state.compose_failed) return COMPOSITION_FAILED~;
        if (state.custom_failed) return CUSTOM_FAILED~;
        if (catch err=record.intrinsic.validate()) { state.custom_failed=true; return err~; }
        record.requested=true;
    }
}
fn ui::layout::Size? measure_custom(State* state, uint index, ui::layout::Measurement input) @private
{
    CustomRecord* record=&state.nodes[index].custom;
    if (!record.requested) return WRONG_PHASE~;
    if (!record.measure) return record.intrinsic;
    CustomContext context=begin_custom(state,index,CustomStep.MEASURE)!;
    defer state.custom_busy=false;
    gpui::DependencyReadObserver observer;bool observed=begin_cache_callback(state,index,&observer)!;
    defer end_cache_callback(state,index,&observer,observed)!!;
    ui::layout::Size? result=record.measure(record.payload,context,input);
    if (catch err=result) { state.custom_failed=true; return err~; }
    if (catch err=result.validate()) { state.custom_failed=true; return err~; }
    return result;
}
fn void? prepaint_customs(State* state) @private
{
    // Decoration construction can relayout existing nodes. Defer phase state
    // until all declared decorations have supplied their final geometry.
    foreach (index,&node : state.nodes[:state.node_count]) if (node_displayed(state,(uint)index) && node.uniform_deco_root && !node.uniform_deco_ready) return;
    for (uint i=0;i < state.node_count;i++)
    {
        CustomRecord* record=&state.nodes[i].custom;
        if (!record.payload || record.prepainted) continue;
        if (!node_displayed(state,i)) continue;
        if (!record.requested) return WRONG_PHASE~;
        CustomContext context=begin_custom(state,i,CustomStep.PREPAINT)!;
        defer state.custom_busy=false;
        gpui::DependencyReadObserver observer;bool observed=begin_cache_callback(state,i,&observer)!;
        defer end_cache_callback(state,i,&observer,observed)!!;
        if (catch err=record.prepaint(record.payload,context)) { state.custom_failed=true; return err~; }
        record.prepainted=true;
    }
}
fn void? paint_custom(State* state, uint index) @private
{
    CustomRecord* record=&state.nodes[index].custom;
    if (!record.payload) return;
    if (!record.prepainted || record.painted) return WRONG_PHASE~;
    CustomContext context=begin_custom(state,index,CustomStep.PAINT)!;
    defer state.custom_busy=false;
    gpui::DependencyReadObserver observer;bool observed=begin_cache_callback(state,index,&observer)!;
    defer end_cache_callback(state,index,&observer,observed)!!;
    if (catch err=record.paint(record.payload,context)) { state.custom_failed=true; return err~; }
    record.painted=true;
}

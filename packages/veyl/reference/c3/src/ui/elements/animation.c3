// AnimationElement/with_animation(s) adapt pinned GPUI elements/animation.rs
// (Zed Industries, Apache-2.0, f0d896f2): AnimationExt 82-116 and
// AnimationElement::request_layout 378-458. The per-id AnimationState is the
// existing ui::animation::Timeline stored through keyed element state; the
// animator maps a copied Element description instead of a Rust element value.
// request_animation_frame and max_fps timers become one committed
// AnimationFrameRequest per tree that the window host turns into a refresh.
module ui::elements;
import gpui, ui::animation, ui::views @public;
alias Animator = fn Element?(Element element, float value, void* context);
alias StagedAnimator = fn Element?(Element element, uint stage, float value, void* context);
// Pinned AnimationState { start, animation_ix } lives in element state; the
// existing Timeline carries start, stage index and the stage list.
struct AnimationState @private { ui::animation::Timeline timeline; }
// Pinned request_animation_frame also notifies the current view so a cached
// view re-renders. Here a running animation marks every enclosing cache build
// volatile: its snapshot is skipped and the next frame renders it again.
fn void mark_animation_cache_volatile(State* state, Node parent) @private
{
    foreach (sink : parent.frame.tree.app.window_sinks)
    {
        if (sink.invalidate != &ui::views::cache_invalidates) continue;
        ui::views::CacheRegistry* registry=sink.state;
        for (ui::views::CacheBuildScope* scope=registry.building;scope;scope=scope.previous)
        {
            if (scope.state != state) continue;
            Path root=state.nodes[scope.root].path;
            Path path=state.nodes[parent.index].path;
            if (path_equals(&root,&path) || path_ancestor(&root,&path)) state.nodes[scope.root].cache.volatile_read=true;
        }
    }
}
fn void sync_animation_stages(ui::animation::Timeline* timeline, ui::animation::Animation[] stages) @private
{
    // Pinned re-reads self.animations each frame while keeping start/index.
    foreach (i,stage : stages) timeline.stages[i]=stage;
    timeline.count=(uint)stages.len;
    if (timeline.index >= timeline.count) timeline.index=timeline.count-1;
}
// Samples the animation state keyed by parent node path + id. Reduced motion
// renders the final stage statically like pinned. A running animation drafts a
// frame request that is published when this frame commits.
fn ui::animation::Sample? Frame.sample_animation(self, Node parent, StateKey id, ui::animation::Animation[] stages)
{
    State* state=validate_frame(self)!;
    if (!stages.len || stages.len > ui::animation::STAGE_LIMIT) return ui::animation::INVALID_ANIMATION~;
    ui::animation::Animation[ui::animation::STAGE_LIMIT] canonical;
    foreach (i,stage : stages) canonical[i]=stage.canonical()!;
    gpui::App* app=self.tree.app;
    gpui::FrameScheduler scheduler=app.frame_scheduler()!;
    // Not App.now(): that marks every enclosing cache build volatile for good.
    // A running animation marks them itself below, so a completed one lets its
    // cached view hit again.
    if (!app.clock) return gpui::INVALID_CALLBACK~;
    ulong now=app.clock();
    ulong epoch=scheduler.epoch_ms()!;
    bool reduce=scheduler.reduce_motion()!;
    ui::animation::Sample result;
    self.@with_element_state(parent,id,AnimationState,(AnimationState){}; AnimationState* animation, bool fresh)
    {
        ui::animation::Timeline* timeline=&animation.timeline;
        if (!timeline.initialized) { timeline.init(canonical[:stages.len],now,epoch)!; }
        else { sync_animation_stages(timeline,canonical[:stages.len]); }
        result=timeline.sample(now,reduce)!;
    }!;
    if (result.needs_frame)
    {
        request_animation_frame_draft(state,self.epoch,result.wait_ms);
        mark_animation_cache_volatile(state,parent);
    }
    return result;
}
// Pinned with_animation: one stage, animator(element, eased value).
fn Node? Frame.with_animation(self, Node parent, StateKey id, Element element, ui::animation::Animation stage, Animator animator, void* context=null)
{
    if (!animator) return INVALID_ELEMENT~;
    ui::animation::Animation[1] stages={stage};
    ui::animation::Sample sample=self.sample_animation(parent,id,stages[..])!;
    return self.add(parent,animator(element,sample.value,context)!);
}
// Pinned with_animations: chained stages, animator(element, stage, eased value).
fn Node? Frame.with_animations(self, Node parent, StateKey id, Element element, ui::animation::Animation[] stages, StagedAnimator animator, void* context=null)
{
    if (!animator) return INVALID_ELEMENT~;
    ui::animation::Sample sample=self.sample_animation(parent,id,stages)!;
    return self.add(parent,animator(element,sample.stage,sample.value,context)!);
}

module ui::processor <TargetType,PayloadType,EventType,ResultType>;
import gpui @public,gpui::entity @public,ui::windows @public;
// Reuses the caller's active checked Window scope. The originating Context
// supplies the retained target, not a fixed Window or a root-only restriction.
fn ResultType? Processor.invoke_scoped(self,EventType event,windows::Context window,gpui::App* app)
{
    Data* data=processor_data(self)!;Registry* registry=self.registry;
    gpui::validate_app(app)!;
    if(registry.app!=app || window.app()! != app)return gpui::WRONG_APP~;
    if(registry.running || registry.cleanup)return PROCESSOR_BUSY~;
    if(app.global_mutating)return gpui::GLOBAL_BUSY~;
    if(registry.serial==ulong::max)return gpui::GENERATION_EXHAUSTED~;
    Processor pin=self.clone()!;defer pin.dispose();
    registry.running=data;registry.serial++;defer registry.running=null;
    entity::Context{TargetType} model=entity::begin{TargetType}(data.target,app,true)!;
    defer entity::finish{TargetType}(&model)!!;
    return data.callback({{registry,registry.serial}},model,event,window);
}
// Opens and closes an internal Window scope even when callback invocation faults.
// Result values are returned directly; callers explicitly manage owned results.
fn ResultType? Processor.invoke(self,EventType event,windows::AnyWindowHandle window,gpui::App* app)
{
    (void)processor_data(self)!;gpui::validate_app(app)!;
    if(self.registry.app!=app)return gpui::WRONG_APP~;
    if(self.registry.running || self.registry.cleanup)return PROCESSOR_BUSY~;
    if(app.global_mutating)return gpui::GLOBAL_BUSY~;
    windows::Context context=windows::begin_context(window,app)!;defer windows::end_context(context);
    return self.invoke_scoped(event,context,app);
}

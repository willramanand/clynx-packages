// Scoped C3 adaptation of pinned GPUI VisualContext (gpui.rs/async_context.rs).
// Zed Industries, Apache-2.0. No Rust reference or associated Result emulation.
module ui::visual_context <Type>;
import gpui @public, gpui::entity @public, gpui::app_context @public;
import ui::windows @public, ui::view @public, ui::views @public;
alias entity=module gpui::entity;
alias windows=module ui::windows;
alias view=module ui::view;
alias views=module ui::views;
alias common=module gpui::app_context;
alias Entity=entity::Entity{Type};
alias Store=entity::Store{Type};
alias Context=entity::Context{Type};
alias Construction=entity::Construction{Type};
alias Reservation=entity::Reservation{Type};
macro windows::AssociatedScope? associated_scope(origin) @private
{
    var value=origin;
    $if $Typeof(value)==windows::Context:
        return windows::reuse_associated_scope(value);
    $else
        $assert $Typeof(value)==windows::VisualOrigin : "Visual operation requires a checked window Context or VisualOrigin";
        return windows::open_associated_scope(value);
    $endif
}
macro windows::AnyWindowHandle? window_handle(origin)
{
    var value=origin;
    $assert $Typeof(value)==windows::Context || $Typeof(value)==windows::VisualOrigin : "Visual origin has no associated window";
    return value.window_handle();
}
macro void? @update_window_entity(origin,Entity target; @body(Context model,windows::Context window))
{
    var value=origin;
    $assert $Typeof(value)==windows::Context || $Typeof(value)==windows::VisualOrigin : "Visual origin has no associated window";
    gpui::App* app=value.app()!;
    gpui::EntityId id=target.id(app)!;
    Entity owner=target.clone()!; defer owner.release()!!;
    windows::AnyWindowHandle selected=windows::current_window_target(app,gpui::lookup_current_window(app,id)!);
    if (!selected.registry) return windows::NO_CURRENT_WINDOW~;
    windows::Context window=windows::begin_context(selected,app)!; defer windows::end_context(window);
    owner.@update(app; Context model) { @body(model,window); }!;
}
macro Entity? @new_window_entity(origin,Store* store,Type* source; @body(Construction model,windows::Context window))
{
    windows::AssociatedScope scope=associated_scope(origin)!; defer windows::end_associated_scope(&scope);
    gpui::App* app=scope.context.app()!;
    return common::@new{Type}(app,store,source; Construction model) { @body(model,scope.context); };
}
macro Entity? @replace_root_view(origin,Store* store,Type* source,view::RenderFn{Type} render; @body(Construction model,windows::Context window))
{
    windows::AssociatedScope scope=associated_scope(origin)!; defer windows::end_associated_scope(&scope);
    gpui::App* app=scope.context.app()!;
    Store* target=common::checked_store{Type}(app,store)!;
    entity::admit_source{Type}(target,source)!;
    views::Registry* registry=windows::root_stage_registry(scope.context)!;
    Reservation reservation=target.reserve()!;
    defer if (reservation.store) reservation.cancel()!!;
    entity::CreationStage{Type} creation=entity::prepare_creation{Type}(reservation)!;
    defer entity::cancel_creation{Type}(&creation);
    views::AnyView staged=view::stage_reserved_root{Type}(registry,reservation,render)!;
    defer staged.dispose();
    Entity result=reservation.@construct(source; Construction model)
    {
        @body(model,scope.context);
        // Callback effects may replace the prior root independently. Recheck
        // its current owner before the candidate's no-fail install boundary.
        (void)windows::root_stage_registry(scope.context)!;
    }!;
    windows::install_staged_root(scope.context,&staged);
    entity::publish_creation{Type}(&creation);
    return result;
}
macro gpui::WeakFocusHandle? focus_projection(Context model) @private
{
    $assert $defined(Type.focus_handle_weak) : "Focusable state requires focus_handle_weak(&self) returning a checked WeakFocusHandle";
    return entity::scoped_data{Type}(model)!.value.focus_handle_weak();
}
macro void? focus(origin,Entity target)
{
    windows::AssociatedScope scope=associated_scope(origin)!; defer windows::end_associated_scope(&scope);
    gpui::App* app=scope.context.app()!;
    gpui::FocusHandle selected; defer selected.dispose();
    target.@read(app; Context model)
    {
        gpui::WeakFocusHandle weak=focus_projection(model)!;
        if (weak.app!=app || weak.app_identity!=app.identity) return gpui::WRONG_APP~;
        selected=weak.upgrade()!;
    }!;
    windows::focus_associated(scope.context,selected)!;
}

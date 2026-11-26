// Private pre-admission for VisualContext root construction; explicit C3 owners.
module ui::view <Type>;
import gpui @public, gpui::entity @public, ui::views @public, ui::elements @public;
alias erased=module ui::views;
alias entity=module gpui::entity;
alias el=module ui::elements;
fn erased::AnyView? stage_reserved_root(erased::Registry* registry,entity::Reservation{Type} reservation,RenderFn render) @private
{
    erased::registry_ok(registry)!;
    if (!render) return el::INVALID_VIEW~;
    entity::Entity{Type} borrowed={reservation.store,reservation.pin};
    entity::Entity{Type} owner=borrowed.clone()!;
    defer if (owner.store) owner.release()!!;
    View view=adopt(registry.app,&owner,render)!; defer view.dispose();
    return erase(registry,&view);
}

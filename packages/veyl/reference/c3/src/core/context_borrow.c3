// Handwritten common checked-origin adapter. No durable borrow is introduced.
module gpui::app_context <Type>;
import gpui @public, gpui::entity @public;

macro void? @as_mut(origin, entity::Entity{Type} target; @body(entity::MutableBorrow{Type} value))
{
    gpui::App* app = origin_app(origin)!;
    entity::Entity{Type} checked_target = target;
    checked_target.@as_mut(app; entity::MutableBorrow{Type} value) { @body(value); }!;
}

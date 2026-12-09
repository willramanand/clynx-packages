// Eager C3 cleanup on fixed Window retirement. Dynamic Context registrations
// leave lifecycle_route empty and retain their existing current-window policy.
module ui::windows;
import gpui @public;
fn void retire_fixed_observers(gpui::App* app,gpui::WindowRoute route) @private
{
    for(uint i=0;i<gpui::LIMIT;i++)
    {
        gpui::ObserverSlot* slot=&app.observers[i];
        if(slot.state && (slot.kind==gpui::EffectKind.ENTITY || slot.kind==gpui::EffectKind.EVENT) && gpui::same_window_route(slot.lifecycle_route,route))gpui::cancel_slot(app,i);
    }
}

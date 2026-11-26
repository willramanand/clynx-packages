// Focus listener delivery is postcommit: faults cannot undo a presented bank.
// Pending registrations use App's existing generation-stamped ACTIVATE effects.
module ui::windows;
import gpui @public;
fn void? deliver_committed_focus(AnyWindowHandle handle,gpui::FocusSnapshot previous) @private
{
    Record* record=access(handle)!;gpui::App* app=handle.registry.app;
    gpui::FocusSnapshot current=record.tree.state.committed_focus_snapshot;
    if(previous.active==current.active && gpui::same_focus_path(&previous.path,&current.path))return;
    gpui::FocusPath old_visible=previous.active?previous.path:(gpui::FocusPath){};
    gpui::FocusPath new_visible=current.active?current.path:(gpui::FocusPath){};
    uint[gpui::LIMIT] indices;ulong[gpui::LIMIT] generations,orders;uint count=0;
    gpui::WindowRoute route=window_route(handle);
    foreach(i,slot:app.observers)
    {
        if(!slot.active||slot.kind!=gpui::EffectKind.WINDOW_FOCUS||!gpui::same_window_route(slot.lifecycle_route,route))continue;
        uint at=count++;while(at && orders[at-1]>slot.order){indices[at]=indices[at-1];generations[at]=generations[at-1];orders[at]=orders[at-1];at--;}
        indices[at]=(uint)i;generations[at]=slot.generation;orders[at]=slot.order;
    }
    record.focus_dispatching=true;record.lost_focus=previous.path;
    bool flushing=app.flushing;app.flushing=true;
    bool modal=record.modal_updates;if(record.modal_active)record.modal_updates=true;
    defer {record.focus_dispatching=false;record.focus_lost=false;record.lost_focus={};app.flushing=flushing;record.modal_updates=modal;}
    fault first;
    // Source lost listeners precede ordinary leaf/subtree listeners.
    for(uint pass=0;pass<2;pass++)for(uint at=0;at<count;at++)
    {
        gpui::ObserverSlot* slot=&app.observers[indices[at]];
        if(!slot.active||slot.generation!=generations[at]||!slot.state)continue;
        bool lost=slot.focus_kind==gpui::FocusChangeKind.LOST;if(lost!=(pass==0))continue;
        gpui::FocusPath* a=lost?&previous.path:&old_visible;gpui::FocusPath* b=lost?&current.path:&new_visible;
        if(!gpui::focus_matches(slot.focus_kind,slot.focus_watch,a,b))continue;
        record.focus_lost=lost;slot.running=true;
        gpui::FocusChange change={slot.focus_kind,*a,*b,a.leaf};
        if(catch error=slot.focus_deliver(slot.state,app,change)){if(!first)first=error;}
        slot.running=false;if(!slot.active)gpui::cancel_slot(app,indices[at]);record.focus_lost=false;
    }
    if(first)return first~;
}

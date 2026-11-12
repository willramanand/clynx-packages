module ui::elements;
import gpui;
fn gpui::FocusInfo tab_info(State* state,ElementId id) @private
{
    foreach (entry : state.tracked_focus[:state.tracked_focus_count]) if (entry.id.equals(id)) return entry.owner.info()!!;
    return {0,true};
}
fn void tab_scope_focus(State* state,bool reverse) @private
{
    if(state.focus_disabled)return;
    ElementId[LIMIT] choices; int[LIMIT] indices; bool[LIMIT] stops; uint count=0;
    foreach (entry : state.focus_entries[:state.focus_count])
    {
        if (!focus_allowed(state,entry.id)) continue;
        gpui::FocusInfo info=tab_info(state,entry.id); uint target=count++;
        // Stable signed order includes non-stops as positional anchors.
        while (target && indices[target-1]>info.tab_index)
        { choices[target]=choices[target-1]; indices[target]=indices[target-1]; stops[target]=stops[target-1]; target--; }
        choices[target]=entry.id; indices[target]=info.tab_index; stops[target]=info.tab_stop;
    }
    uint current=count;
    foreach (i,id : choices[:count]) if (id.equals(state.focused)) { current=(uint)i; break; }
    for (uint step=0;step<count;step++)
    {
        uint index;
        if (current==count) { index=reverse ? count-1-step : step; }
        else { index=reverse ? (current+count-1-step)%count : (current+1+step)%count; }
        if (stops[index]) { focus_boundary(state,choices[index]); return; }
    }
    // No reachable stop preserves programmatic/non-stop logical focus, as in
    // the pinned window focus_next/prev contract. Still retire held input.
    retire_chords(state); cancel_held(state);
}

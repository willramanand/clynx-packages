// Committed paint-time tab paths, adapted from pinned GPUI tab_stop.rs.
module ui::elements;
import gpui;
fn void tab_scope_focus(State* state,bool reverse) @private
{
    if(state.focus_disabled)return;
    TabBank* bank=&state.tab_order.banks[state.tab_order.current];
    uint current=bank.count;
    foreach(i,&entry:bank.entries[:bank.count])if(entry.id.equals(state.focused)){current=(uint)i;break;}
    for(uint step=0;step<bank.count;step++)
    {
        uint index;
        if(current==bank.count){index=reverse ? bank.count-1-step:step;}
        else{index=reverse ? (current+bank.count-1-step)%bank.count:(current+1+step)%bank.count;}
        TabEntry* entry=&bank.entries[index];
        if(entry.stop && focus_allowed(state,entry.id)){focus_boundary(state,entry.id);return;}
    }
    retire_chords(state);cancel_held(state);
}

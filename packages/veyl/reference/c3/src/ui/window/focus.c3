// Explicit retained Window focus facade. No automatic focus owner retention.
module ui::windows;
import gpui @public,ui::elements @public;
alias el=module ui::elements;
fn void? Context.focus(self,gpui::FocusHandle focus){Record* record=context_data(self)!;focus.focus(&record.tree)!;self.refresh()!;}
fn void? Context.blur(self){context_data(self)!.tree.blur()!;self.refresh()!;}
fn void? Context.focus_next(self){context_data(self)!.tree.focus_next()!;self.refresh()!;}
fn void? Context.focus_prev(self){context_data(self)!.tree.focus_prev()!;self.refresh()!;}
fn void? Context.disable_focus(self){context_data(self)!.tree.disable_focus()!;self.refresh()!;}
fn gpui::FocusQuery? Context.focused(self)
{Record* record=context_data(self)!;gpui::WeakFocusHandle weak=record.tree.state.logical_focus;return {weak,gpui::focus_weak_alive(weak)};}
fn gpui::FocusQuery? Context.focus_lost_restore_target(self)
{
    Record* record=context_data(self)!;if(!record.focus_lost)return {};
    gpui::FocusPath* old=&record.lost_focus;
    for(uint i=old.count;i>0;i--)
    {
        gpui::WeakFocusHandle weak=old.ancestors[i-1];if(gpui::same_focus_weak(weak,old.leaf)||!gpui::focus_weak_alive(weak))continue;
        el::ElementId id=el::focus_binding(record.tree.state,weak);
        if(el::focus_entry(record.tree.state.focus_entries[:record.tree.state.focus_count],id).id.slot)return {weak,true};
    }
    return {};
}
fn void? AnyWindowHandle.focus(self,gpui::FocusHandle focus){Context c=begin_context(self)!;defer end_context(c);c.focus(focus)!;}
fn void? AnyWindowHandle.blur(self){Context c=begin_context(self)!;defer end_context(c);c.blur()!;}
fn void? AnyWindowHandle.focus_next(self){Context c=begin_context(self)!;defer end_context(c);c.focus_next()!;}
fn void? AnyWindowHandle.focus_prev(self){Context c=begin_context(self)!;defer end_context(c);c.focus_prev()!;}
fn void? AnyWindowHandle.disable_focus(self){Context c=begin_context(self)!;defer end_context(c);c.disable_focus()!;}
fn gpui::FocusQuery? AnyWindowHandle.focused(self){Context c=begin_context(self)!;defer end_context(c);return c.focused();}

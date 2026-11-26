// Scoped immediate action dispatch from a committed owned focus binding.
// Explicit C3 adaptation: not GPUI Window.dispatch_action's deferred request.
module ui::windows;
import gpui @public,ui::elements @public,ui;
alias el=module ui::elements;
macro bool? Context.@dispatch_action_from(self,gpui::FocusHandle focus,ui::Action action; @body(Context window,el::ActionEntry entry,el::ActionRoute* propagation))
{
    Context window=self;Record* record=context_data(window)!;
    return focus.@dispatch_action(&record.tree,action;el::ActionEntry entry,el::ActionRoute* propagation)
    {@body(window,entry,propagation);};
}
macro bool? AnyWindowHandle.@dispatch_action_from(self,gpui::FocusHandle focus,ui::Action action; @body(Context window,el::ActionEntry entry,el::ActionRoute* propagation))
{
    Context context=begin_context(self)!;defer end_context(context);
    return context.@dispatch_action_from(focus,action;Context window,el::ActionEntry entry,el::ActionRoute* propagation)
    {@body(window,entry,propagation);};
}

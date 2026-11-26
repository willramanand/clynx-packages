// AppContext.background_spawn forwarding adapted from pinned GPUI gpui.rs
// and app/async_context.rs, f0d896f2c18a543335eb155f729d36b624695591.
// Zed Industries, Apache-2.0. Typed ownership and origin adapters are C3.
module gpui::app_context_background <InputType, ResultType>;
import gpui @public, gpui::background @public, gpui::tasks @public;
alias background=module gpui::background;
alias Context=background::Context{InputType,ResultType};
alias RunFn=background::RunFn{InputType,ResultType};
alias PollFn=background::PollFn{InputType,ResultType};
alias Task=tasks::Task{ResultType};

// Only the caller's input enters the real worker engine. The checked origin
// is used on the App thread for admission and is never captured by this facade.
macro Task? adopt(origin,InputType* source,RunFn run,gpui::BackgroundPriority priority=gpui::BackgroundPriority.MEDIUM)
{
    gpui::App* app=gpui::context_origin_app(origin)!;
    return background::adopt{InputType,ResultType}(app,source,run,priority);
}
macro Task? adopt_future(origin,InputType* source,PollFn poll,gpui::BackgroundPriority priority=gpui::BackgroundPriority.MEDIUM)
{
    gpui::App* app=gpui::context_origin_app(origin)!;
    return background::adopt_future{InputType,ResultType}(app,source,poll,priority);
}
macro Task? spawn(origin,InputType value,RunFn run,gpui::BackgroundPriority priority=gpui::BackgroundPriority.MEDIUM)
{
    $assert !$defined(InputType.dispose) : "Disposable background input requires explicit adopt or typed operations";
    gpui::App* app=gpui::context_origin_app(origin)!;
    return background::spawn{InputType,ResultType}(app,value,run,priority);
}
macro Task? spawn_future(origin,InputType value,PollFn poll,gpui::BackgroundPriority priority=gpui::BackgroundPriority.MEDIUM)
{
    $assert !$defined(InputType.dispose) : "Disposable background input requires explicit adopt or typed operations";
    gpui::App* app=gpui::context_origin_app(origin)!;
    return background::spawn_future{InputType,ResultType}(app,value,poll,priority);
}

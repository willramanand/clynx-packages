module gpui::observation <SourceType, TargetType>;
import gpui @public, gpui::entity @public;

alias Source = entity::Entity{SourceType};
alias Target = entity::Entity{TargetType};
alias WeakSource = entity::WeakEntity{SourceType};
alias WeakTarget = entity::WeakEntity{TargetType};
alias TargetContext = entity::Context{TargetType};
alias ObserverFn = fn void?(WeakSource subject, TargetContext context);
struct Capture { WeakSource subject; WeakTarget target; ObserverFn callback; }

fn void dispose_capture(void* state) @private { mem::free(state); }

fn void? deliver(void* state, gpui::App* app) @private
{
    Capture* capture = state;
    Source source = capture.subject.upgrade()!;
    defer source.release()!!;
    Target target = capture.target.upgrade()!;
    defer target.release()!!;
    TargetContext context = entity::begin{TargetType}(target, app, true)!;
    defer entity::finish{TargetType}(&context)!!;
    capture.callback(capture.subject, context)!;
}

fn gpui::Subscription? observe(gpui::App* app, Source source, Target target, ObserverFn callback)
{
    if (!callback) return gpui::INVALID_CALLBACK~;
    gpui::EntityId subject_id = source.id(app)!;
    gpui::EntityId target_id = target.id(app)!;
    Capture* capture = mem::new(Capture);
    defer catch mem::free(capture);
    capture.subject = source.downgrade()!;
    capture.target = target.downgrade()!;
    capture.callback = callback;
    return gpui::subscribe(app, subject_id, target_id, capture, &deliver, &dispose_capture);
}

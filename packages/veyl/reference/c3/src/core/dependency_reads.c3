// Nested checked read ranges mirror the existing Window dependency capture.
// Original Window capture/retirement routing stays active throughout.
module gpui;
excuse { STALE_DEPENDENCY_SCOPE }
const DEPENDENCY_SCOPE_LIMIT=16;
struct DependencyReadObserver @private
{
    App* app; DependencyReadObserver* previous; Dependencies reads;
    bool active,failed,changed,volatile_read;
}
fn void? begin_dependency_reads(App* app,DependencyReadObserver* observer) @private
{
    validate_app(app)!;
    if (!observer || observer.active || observer.previous) return STALE_DEPENDENCY_SCOPE~;
    uint depth=0;
    for (DependencyReadObserver* current=app.dependency_reads;current;current=current.previous)
    { if (!current.active || current.app!=app || current==observer) return STALE_DEPENDENCY_SCOPE~; if (++depth==DEPENDENCY_SCOPE_LIMIT) return CAPACITY~; }
    *observer={.app=app,.previous=app.dependency_reads,.active=true}; app.dependency_reads=observer;
}
fn void? end_dependency_reads(App* app,DependencyReadObserver* observer) @private
{
    validate_app(app)!;
    if (!observer || !observer.active || observer.app!=app || app.dependency_reads!=observer) return STALE_DEPENDENCY_SCOPE~;
    app.dependency_reads=observer.previous; observer.previous=null; observer.active=false;
}
fn void? append_dependency(Dependencies* reads,EntityId entity={},typeid global_type={}) @private
{
    if (global_type)
    {
        foreach (value : reads.globals[:reads.global_count]) if (value==global_type) return;
        if (reads.global_count==LIMIT) return CAPACITY~;
        reads.globals[reads.global_count++]=global_type;
    }
    else
    {
        foreach (id : reads.entities[:reads.entity_count]) if (id.equals(entity)) return;
        if (reads.entity_count==LIMIT) return CAPACITY~;
        reads.entities[reads.entity_count++]=entity;
    }
}
fn void? record_dependency_reads(App* app,EntityId entity={},typeid global_type={}) @private
{
    for (DependencyReadObserver* observer=app.dependency_reads;observer;observer=observer.previous)
    {
        if (catch err=append_dependency(&observer.reads,entity,global_type))
        { observer.failed=true; if (app.capture.active) app.capture.failed=true; return err~; }
    }
}
fn void invalidate_dependency_reads(App* app,ChangeKind kind,EntityId entity={},typeid global_type={}) @private
{
    for (DependencyReadObserver* observer=app.dependency_reads;observer;observer=observer.previous)
    { if (matches_dependency(&observer.reads,kind,entity,global_type)) observer.changed=true; }
}
fn void volatile_dependency_reads(App* app) @private
{
    for (DependencyReadObserver* observer=app.dependency_reads;observer;observer=observer.previous) observer.volatile_read=true;
}
fn void? merge_dependencies(Dependencies* target,Dependencies* source) @private
{
    foreach (id : source.entities[:source.entity_count]) append_dependency(target,id)!;
    foreach (value : source.globals[:source.global_count]) append_dependency(target,{},value)!;
}
fn void? restore_dependencies(App* app,Dependencies* source) @private
{
    foreach (id : source.entities[:source.entity_count]) record_dependency(app,id)!;
    foreach (value : source.globals[:source.global_count]) record_dependency(app,{},value)!;
}

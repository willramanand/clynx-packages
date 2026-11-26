// Selected WrappedLineLayout ownership/size contracts adapt pinned GPUI
// line_layout.rs, Zed Industries, Apache-2.0. Explicit C3 child/lease lifetimes
// and copied cluster plans are original integration policy.
module text;
import ownership, ownership::bounded_lease @public;
struct WrappedLineData @private { TextLine original; LineWrapOptions options; WrapPlan plan; float width; }
struct WrappedLineResource @private { WrappedLineData* data; }
fn void WrappedLineResource.dispose(&self)
{
    if (self.data) { self.data.original.dispose(); mem::free(self.data); }
    *self={};
}
alias WrappedLineLeases=bounded_lease::Registry{WrappedLineResource,LINE_OBJECT_CAPACITY,LINE_LEASE_CAPACITY};
alias WrappedLineOwner=bounded_lease::Owner{WrappedLineResource,LINE_OBJECT_CAPACITY,LINE_LEASE_CAPACITY};
alias WrappedLineToken=bounded_lease::Weak{WrappedLineResource,LINE_OBJECT_CAPACITY,LINE_LEASE_CAPACITY};
struct WrappedLine { TextSystem* system; WrappedLineOwner token; }
struct WeakWrappedLine { TextSystem* system; WrappedLineToken token; }
fn WrappedLineData*? wrapped_line_resource(WrappedLine value) @private
{
    if (!value.system) return ownership::STALE_HANDLE~;
    text_system_ok(value.system)!;
    if (value.token.registry!=&value.system.state.wrapped_lines) return ownership::STALE_HANDLE~;
    return bounded_lease::access{WrappedLineResource,LINE_OBJECT_CAPACITY,LINE_LEASE_CAPACITY}(value.token)!.data;
}
fn WrappedLine? TextLine.wrap(self,LineWrapOptions options={}) @noinline
{
    TextLineData* original=line_resource(self)!; options=options.canonical()!;
    if (original.stored) return STORED_LINE_GEOMETRY_UNAVAILABLE~;
    if (original.force_option.enabled) return FORCE_WIDTH_UNSUPPORTED~;
    WrappedLineResource work={mem::new(WrappedLineData)}; bool published=false;
    defer { if (!published) work.dispose(); }
    work.data.options=options;
    if (options.enabled) { work.data.plan=original.snapshot.wrap_plan(options.width,options.max_lines)!; }
    else { work.data.plan.count=1; work.data.plan.rows[0]={0,original.snapshot.count,0,original.snapshot.width}; }
    work.data.width=options.enabled && options.width<original.snapshot.width ? options.width : original.snapshot.width;
    work.data.original=self.clone()!;
    WrappedLineOwner token=self.system.state.wrapped_lines.new(work)!; published=true;
    return {self.system,token};
}
fn WrappedLine? WrappedLine.clone(self)
{ (void)wrapped_line_resource(self)!; return {self.system,self.token.clone()!}; }
fn WrappedLine WrappedLine.take(&self) { WrappedLine value=*self; *self={}; return value; }
fn void? WrappedLine.release(&self)
{ (void)wrapped_line_resource(*self)!; self.token.release()!; *self={}; }
fn void WrappedLine.dispose(&self) { if (self.system) self.release()!!; }
fn WeakWrappedLine? WrappedLine.downgrade(self)
{ (void)wrapped_line_resource(self)!; return {self.system,self.token.downgrade()!}; }
fn WrappedLine? WeakWrappedLine.upgrade(self)
{
    if (!self.system) return ownership::STALE_HANDLE~;
    text_system_ok(self.system)!;
    if (self.token.registry!=&self.system.state.wrapped_lines) return ownership::STALE_HANDLE~;
    return {self.system,self.token.upgrade()!};
}

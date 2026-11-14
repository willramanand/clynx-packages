// Original C3 ownership adaptation; GPUI reference: docs/api-audit.json.
module ui::layout;
import gpui @public, ownership, ownership::lease @public;
import ui::layout::backend @public;
// Mirrors native/layout LIMIT (checked at init: backend ABI node_limit). Covers
// 3 layout nodes per element (node + flow/content pair) at the default tree
// node cap ui::elements::NODE_MAX = 1<<17.
const NODE_LIMIT=1<<19;
// Layout depth, not element depth: an element with both content and children
// lays out as grid -> (flow, content), one extra level per element. 2 x the
// element maximum ui::elements::DEPTH (256) + 1. Mirrors native/layout
// DEPTH_LIMIT (backend ABI field 5).
const DEPTH_LIMIT=2*256+1;
excuse { REGISTRY_CLOSED, INVALID_STYLE, STALE_LAYOUT_ID, LAYOUT_BUSY, INVALID_CHILD,
    CAPACITY, GENERATION_EXHAUSTED, STALE_GEOMETRY, NOT_ROOT, MEASUREMENT_REQUIRED, INVALID_LAYOUT, INVALID_OPTIONS, BACKEND_FAILED, ABI_MISMATCH }
struct Resource @private { Data* data; }
fn void Resource.dispose(&self)
{
    self.data.native_cache.close(); self.data.candidate.close();
    mem::free(self.data.nodes.ptr); mem::free(self.data.children.ptr); mem::free(self.data); *self={};
}
alias Leases=lease::Registry{Resource};
alias Owner=lease::Owner{Resource};
alias WeakToken=lease::Weak{Resource};
struct Registry { Registry* anchor; gpui::App* app; ulong app_identity; Leases leases; bool closed; }
struct Engine { Registry* registry; Owner token; }
struct WeakEngine { Registry* registry; WeakToken token; }
struct LayoutId { ulong owner; ulong epoch; uint index; }
struct Bounds { float x; float y; float width; float height; }
struct BoxEdges { float left,top,right,bottom; }
// Native resolved content insets include padding, border and reserved scrollbars.
struct BoxInsets { BoxEdges content,border; }
struct Info { uint nodes; ulong revision; ulong epoch; bool busy; }
struct Record @private
{
    Style style;
    uint parent;
    uint child_offset;
    uint child_count;
    bool measured;
    Bounds relative;
    Bounds absolute;
    BoxInsets insets;
    ulong computed_revision;
}
struct Data @private
{
    backend::Cache native_cache;
    Candidate candidate;
    ulong identity;
    ulong epoch;
    ulong revision;
    uint count;
    uint edges;
    bool busy;
    // Heap-backed, grown geometrically up to NODE_LIMIT; clear keeps capacity.
    Record[] nodes;
    uint[] children;
}
ulong next_engine_identity=1;
fn void? registry_ok(Registry* registry) @private
{
    if (!registry || !registry.anchor || registry.closed) return REGISTRY_CLOSED~;
    if (registry.anchor != registry) return ownership::REGISTRY_MOVED~;
    gpui::validate_app(registry.app)!;
    if (registry.app.identity != registry.app_identity) return gpui::WRONG_APP~;
}
fn Data*? access(Engine engine) @private
{
    if (!engine.registry) return ownership::STALE_HANDLE~;
    registry_ok(engine.registry)!;
    if (engine.token.registry != &engine.registry.leases) return ownership::STALE_HANDLE~;
    return lease::access{Resource}(engine.token)!.data;
}
fn Record*? node(Data* data, LayoutId id) @private
{
    if (id.owner != data.identity || id.epoch != data.epoch || id.index >= data.count) return STALE_LAYOUT_ID~;
    return &data.nodes[id.index];
}
fn LayoutId id_for(Data* data, uint index) @private => {data.identity,data.epoch,index};
const uint PENDING_PARENT @private = uint::max-1;
// Grows node/edge storage geometrically (min 64) within NODE_LIMIT. Callers
// check the NODE_LIMIT caps first; pointers into nodes are invalidated.
fn void? reserve_records(Data* data, sz nodes, sz edges) @private
{
    if (nodes > NODE_LIMIT || edges > NODE_LIMIT) return CAPACITY~;
    if (nodes > data.nodes.len)
    {
        sz next=data.nodes.len*2 > nodes ? data.nodes.len*2 : nodes;
        if (next < 64) next=64;
        if (next > NODE_LIMIT) next=NODE_LIMIT;
        data.nodes=alloc::realloc_array_try(mem,data.nodes.ptr,Record,next)!;
    }
    if (edges > data.children.len)
    {
        sz next=data.children.len*2 > edges ? data.children.len*2 : edges;
        if (next < 64) next=64;
        if (next > NODE_LIMIT) next=NODE_LIMIT;
        data.children=alloc::realloc_array_try(mem,data.children.ptr,uint,next)!;
    }
}
fn void? mutable(Data* data) @private
{
    if (data.busy) return LAYOUT_BUSY~;
    if (data.revision == ulong::max) return GENERATION_EXHAUSTED~;
}
fn void? Registry.init(&self, gpui::App* app)
{
    if (self.anchor) return gpui::ALREADY_INITIALIZED~;
    gpui::attach_resource(app)!;
    self.anchor=self; self.app=app; self.app_identity=app.identity;
}
fn void? Registry.close(&self)
{
    registry_ok(self)!; self.leases.close()!;
    self.closed=true; gpui::detach_resource(self.app);
}
fn Engine? Registry.create(&self)
{
    registry_ok(self)!;
    if (next_engine_identity == ulong::max) return GENERATION_EXHAUSTED~;
    Data* data=mem::new(Data); defer catch mem::free(data);
    data.identity=next_engine_identity; data.epoch=1; data.revision=1;
    Owner token=self.leases.new((Resource){data})!;
    next_engine_identity++;
    return {self,token};
}
fn Engine? Engine.clone(self) { (void)access(self)!; return {self.registry,self.token.clone()!}; }
fn Engine Engine.take(&self) { Engine value=*self; *self={}; return value; }
fn void? Engine.release(&self)
{
    Data* data=access(*self)!;
    if (data.busy) return LAYOUT_BUSY~;
    self.token.release()!; *self={};
}
fn WeakEngine? Engine.downgrade(self) { (void)access(self)!; return {self.registry,self.token.downgrade()!}; }
fn Engine? WeakEngine.upgrade(self)
{
    if (!self.registry) return ownership::STALE_HANDLE~;
    registry_ok(self.registry)!;
    if (self.token.registry != &self.registry.leases) return ownership::STALE_HANDLE~;
    return {self.registry,self.token.upgrade()!};
}
fn Info? Engine.info(self)
{
    Data* data=access(self)!; return {data.count,data.revision,data.epoch,data.busy};
}
fn LayoutId? request(Engine engine, Style style, LayoutId[] children, bool measured) @private
{
    Data* data=access(engine)!; mutable(data)!; style.validate()!;
    if (data.count == NODE_LIMIT || children.len > NODE_LIMIT || (sz)data.edges+children.len > NODE_LIMIT) return CAPACITY~;
    reserve_records(data,(sz)data.count+1,(sz)data.edges+children.len)!;
    // Duplicate/parented children: mark each with a pending parent, restoring
    // the marks on failure (no NODE_LIMIT-sized seen array on the stack).
    usz marked=0;
    defer catch { foreach (child : children[:marked]) data.nodes[child.index].parent=uint::max; }
    foreach (child : children)
    {
        Record* record=node(data,child)!;
        if (record.parent != uint::max) return INVALID_CHILD~;
        record.parent=PENDING_PARENT; marked++;
    }
    uint index=data.count;
    data.nodes[index]={.style=style,.parent=uint::max,.child_offset=data.edges,.child_count=(uint)children.len,.measured=measured};
    foreach (child : children) { data.children[data.edges++]=child.index; data.nodes[child.index].parent=index; }
    data.count++; data.revision++;
    return id_for(data,index);
}
fn LayoutId? Engine.request(self, Style style, LayoutId[] children={}) => request(self,style,children,false);
fn LayoutId? Engine.request_measured(self, Style style) => request(self,style,{},true);
fn Style? Engine.style(self, LayoutId id) => node(access(self)!,id)!.style;
fn void? Engine.set_style(self, LayoutId id, Style style)
{
    Data* data=access(self)!; mutable(data)!; Record* record=node(data,id)!; style.validate()!;
    record.style=style; data.revision++;
}
fn void? Engine.clear(self)
{
    Data* data=access(self)!;
    if (data.busy) return LAYOUT_BUSY~;
    if (data.epoch == ulong::max) return GENERATION_EXHAUSTED~;
    data.epoch++; data.revision=1; data.count=0; data.edges=0;
}
fn void? Engine.stretch_auto_size_to_fill(self, LayoutId id, Size size)
{
    Data* data=access(self)!; mutable(data)!; size.validate()!;
    Record* record=node(data,id)!;
    Style style=record.style;
    if (style.width.kind == DimensionKind.AUTO) style.width=pixels(size.width);
    if (style.height.kind == DimensionKind.AUTO) style.height=pixels(size.height);
    if (style.width.kind != record.style.width.kind || style.height.kind != record.style.height.kind)
    { record.style=style; data.revision++; }
}
fn Bounds? Engine.bounds(self, LayoutId id)
{
    Data* data=access(self)!; Record* record=node(data,id)!;
    if (record.computed_revision != data.revision) return STALE_GEOMETRY~;
    return record.absolute;
}
fn Bounds? Engine.relative_bounds(self, LayoutId id)
{
    Data* data=access(self)!; Record* record=node(data,id)!;
    if (record.computed_revision != data.revision) return STALE_GEOMETRY~;
    return record.relative;
}

fn BoxInsets? Engine.box_insets(self,LayoutId id)
{
    Data* data=access(self)!;Record* record=node(data,id)!;
    if(record.computed_revision!=data.revision)return STALE_GEOMETRY~;
    return record.insets;
}

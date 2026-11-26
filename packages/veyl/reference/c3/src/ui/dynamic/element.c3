// Original C3 owned-element erasure; pinned Element/AnyElement reference:
// element.rs blob c9ec80acfa97f33def66f5361b22015871960aa3.
module ui::dynamic;
import gpui @public, ownership, ownership::lease @public, text,ui;
import ui::elements @public;
import ui::accessibility @public;
alias el=module ui::elements;
excuse { REGISTRY_CLOSED, TYPE_MISMATCH, ELEMENT_BUSY, ELEMENT_EMPTY, IMMUTABLE_ELEMENT, STALE_ELEMENT_SCOPE }
enum ElementState { PREPARED, ATTACHED, FAILED }
enum Operation @private { NONE, BORROW, ATTACH }
struct Info { typeid value_type; ElementState state; bool has_value, busy; }
struct Description @private { el::Element value; char[4096] text; text::FontRuns runs; text::TextRuns styled;ui::accessibility::Owned* semantic; }
alias AttachFn @private = fn el::Node?(Data* data, el::Frame frame, el::Node parent);
alias ValueFn @private = fn void*(void* payload);
alias DropFn @private = fn void(void* payload);
struct Operations @private { AttachFn attach; ValueFn value; DropFn drop_value, free_box; }
struct Data @private
{
    Description* description;
    void* payload;
    Operations operations;
    Info info;
    ulong serial;
    Operation operation;
    bool working;
}
struct Resource @private { Data* data; }
alias Leases=lease::Registry{Resource};
alias Owner=lease::Owner{Resource};
struct Registry { Registry* anchor; gpui::App* app; ulong app_identity; Leases leases; bool closed; }
struct AnyElement { Registry* registry; Owner token; }
struct Borrow @private { Registry* registry; Owner pin; ulong serial; }
fn void drop_description(Description* description) @private
{
    ui::accessibility::drop_description(description.semantic);
    el::drop_listeners(&description.value.event_listeners);
    description.value.text_input_handler.dispose();
    if (description.value.image_source.registry) description.value.image_source.release()!!;
    if (description.value.tracker.registry) description.value.tracker.release()!!;
    description.value.focus_tracker.dispose();
    mem::free(description.value.shadow_styles);
    mem::free(description);
}
fn void Resource.dispose(&self)
{
    Data* data=self.data;
    if (data.info.has_value && data.operations.drop_value)
    { data.info.has_value=false; data.operations.drop_value(data.payload); }
    if (data.operations.free_box) data.operations.free_box(data.payload);
    drop_description(data.description); mem::free(data); *self={};
}
fn void? registry_ok(Registry* registry) @private
{
    if (!registry || !registry.anchor || registry.closed) return REGISTRY_CLOSED~;
    if (registry.anchor != registry) return ownership::REGISTRY_MOVED~;
    gpui::validate_app(registry.app)!;
    if (registry.app.identity != registry.app_identity) return gpui::WRONG_APP~;
}
fn Data*? access(AnyElement element) @private
{
    if (!element.registry) return ownership::STALE_HANDLE~;
    registry_ok(element.registry)!;
    if (element.token.registry != &element.registry.leases) return ownership::STALE_HANDLE~;
    return lease::access{Resource}(element.token)!.data;
}
fn void? Registry.init(&self, gpui::App* app)
{
    if (self.anchor) return gpui::ALREADY_INITIALIZED~;
    gpui::attach_resource(app)!; self.anchor=self; self.app=app; self.app_identity=app.identity;
}
fn void? Registry.close(&self)
{
    registry_ok(self)!; self.leases.close()!; self.closed=true; gpui::detach_resource(self.app);
}
fn Description*? description(Registry* registry, el::Element source) @private
{
    registry_ok(registry)!;
    if (!el::valid_element(source)) return el::INVALID_ELEMENT~;
    if (source.text.len > 4096) return el::CAPACITY~;
    source.hard_text=false;
    if (source.shaped)
    {
        if (source.editable) { text::valid(source.text,source.font_size)!; }
        else { text::valid_paragraph(source.text,source.font_size)!; }
        source.hard_text=!source.editable && text::has_hard_lines(source.text);
        source.font_face=source.font_face.canonical()!;source.text_options=source.text_options.canonical()!;
        source.overflow=source.overflow.canonical()!;
    }
    text::FontRuns runs;
    if (source.run_styles.len) runs=source.hard_text ? text::paragraph_runs(source.text,source.run_styles)! : text::font_runs(source.text,source.run_styles)!;
    text::TextRuns styled;
    if (source.rich) styled=source.hard_text ? text::paragraph_styles(source.text,source.styled_runs)! : text::text_runs(source.text,source.styled_runs)!;
    el::normalize_typography(&source,&runs,&styled)!;
    Description* result=mem::new(Description);
    result.value=source; result.value.image_source={}; result.value.tracker={}; result.value.focus_tracker={}; result.value.shadow_styles={};result.value.event_listeners={};
    result.value.semantic_description={};
    result.value.text_input_handler={};
    result.runs=runs; result.value.run_styles=result.runs.entries[:runs.count];
    result.styled=styled; result.value.styled_runs=result.styled.entries[:styled.count];
    defer catch drop_description(result);
    result.semantic=ui::accessibility::copy_description(source.semantic_description,registry.app)!;
    if(result.semantic)result.value.semantic_description={.source=&result.semantic.value};
    result.value.event_listeners=el::clone_listeners(source.event_listeners,registry.app)!;
    result.value.text_input_handler=el::clone_input_handler(source.text_input_handler,registry.app)!;
    if (source.shadow_styles.len)
    {
        result.value.shadow_styles=mem::new_array(ui::BoxShadow,source.shadow_styles.len);
        foreach (i,shadow : source.shadow_styles) result.value.shadow_styles[i]=shadow;
    }
    foreach (i,byte : source.text) result.text[i]=byte;
    result.value.text=(String)result.text[:source.text.len];
    if (source.has_image) result.value.image_source=source.image_source.clone()!;
    if (source.has_tracker)
    {
        result.value.tracker=source.tracker.clone()!;
        if (result.value.tracker.registry.app != registry.app) return gpui::WRONG_APP~;
    }
    if (source.has_focus_tracker)
    {
        if (source.focus_tracker.app!=registry.app) return gpui::WRONG_APP~;
        result.value.focus_tracker=source.focus_tracker.clone()!;
    }
    return result;
}
fn AnyElement? register_value(Registry* registry, typeid value_type, Description* description, void* payload, Operations operations) @private
{
    registry_ok(registry)!;
    Data* data=mem::new(Data); defer catch mem::free(data);
    *data={.description=description,.payload=payload,.operations=operations,.info={value_type,ElementState.PREPARED,true,false}};
    Owner token=registry.leases.new((Resource){data})!;
    return {registry,token};
}
fn el::Node? attach_builtin(Data* data, el::Frame frame, el::Node parent) @private => frame.add(parent,data.description.value);
fn AnyElement? Registry.element(&self, el::Element source)
{
    Description* copy=description(self,source)!; defer catch drop_description(copy);
    return register_value(self,el::Element,copy,null,{.attach=&attach_builtin});
}
fn Info? AnyElement.info(self) => access(self)!.info;
fn typeid? AnyElement.value_type(self) => access(self)!.info.value_type;
fn sz? AnyElement.copy_text(self, char[] output)
{
    Data* data=access(self)!; String text=data.description.value.text;
    if (output.len < text.len) return el::CAPACITY~;
    foreach (i,byte : text) output[i]=byte;
    return text.len;
}
fn AnyElement AnyElement.take(&self) { AnyElement value=*self; *self={}; return value; }
fn void? AnyElement.release(&self)
{
    Data* data=access(*self)!;
    if (data.info.busy) return ELEMENT_BUSY~;
    self.token.release()!; *self={};
}
fn void AnyElement.dispose(&self) { if (self.registry) self.release()!!; }
fn void release_frame_pin(AnyElement* pin, el::State* state) @private
{
    bool busy=state.custom_busy; state.custom_busy=true; defer state.custom_busy=busy;
    pin.token.release()!!; *pin={};
}
fn el::Node? AnyElement.attach(&self, el::Frame frame, el::Node parent)
{
    el::State* state=el::require_phase(frame,el::Phase.BUILD)!;
    (void)el::validate_node(frame,parent)!;
    Data* data=access(*self)!;
    if (self.registry.app != frame.tree.app) return gpui::WRONG_APP~;
    if (data.info.busy) return ELEMENT_BUSY~;
    if (data.info.state != ElementState.PREPARED) return el::WRONG_PHASE~;
    if (!data.info.has_value) return ELEMENT_EMPTY~;
    AnyElement original=*self;
    AnyElement pin={self.registry,self.token.clone()!}; defer release_frame_pin(&pin,state);
    data.info.busy=true; data.operation=Operation.ATTACH;
    defer { data.info.busy=false; data.operation=Operation.NONE; }
    el::Node? node=data.operations.attach(data,frame,parent);
    if (catch err=node)
    {
        if (state.compose_failed || state.custom_failed || !data.info.has_value) data.info.state=ElementState.FAILED;
        return err~;
    }
    data.info.state=ElementState.ATTACHED;
    original.token.release()!; *self={};
    return node;
}
fn Borrow? begin_borrow(AnyElement source, typeid value_type) @private
{
    Data* data=access(source)!;
    if (data.info.value_type != value_type) return TYPE_MISMATCH~;
    if (!data.operations.value) return IMMUTABLE_ELEMENT~;
    if (data.info.busy) return ELEMENT_BUSY~;
    if (data.info.state != ElementState.PREPARED) return el::WRONG_PHASE~;
    if (data.serial == ulong::max) return el::GENERATION_EXHAUSTED~;
    Owner pin=source.token.clone()!;
    data.info.busy=true; data.operation=Operation.BORROW; data.serial++;
    return {source.registry,pin,data.serial};
}
fn Data*? borrow_data(Borrow borrow, typeid value_type) @private
{
    registry_ok(borrow.registry)!;
    if (borrow.pin.registry != &borrow.registry.leases) return STALE_ELEMENT_SCOPE~;
    Resource*? resource=lease::access{Resource}(borrow.pin);
    if (catch resource) return STALE_ELEMENT_SCOPE~;
    Data* data=resource.data;
    if (!data.info.busy || data.operation != Operation.BORROW || data.serial != borrow.serial || data.info.value_type != value_type) return STALE_ELEMENT_SCOPE~;
    if (data.working) return ELEMENT_BUSY~;
    return data;
}
fn void? end_borrow(Borrow borrow, typeid value_type) @private
{
    Data* data=borrow_data(borrow,value_type)!;
    data.info.busy=false; data.operation=Operation.NONE;
    borrow.pin.release()!;
}

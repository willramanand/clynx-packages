module input_handler_utf16_checks;
import ui::input_handler @public, ui::input_handler::capture @public;
import gpui @public, gpui::entity @public, ui, ui::elements, ui::views @public, ui::view, input, text::unicode, ownership, std::io, libc;
alias ih = module ui::input_handler;
alias el = module ui::elements;
struct Model
{
    char[512] storage, last_text; uint length, last_length;
    ih::Utf16Selection selected; ih::OptionalRange marked,last_range,last_selection;
    ih::Kind last_kind; ui::Rect element_bounds; uint calls, starts, ends, provider_tag;
    bool swallow_output, fail_after_text, invalid_reply, try_close; uint route_mutation;
    bool candidate_geometry, require_ignored_disabled, absent_caret; uint geometry_queries;
}
struct Payload { uint* drops; ih::Registry* registry; el::Tree* tree; uint tag; }
fn void Payload.dispose(&self) { if (self.drops) (*self.drops)++; *self = {}; }
fn Payload? Payload.clone(self) { Payload result = self; result.drops = null; return result; }
alias capture = module ui::input_handler::capture;
alias CaptureView = capture::View{Model,Payload};
CaptureView saved_view;
ih::Control saved_control;
uint deliveries;
excuse { PROVIDER_FAILURE, BAD_FIXTURE_RANGE, MISSING_PROVIDER }
fn void check(bool value, String message)
{ if (!value) { io::eprintfn("INPUT HANDLER UTF16 CHECK FAILED: %s",message); libc::exit(1); } }
macro bool @fault_is(#expression, fault expected)
{ if (catch error = #expression) return error == expected; return false; }
fn String contents(Model* model) => (String)model.storage[:model.length];
fn Model? model(String text)
{
    if (text.len > 512 || !unicode::valid_utf8(text)) return BAD_FIXTURE_RANGE~;
    Model result; foreach (i,byte : text) result.storage[i] = byte; result.length = (uint)text.len;
    uint end = unicode::utf16_offset(text,(uint)text.len)!; result.selected = {{end,end},false}; return result;
}
// This fixture owns its editor policy. The engine must transport these UTF16
// ranges and UTF8 bytes without imposing the built-in single-line Buffer limit.
fn void? replace(Model* value, ih::Request request, bool mark)
{
    ih::Utf16Range range = request.range.present ? request.range.value : value.marked.present ? value.marked.value : value.selected.range;
    String prior = contents(value);
    uint first = unicode::utf8_offset(prior,range.start)!;
    uint last = unicode::utf8_offset(prior,range.end)!;
    if (request.text.len + (sz)(value.length - (last-first)) > value.storage.len) return BAD_FIXTURE_RANGE~;
    Model candidate = *value; uint next;
    foreach (byte : prior[:first]) candidate.storage[next++] = byte;
    foreach (byte : request.text) candidate.storage[next++] = byte;
    foreach (byte : prior[last:value.length-last]) candidate.storage[next++] = byte;
    candidate.length = next;
    uint inserted = unicode::utf16_offset(request.text,(uint)request.text.len)!;
    candidate.selected = {{range.start+inserted,range.start+inserted},false};
    candidate.marked = mark ? (ih::OptionalRange){{range.start,range.start+inserted},true} : (ih::OptionalRange){};
    if (mark && request.selection.present)
    {
        if (request.selection.value.end > inserted) return BAD_FIXTURE_RANGE~;
        candidate.selected = {{range.start+request.selection.value.start,range.start+request.selection.value.end},false};
    }
    *value = candidate;
}
fn void? callback(CaptureView view, entity::Context{Model} context, ih::Control control, ih::Request request)
{
    deliveries++; saved_view = view; saved_control = control;
    Payload payload = view.clone_owned()!; defer payload.dispose();
    Model value = context.read()!;
    value.calls++; value.last_kind = request.kind; value.last_range = request.range; value.last_selection = request.selection; value.provider_tag = payload.tag;
    value.element_bounds = request.element_bounds; value.last_length = (uint)request.text.len;
    if (request.text.len > value.last_text.len) return BAD_FIXTURE_RANGE~;
    foreach (i,byte : request.text) value.last_text[i] = byte;
    context.set(value)!;
    if (value.try_close)
    {
        check(@fault_is(payload.registry.close(),ih::HANDLER_BUSY), "Provider delivery prevents registry teardown");
        check(@fault_is(payload.tree.close(),el::FRAME_BUSY), "Provider delivery prevents Tree teardown");
    }
    switch (request.kind)
    {
        case ih::Kind.SELECTED_RANGE:
            if (value.invalid_reply) { if (catch control.selected({8,2})) {} return; }
            if (value.require_ignored_disabled&&!request.ignore_disabled) return;
            control.selected(value.selected.range,value.selected.reversed)!;
        case ih::Kind.MARKED_RANGE:
            if (value.marked.present) control.range(value.marked.value)!;
        case ih::Kind.TEXT_FOR_RANGE:
            if (!request.range.present) return BAD_FIXTURE_RANGE~;
            String text = contents(&value); ih::Utf16Range adjusted = request.range.value;
            uint end = unicode::utf16_offset(text,(uint)text.len)!;
            if (adjusted.end > end) return BAD_FIXTURE_RANGE~;
            // A provider may expand a UTF16 request splitting a surrogate pair.
            while (catch unicode::utf8_offset(text,adjusted.start)) adjusted.start--;
            while (catch unicode::utf8_offset(text,adjusted.end)) adjusted.end++;
            uint first = unicode::utf8_offset(text,adjusted.start)!;
            uint last = unicode::utf8_offset(text,adjusted.end)!;
            if (catch error = control.text(text[first:last-first],adjusted)) { if (!value.swallow_output) return error~; }
            if (value.fail_after_text) return PROVIDER_FAILURE~;
            if (value.route_mutation==1) payload.tree.invalidate_layout()!;
            if (value.route_mutation==2) payload.tree.focus(payload.tree.find({(el::Key)1,(el::Key)3})!)!;
            if (value.route_mutation==3) payload.tree.window_focus(false)!;
        case ih::Kind.REPLACE_TEXT:
            replace(&value,request,false)!; context.set(value)!; control.accept()!;
        case ih::Kind.REPLACE_AND_MARK:
            replace(&value,request,true)!; context.set(value)!; control.accept()!;
        case ih::Kind.BEGIN_COMPOSITION:
            value.starts++; context.set(value)!; control.accept()!;
        case ih::Kind.UNMARK:
            value.marked = {}; value.ends++; context.set(value)!; control.accept()!;
        case ih::Kind.BOUNDS_FOR_RANGE:
            if(value.candidate_geometry)
            {
                value.geometry_queries++;context.set(value)!;
                uint offset=request.range.value.start;
                // Offset 2 splits the fixture's supplementary scalar. A
                // provider may decline this boundary instead of snapping it.
                if(offset==2||(value.absent_caret&&offset==value.selected.range.end))return;
                control.bounds({request.element_bounds.x+(float)offset*5,request.element_bounds.y+(offset>=4?20:0),0,18})!;
            }
            else {control.bounds({request.element_bounds.x+2,request.element_bounds.y+3,1,18})!;}
        case ih::Kind.SELECTION_BOUNDS:
            ui::Rect[2] rectangles = {{2,3,20,18},{2,21,10,18}}; control.rectangles(rectangles[..])!;
        case ih::Kind.INDEX_FOR_POINT: control.index(5)!;
        case ih::Kind.ACCEPTS_INPUT: control.accept()!;
        default: return BAD_FIXTURE_RANGE~;
    }
}
struct Fixture
{ gpui::App app; entity::Store{Model} store; entity::Entity{Model} target; ih::Registry handlers; ih::Handler handler; el::Tree tree; uint drops; }
fn void Fixture.init(&self, String text = "A\U0001f600\nB\u00e9\nZ")
{
    self.app.init()!!; self.store.init(&self.app)!!; self.target = self.store.new(model(text)!!)!!;
    self.handlers.init(&self.app)!!; self.tree.init(&self.app)!!;
    Payload payload = {.drops=&self.drops,.registry=&self.handlers,.tree=&self.tree,.tag=1};
    self.handler = capture::adopt{Model,Payload}(&self.handlers,self.target.downgrade()!!,&payload,&callback)!!;
    check(!payload.drops && !payload.registry, "Adopt clears caller capture only after successful admission");
}
fn void? Fixture.frame(&self, bool attach = true, bool commit = true)
{
    self.tree.@frame({0,0,240,80},el::box((el::Key)1,80).column(0,0);el::Frame frame)
    {
        el::Element field = el::box((el::Key)2,60).width(el::px(200));
        if (attach) field = field.handle_input(self.handler)!;
        (void)frame.add(frame.root()!,field)!;
        (void)frame.add(frame.root()!,el::box((el::Key)3,10).focusable(true))!;
        if (commit) frame.finish()!;
    }!;
}
fn void Fixture.focus(&self)
{ self.frame()!!; self.tree.focus(self.tree.find({(el::Key)1,(el::Key)2})!!)!!; self.frame()!!; }
fn ih::Reply? Fixture.request(&self, ih::Request request, char[] output = {})
{ ih::Reply reply = {.output=output}; if (!self.tree.input_request(request,&reply)!) return MISSING_PROVIDER~; return reply; }
fn Model Fixture.read(&self) => self.target.read(&self.app)!!;
fn void Fixture.set(&self, Model value)
{ self.target.@update(&self.app;entity::Context{Model} context) { context.set(value)!!; }!!; }
fn void Fixture.close(&self)
{
    saved_view={}; saved_control={};
    self.tree.close()!!; self.handler.dispose(); self.handlers.close()!!;
    if (self.target.store) self.target.release()!!; self.store.close()!!; self.app.close()!!;
}
fn void text_and_geometry()
{
    Fixture* f = mem::new(Fixture); defer mem::free(f); f.init(); f.focus();
    check(f.tree.has_input_handler()!!, "Committed focused custom box supplies input handler without built-in editor");
    Model value = f.read(); value.selected = {{1,3},true}; value.try_close = true; f.set(value);
    ih::Reply selected = f.request({.kind=ih::Kind.SELECTED_RANGE})!!;
    check(selected.present && selected.selection.range.start==1 && selected.selection.range.end==3 && selected.selection.reversed,
        "Provider selection retains UTF16 surrogate-pair units and reversed direction");
    check(@fault_is(saved_view.clone_owned(),ih::STALE_SCOPE) && @fault_is(saved_control.accept(),ih::STALE_SCOPE), "Copied capture and reply control expire after provider callback");
    char[64] output;
    ih::Reply text = f.request({.kind=ih::Kind.TEXT_FOR_RANGE,.range={{1,5},true}},output[..])!!;
    check(text.present && text.range.start==1 && text.range.end==5 && (String)output[:text.written]=="\U0001f600\nB",
        "Multiline text query copies UTF8 while preserving explicit UTF16 requested range");
    text = f.request({.kind=ih::Kind.TEXT_FOR_RANGE,.range={{2,2},true}},output[..])!!;
    check(text.range.start==1 && text.range.end==3 && (String)output[:text.written]=="\U0001f600", "Adjusted UTF16 range can expand a split surrogate pair");
    ih::Reply absent = f.request({.kind=ih::Kind.MARKED_RANGE})!!;
    check(!absent.present, "Absent marked range remains distinct from present empty range");
    value=f.read(); value.marked={{0,0},true}; f.set(value);
    ih::Reply marked=f.request({.kind=ih::Kind.MARKED_RANGE})!!;
    check(marked.present && !marked.range.start && !marked.range.end, "Present empty mark survives query");
    ih::Reply bounds=f.request({.kind=ih::Kind.BOUNDS_FOR_RANGE,.range={{1,3},true}})!!;
    value=f.read(); check(bounds.present && bounds.bounds.x==value.element_bounds.x+2 && bounds.bounds.height==18,
        "Bounds request receives actual committed element geometry");
    ih::Reply rectangles=f.request({.kind=ih::Kind.SELECTION_BOUNDS})!!;
    check(rectangles.present && rectangles.count==2 && rectangles.rectangles[1].y==21, "Provider may return copied multiple selection rectangles across lines");
    check(f.request({.kind=ih::Kind.INDEX_FOR_POINT,.x=9,.y=24})!!.index==5, "Point query returns explicit UTF16 text index");
    check(f.request({.kind=ih::Kind.ACCEPTS_INPUT})!!.accepted, "Acceptance query uses scoped reply control");
    f.close(); check(f.drops==1, "Provider capture destroys exactly once after owner and frame release");
}
fn void output_atomicity()
{
    Fixture* f=mem::new(Fixture);defer mem::free(f);f.init();f.focus();
    char[2] bytes={'x','y'};ih::Reply reply={.output=bytes[..],.written=99,.index=456,.present=true};
    ih::Request query={.kind=ih::Kind.TEXT_FOR_RANGE,.range={{1,5},true}};
    check(@fault_is(f.tree.input_request(query,&reply),ih::OUTPUT_FULL) && reply.written==99 && reply.index==456 && reply.present && bytes[0]=='x' && bytes[1]=='y',
        "Insufficient output preserves caller bytes and reply metadata atomically");
    Model value=f.read();value.swallow_output=true;f.set(value);
    check(@fault_is(f.tree.input_request(query,&reply),ih::OUTPUT_FULL) && reply.written==99 && bytes[0]=='x', "Caught scoped write failure still poisons reply publication");
    value=f.read();value.swallow_output=false;value.fail_after_text=true;f.set(value);
    char[32] large;foreach(&byte:large)*byte='z';reply={.output=large[..],.written=77,.index=456};
    check(@fault_is(f.tree.input_request(query,&reply),PROVIDER_FAILURE) && reply.written==77 && reply.index==456 && large[0]=='z',
        "Provider fault after successful staged text write cannot publish caller output");
    check(@fault_is(saved_control.text("bad",{0,3}),ih::STALE_SCOPE), "Control expires after provider failure too");
    value=f.read();value.fail_after_text=false;value.invalid_reply=true;f.set(value);
    check(@fault_is(f.tree.input_request({.kind=ih::Kind.SELECTED_RANGE},&reply),ih::INVALID_REPLY) && reply.written==77, "Caught malformed reply range cannot publish partial reply");
    uint calls=deliveries;char[1] malformed={0xc0};
    check(@fault_is(f.tree.input_request({.kind=ih::Kind.REPLACE_TEXT,.text=(String)malformed[..]},&reply),ih::INVALID_REQUEST) && deliveries==calls,
        "Malformed UTF8 request rejects before provider invocation");
    check(@fault_is(f.tree.input_request({.kind=ih::Kind.SELECTED_RANGE,.range={{3,1},true}},&reply),ih::INVALID_REQUEST) && deliveries==calls,
        "Reversed raw range rejects before provider invocation");
    check(@fault_is(f.tree.input_request({.kind=ih::Kind.SELECTED_RANGE,.range={{1,1},false}},&reply),ih::INVALID_REQUEST) && deliveries==calls,
        "Absent optional range cannot carry hidden offsets");
    f.close();
}
fn void candidate_geometry()
{
    Fixture* f=mem::new(Fixture);defer mem::free(f);f.init();f.focus();
    Model value=f.read();value.candidate_geometry=true;value.require_ignored_disabled=true;
    value.selected={{1,3},true};f.set(value);
    input::TextInput settings=f.tree.provider_text_input()!!;
    check(settings.target.slot&&settings.x==5&&settings.y==0&&settings.width==1&&!settings.composing,
        "Non-composing native candidate uses reversed UTF16 selection endpoint and queries selection ignoring disabled input");
    value=f.read();value.marked={{1,3},true};value.selected={{3,3},false};value.geometry_queries=0;f.set(value);
    settings=f.tree.provider_text_input()!!;
    check(settings.target.slot&&settings.x==5&&settings.y==0&&settings.composing&&f.read().geometry_queries==4,
        "Single-line preedit anchors native candidates at marked start while absent surrogate-interior geometry is skipped");
    value=f.read();value.marked={{1,6},true};value.selected={{5,6},true};f.set(value);
    settings=f.tree.provider_text_input()!!;
    check(settings.target.slot&&settings.x==20&&settings.y==20&&settings.composing,
        "Wrapped or multiline preedit anchors candidates at the start of the selection-end visual line");
    value=f.read();value.absent_caret=true;value.selected={{3,3},false};value.marked={{1,3},true};f.set(value);
    settings=f.tree.provider_text_input()!!;
    check(settings.target.slot&&settings.x==5&&settings.composing,
        "Unavailable preedit caret geometry falls back to the marked start");
    value=f.read();value.marked={{2,3},true};f.set(value);
    check(!f.tree.provider_text_input()!!.target.slot,"Unavailable candidate anchor disables native positioning instead of fabricating geometry");
    f.close();
}
fn void composition()
{
    Fixture* f=mem::new(Fixture);defer mem::free(f);f.init("A\nB");f.focus();
    Model value=f.read();value.selected={{1,1},false};f.set(value);
    check(f.tree.dispatch_input_handler({.kind=input::Kind.COMPOSITION_START})!! && f.read().starts==1, "Composition-start event reaches focused generic provider");
    input::Event update={.kind=input::Kind.COMPOSITION_UPDATE,.composition=input::composition("\U0001f600\nQ",4,6)!!};
    check(f.tree.dispatch_input_handler(update)!!, "Multiline supplementary preedit is accepted by generic provider");
    value=f.read();check(contents(&value)=="A\U0001f600\nQ\nB" && value.last_selection.present && value.last_selection.value.start==2 && value.last_selection.value.end==4 &&
        value.marked.present && value.marked.value.start==1 && value.marked.value.end==5 && value.selected.range.start==3 && value.selected.range.end==5,
        "Composition transport converts UTF8 selection bytes to relative UTF16 units without single-line restrictions");
    check(f.tree.dispatch_input_handler({.kind=input::Kind.COMPOSITION_COMMIT,.composition=input::composition("\U0001f642\nZ",0,0)!!})!!,
        "Composition commit forwards whole UTF8 text through replacement contract");
    value=f.read();check(contents(&value)=="A\U0001f642\nZ\nB" && !value.marked.present && value.selected.range.end==5,
        "Provider commits marked multiline range once with scalar-safe UTF16 position");
    check(f.tree.dispatch_input_handler({.kind=input::Kind.COMPOSITION_END})!! && f.read().ends==1, "Composition-end unmarks through generic provider");
    check(f.tree.dispatch_input_handler({.kind=input::Kind.TEXT,.scalar=(input::Scalar)0x1f680})!!, "Supplementary scalar event encodes complete UTF8 for provider");
    value=f.read();check((String)value.last_text[:value.last_length]=="\U0001f680" && !value.last_range.present, "Scalar insertion has absent explicit replacement range");
    input::Event replay={.kind=input::Kind.KEY_DOWN,.key=input::Key.A,.key_text=input::key_text(input::KeyTextMode.REPLAY,"ab")!!};
    check(f.tree.dispatch_input_handler(replay)!! && f.read().last_length==2, "Replayed printable text reaches provider as one replacement request");
    uint before=deliveries;input::Event preferred={.kind=input::Kind.KEY_DOWN,.key=input::Key.A,.key_text=input::key_text(input::KeyTextMode.PREFER_CHARACTER,"a")!!,.key_ticket={1,1}};
    check(!f.tree.dispatch_input_handler(preferred)!! && deliveries==before, "Character-preferred native key stays available for later text event");
    f.tree.window_focus(false)!!;
    check(!f.tree.dispatch_input_handler({.kind=input::Kind.TEXT,.scalar=(input::Scalar)'x'})!!, "Inactive window cannot mutate provider text");
    check(f.tree.dispatch_input_handler({.kind=input::Kind.FOCUS_OUT})!! && f.read().last_kind==ih::Kind.UNMARK, "Focus-out still delivers provider unmark after native inactivity");
    f.close();
}
fn void query_stability()
{
    Fixture* f=mem::new(Fixture);defer mem::free(f);f.init();f.focus();
    for(uint mode=1;mode<=3;mode++)
    {
        Model value=f.read();value.route_mutation=mode;f.set(value);
        char[32] bytes;foreach(&byte:bytes)*byte='q';
        ih::Reply reply={.output=bytes[..],.written=91,.index=123};
        check(@fault_is(f.tree.input_request({.kind=ih::Kind.TEXT_FOR_RANGE,.range={{1,5},true}},&reply),el::STALE_LAYOUT) &&
            reply.written==91 && reply.index==123 && bytes[0]=='q',
            "Callback layout/focus/window mutation rejects staged reply before caller publication");
        check(@fault_is(saved_control.accept(),ih::STALE_SCOPE), "Changed-route provider control expires after rejected publication");
        value=f.read();check(value.route_mutation==mode, "Provider state effects remain explicit when route publication rejects");
        value.route_mutation=0;f.set(value);f.tree.window_focus(true)!!;f.focus();
    }
    f.close();
}
fn void lifetime()
{
    Fixture* f=mem::new(Fixture);defer mem::free(f);f.init();f.focus();
    ih::Handler copied=f.handler;ih::Handler clone=f.handler.clone()!!;ih::WeakHandler weak=f.handler.downgrade()!!;
    f.handler.release()!!;
    check(@fault_is(copied.validate(),ownership::STALE_HANDLE), "Plain handler assignment aliases the released lease");
    clone.validate()!!;
    ih::Handler moved=clone.take();check(!clone.registry, "Take clears handler source");
    ih::Handler upgraded=weak.upgrade()!!;
    check(moved.same(upgraded)!!, "Independent weak upgrade preserves provider identity");
    moved.release()!!;upgraded.release()!!;
    check(!f.drops && f.tree.has_input_handler()!!, "Committed frame pins provider after caller owners release");
    // The target is weak; stale targets produce no reply rather than dangling access.
    f.target.release()!!;ih::Reply empty;
    check(f.tree.input_request({.kind=ih::Kind.SELECTED_RANGE},&empty)!! && !empty.present, "Retired weak target produces absent reply without extending entity lifetime");
    f.frame(false)!!;
    check(f.drops==1 && @fault_is(weak.upgrade(),ownership::STALE_HANDLE), "Committed handler removal retires final provider and weak upgrade");
    f.close();
}
struct RenderModel { uint revision; }
struct CachedFixture
{
    Fixture base; entity::Store{RenderModel} models; entity::Entity{RenderModel} model;
    ui::views::Registry erased; ui::views::AnyView source; ui::views::CacheRegistry caches;
    ui::views::CachedView cached; uint renders; bool fail_render;
}
CachedFixture* rendering_cache;
fn void? cached_render(entity::Context{RenderModel} model,el::ComposeContext context)
{
    CachedFixture* f=rendering_cache;f.renders++;(void)model.read()!;
    (void)context.add(el::box((el::Key)10,30).width(el::px(120)).bg(ui::rgb(0x334455)).handle_input(f.base.handler)!)!;
    if(f.fail_render)return PROVIDER_FAILURE~;
}
fn void? CachedFixture.draw(&self,bool commit=true)
{
    rendering_cache=self;self.fail_render=!commit;
    self.base.tree.@frame({0,0,240,80},el::box((el::Key)1,80).column(0,0);el::Frame frame)
    {
        // Cached wrappers are noninteractive; the actual input provider is the
        // focused descendant. Root metadata still participates in cache identity.
        el::Element wrapper=el::box((el::Key)2,60).width(el::px(200)).column(0,0).handle_input(self.base.handler)!.focusable(false);
        (void)self.cached.mount(frame,frame.root()!,wrapper)!;
        frame.finish()!;
    }!;
}
fn ih::Handler replacement(Fixture* f,uint* drops,uint tag)
{
    Payload payload={.drops=drops,.registry=&f.handlers,.tree=&f.tree,.tag=tag};
    return capture::adopt{Model,Payload}(&f.handlers,f.target.downgrade()!!,&payload,&callback)!!;
}
fn void cached_lifetime()
{
    CachedFixture* f=mem::new(CachedFixture);defer mem::free(f);f.base.init();
    f.models.init(&f.base.app)!!;f.model=f.models.new({})!!;
    f.erased.init(&f.base.app)!!;
    ui::view::View{RenderModel} typed=ui::view::clone_entity{RenderModel}(&f.base.app,f.model,&cached_render)!!;
    f.source=ui::view::erase{RenderModel}(&f.erased,&typed)!!;
    f.caches.init(&f.base.app)!!;f.cached=f.caches.cache_clone(f.source)!!;
    f.draw()!!;el::ElementId field=f.base.tree.find({(el::Key)1,(el::Key)2,(el::Key)10})!!;
    f.base.tree.focus(field)!!;f.draw()!!;
    uint renders=f.renders;ulong hits=f.cached.info()!!.hits;ulong layouts=f.cached.info()!!.layouts;
    f.draw()!!;
    check(f.renders==renders && f.cached.info()!!.hits==hits+1 && f.cached.info()!!.layouts==layouts &&
        f.base.tree.focused()!!.equals(field) && f.base.tree.has_input_handler()!!,
        "Genuine cached hit skips render/layout and replays focused descendant provider");
    check(f.base.request({.kind=ih::Kind.SELECTED_RANGE})!!.present && f.base.read().provider_tag==1,
        "Cached descendant metadata queries current committed provider");

    uint aborted_drops;ih::Handler prior=f.base.handler.take();
    f.base.handler=replacement(&f.base,&aborted_drops,2);ih::WeakHandler aborted=f.base.handler.downgrade()!!;
    check(@fault_is(f.draw(false),PROVIDER_FAILURE) && f.cached.info()!!.valid && !f.cached.info()!!.busy,
        "Frame failure after staging replacement retains old cache and releases staging authority");
    f.base.handler.release()!!;
    check(aborted_drops==1 && @fault_is(aborted.upgrade(),ownership::STALE_HANDLE),
        "Failed frame leaks no root/descendant provider capture pins");
    f.base.handler=prior.take();
    check(f.base.request({.kind=ih::Kind.SELECTED_RANGE})!!.present && f.base.read().provider_tag==1 &&
        f.base.tree.focused()!!.equals(field), "Failed replacement leaves old focused provider queryable");
    renders=f.renders;hits=f.cached.info()!!.hits;f.draw()!!;
    check(f.renders==renders && f.cached.info()!!.hits==hits+1,
        "Aborted replacement does not discard compatible committed cache snapshot");

    uint replaced_drops;ih::WeakHandler old=f.base.handler.downgrade()!!;
    prior=f.base.handler.take();f.base.handler=replacement(&f.base,&replaced_drops,3);
    ih::WeakHandler current=f.base.handler.downgrade()!!;renders=f.renders;f.draw()!!;
    check(f.renders==renders+1 && f.base.tree.focused()!!.equals(field) &&
        f.base.request({.kind=ih::Kind.SELECTED_RANGE})!!.present && f.base.read().provider_tag==3,
        "Different provider resource invalidates incompatible root metadata and refreshes cached descendant delivery");
    prior.release()!!;
    check(f.base.drops==1 && @fault_is(old.upgrade(),ownership::STALE_HANDLE),
        "Committed replacement retires old provider exactly once after old frame/cache release");
    f.base.handler.release()!!;f.base.frame(false)!!;
    check(!replaced_drops, "Retained cache snapshot alone keeps replacement provider alive after frame removal");
    ih::Handler cached_pin=current.upgrade()!!;cached_pin.release()!!;
    f.cached.clear()!!;
    check(replaced_drops==1 && @fault_is(current.upgrade(),ownership::STALE_HANDLE),
        "Final cached snapshot retirement destroys replacement capture once");
    f.cached.release()!!;f.caches.close()!!;f.source.release()!!;f.erased.close()!!;
    f.model.release()!!;f.models.close()!!;rendering_cache=null;f.base.close();
}
fn void run() { text_and_geometry();candidate_geometry();output_atomicity();composition();query_stability();lifetime();cached_lifetime();io::printn("Generic InputHandler UTF16 checks passed: multiline/supplementary queries, candidate visual lines, composition, atomic output/routes, cached hits/rollback and provider lifetimes"); }

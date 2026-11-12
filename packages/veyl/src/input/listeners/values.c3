// Selected GPUI Div/Window listener semantics, Zed Industries Apache-2.0,
// f0d896f2c18a543335eb155f729d36b624695591. Explicit C3 scopes/ownership.
module input::listeners;
import input,gpui,ownership::lease @public,ui::drag @public;
excuse { REGISTRY_CLOSED, LISTENER_BUSY, INVALID_LISTENER, STALE_LISTENER_SCOPE,
         STALE_DEFAULT_TOKEN, MISSING_DEFAULT_TOKEN }
enum Kind : uint { MOUSE_DOWN, MOUSE_UP, MOUSE_MOVE, SCROLL, KEY_DOWN, KEY_UP, CLICK, AUX_CLICK, FILE_DROP, FILE_OVER, FILE_EXIT, DRAG_START, DRAG_MOVE, DROP, MODIFIERS_CHANGED }
enum Phase : uint { CAPTURE, BUBBLE }
enum ClickSource : uint { MOUSE, KEYBOARD }
struct Spec { Kind kind; Phase phase; input::MouseButton button; bool any_button; }
fn Spec mouse_down(input::MouseButton button=input::MouseButton.LEFT,Phase phase=Phase.BUBBLE) => {Kind.MOUSE_DOWN,phase,button,false};
fn Spec mouse_up(input::MouseButton button=input::MouseButton.LEFT,Phase phase=Phase.BUBBLE) => {Kind.MOUSE_UP,phase,button,false};
fn Spec any_mouse_down(Phase phase=Phase.BUBBLE) => {Kind.MOUSE_DOWN,phase,input::MouseButton.NONE,true};
fn Spec any_mouse_up(Phase phase=Phase.BUBBLE) => {Kind.MOUSE_UP,phase,input::MouseButton.NONE,true};
fn Spec mouse_move(Phase phase=Phase.BUBBLE) => {.kind=Kind.MOUSE_MOVE,.phase=phase};
fn Spec scroll(Phase phase=Phase.BUBBLE) => {.kind=Kind.SCROLL,.phase=phase};
fn Spec key_down(Phase phase=Phase.BUBBLE) => {.kind=Kind.KEY_DOWN,.phase=phase};
fn Spec key_up(Phase phase=Phase.BUBBLE) => {.kind=Kind.KEY_UP,.phase=phase};
fn Spec modifiers_changed() => {.kind=Kind.MODIFIERS_CHANGED,.phase=Phase.BUBBLE};
fn Spec click() => {.kind=Kind.CLICK,.phase=Phase.BUBBLE};
fn Spec aux_click() => {.kind=Kind.AUX_CLICK,.phase=Phase.BUBBLE};
fn Spec file_drop()=>{.kind=Kind.FILE_DROP,.phase=Phase.BUBBLE};
fn Spec file_drag_over()=>{.kind=Kind.FILE_OVER,.phase=Phase.BUBBLE};
fn Spec file_drag_exit()=>{.kind=Kind.FILE_EXIT,.phase=Phase.BUBBLE};
fn bool Spec.valid(self)
{
    if((uint)self.kind>(uint)Kind.MODIFIERS_CHANGED || (uint)self.phase>1 || (uint)self.button>5)return false;
    if(self.kind==Kind.MODIFIERS_CHANGED)return self.phase==Phase.BUBBLE&&!self.any_button&&self.button==input::MouseButton.NONE;
    if(self.kind==Kind.DRAG_MOVE)return self.phase==Phase.CAPTURE&&!self.any_button&&self.button==input::MouseButton.NONE;
    if(self.kind==Kind.DRAG_START||self.kind==Kind.DROP)return self.phase==Phase.BUBBLE&&!self.any_button&&self.button==input::MouseButton.NONE;
    if(self.kind==Kind.MOUSE_DOWN || self.kind==Kind.MOUSE_UP)return self.any_button ? self.button==input::MouseButton.NONE : self.button!=input::MouseButton.NONE;
    return !self.any_button && self.button==input::MouseButton.NONE && ((self.kind!=Kind.CLICK && self.kind!=Kind.AUX_CLICK && self.kind!=Kind.FILE_DROP && self.kind!=Kind.FILE_OVER && self.kind!=Kind.FILE_EXIT) || self.phase==Phase.BUBBLE);
}
struct NodeRef { ulong tree,generation; uint slot; }
struct Bounds { float x,y,width,height; }
struct MouseDown { float x,y; input::Modifiers modifiers; input::MouseButton button; ulong click_count; }
struct Click { ClickSource source; MouseDown down,up; input::Key key; }
struct Event { Kind kind; Phase phase; input::Event input; NodeRef current; Bounds bounds; Click click; }
// Explicit, copied authority; never inferred by matching a later event value.
struct DefaultToken { ulong tree,epoch,serial; }
struct Routing @private { bool propagate,default_prevented; input::FilePaths* files;ui::drag::Call* drag; }
struct Scope @private { Registry* registry; ulong serial; }
struct Control { Scope scope; }
alias DeliverFn @private=fn bool?(void* capture,gpui::App* app,Scope scope,Event event);
alias DropFn @private=fn void(void* capture);
struct Data @private { Registry* registry; void* capture; void* payload; typeid value_type; DeliverFn deliver; DropFn drop; Spec spec;typeid drag_type;ui::drag::Item drag_item; }
struct Resource @private { Data* data; }
alias Leases=lease::Registry{Resource};
alias Owner=lease::Owner{Resource};
alias WeakOwner=lease::Weak{Resource};
struct Registry
{
    Registry* anchor; gpui::App* app; ulong app_identity,serial;
    Leases leases; Data* running; Routing* routing; uint cleanup; bool closed;
}
struct Listener { Registry* registry; Owner token; }
struct WeakListener { Registry* registry; WeakOwner token; }
const PER_ELEMENT_LIMIT=8;
struct Set { Listener[PER_ELEMENT_LIMIT] items; uint count; }
fn bool Set.valid(self) => self.count<=PER_ELEMENT_LIMIT;
fn bool DefaultToken.present(self) => self.tree || self.epoch || self.serial;

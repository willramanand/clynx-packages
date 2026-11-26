// Selected GPUI AnyDrag / Div typed drag lifecycle, Zed Apache-2.0,
// f0d896f2c18a543335eb155f729d36b624695591. Explicit C3 leases and scopes.
module ui::drag;
import gpui @public,ownership,ownership::lease @public,ui,ui::views @public,input,input::listeners @public,platform::cursor;
alias lease=module ownership::lease;
excuse {REGISTRY_CLOSED,REGISTRY_MOVED,DRAG_BUSY,ACTIVE_DRAG,TYPE_MISMATCH,INVALID_DRAG,STALE_DRAG_SCOPE}
const ITEM_LIMIT=64;
const PAYLOAD_LIMIT=8192;
struct Point {float x,y;}
struct Size {float width,height;}
struct Preview {views::AnyView view;Size size;}
struct StartEvent {input::Event event;ui::Rect bounds;Point cursor_offset;}
struct MoveEvent {input::Event event;ui::Rect bounds;}
struct DropEvent {input::Event event;ui::Rect bounds;}
struct Info {bool active;typeid value_type;ulong session;Point cursor_offset;platform::cursor::Request cursor;gpui::EntityId preview;Size size;}
alias DropFn @private=fn void(void*);
struct Data @private {Registry* registry;void* payload;typeid value_type;DropFn drop;}
struct Resource @private {Data* data;}
alias Leases=lease::Registry{Resource};
alias Owner=lease::Owner{Resource};
alias Weak=lease::Weak{Resource};
struct Item @private {Registry* registry;Owner token;}
struct WeakItem @private {Registry* registry;Weak token;}
struct Session @private {Item value;Preview preview;Point cursor_offset;platform::cursor::Request cursor;ulong serial;}
struct Registry {
 Registry* anchor;gpui::App* app;ulong app_identity,identity,next_session;
 Leases leases;gpui::InternalDragBridge bridge;Session* active;
 uint values,dispatching,previewing,cleanup;bool closed;
}
struct Call @private {Registry* registry;Item value;StartEvent start;MoveEvent move;DropEvent drop;Preview preview;}
ulong next_drag_registry @private=1;
fn Preview Preview.take(&self){Preview value=*self;*self={};return value;}
fn void Preview.dispose(&self){self.view.dispose();*self={};}

// GPUI InputHandler / Window::handle_input contracts, Zed Industries,
// f0d896f2c18a543335eb155f729d36b624695591 platform.rs/window.rs, Apache-2.0.
// Original checked C3 provider: UTF8 text and explicitly named UTF16 ranges.
module ui::input_handler;
import gpui @public,ownership::lease @public,ui,text::unicode,std::math;
excuse { REGISTRY_CLOSED, HANDLER_BUSY, INVALID_REQUEST, INVALID_REPLY, STALE_SCOPE, OUTPUT_FULL }
const TEXT_LIMIT=65536;
enum Kind : uint { SELECTED_RANGE, MARKED_RANGE, TEXT_FOR_RANGE, REPLACE_TEXT, REPLACE_AND_MARK, UNMARK, BOUNDS_FOR_RANGE, SELECTION_BOUNDS, INDEX_FOR_POINT, ACCEPTS_INPUT, BEGIN_COMPOSITION }
struct Utf16Range {uint start,end;}
struct OptionalRange {Utf16Range value;bool present;}
struct Utf16Selection {Utf16Range range;bool reversed;}
struct Request {Kind kind;OptionalRange range,selection;String text;float x,y;ui::Rect element_bounds;bool ignore_disabled;}
struct Reply {Utf16Selection selection;Utf16Range range;ui::Rect bounds;ui::Rect[64] rectangles;uint count,index,written;bool present,accepted;char[] output;}
struct Scope @private {Registry* registry;ulong serial;}
struct Control {Scope scope;}
alias DeliverFn @private=fn void?(void*,gpui::App*,Scope,Request);
alias DropFn @private=fn void(void*);
struct Data @private {Registry* registry;void* capture;void* payload;typeid value_type;DeliverFn deliver;DropFn drop;}
struct Resource @private {Data* data;}
alias Leases=lease::Registry{Resource};alias Owner=lease::Owner{Resource};alias WeakOwner=lease::Weak{Resource};
struct Registry {Registry* anchor;gpui::App* app;ulong app_identity,serial;Leases leases;Data* running;Reply* reply;fault failure;uint cleanup;bool closed;}
struct Handler {Registry* registry;Owner token;}
struct WeakHandler {Registry* registry;WeakOwner token;}
fn bool Utf16Range.valid(self)=>self.start<=self.end;
fn bool OptionalRange.valid(self)=>self.present ? self.value.valid() : !self.value.start&&!self.value.end;
fn bool valid_rect(ui::Rect rect) @private=>math::is_finite(rect.x)&&math::is_finite(rect.y)&&math::is_finite(rect.width)&&math::is_finite(rect.height)&&rect.width>=0&&rect.height>=0;
fn bool Request.valid(self)
{return (uint)self.kind<=(uint)Kind.BEGIN_COMPOSITION&&self.range.valid()&&self.selection.valid()&&self.text.len<=TEXT_LIMIT&&unicode::valid_utf8(self.text)&&math::is_finite(self.x)&&math::is_finite(self.y)&&valid_rect(self.element_bounds);}

// Selected GPUI Div/Drawable/Window accessibility integration, Zed Industries,
// Apache-2.0, f0d896f2c18a543335eb155f729d36b624695591. Bounded C3 ownership.
module ui::accessibility;
import accessibility,gpui,ownership::lease @public,ui::elements @public,text::editing @public;
alias a11y=module accessibility;
excuse { REGISTRY_CLOSED, HANDLER_BUSY, INVALID_SEMANTICS, STALE_SEMANTIC_SCOPE, STALE_SEMANTICS }
const HANDLER_LIMIT=8;
const RELATION_LIMIT=4;
struct RelationRef {a11y::RelationKind kind;ui::elements::Path target;}
// Strings/handler descriptors are borrowed until frame or dynamic admission.
// Admission owns copied UTF8 bytes and explicit handler clones, never raw ABI.
struct Semantics
{
    bool has_role,active_descendant; a11y::Role role;
    String[20] strings;uint string_mask,flags,builtin_actions;
    a11y::NumberValue[11] numbers;a11y::IndexValue[9] indices;
    a11y::BoolValue selected,expanded;a11y::ToggledValue toggled;a11y::OrientationValue orientation;
    a11y::LiveValue live;a11y::DirectionValue direction;
    RelationRef[RELATION_LIMIT] relations;uint relation_count;
    Handler[HANDLER_LIMIT] handlers;uint handler_count;
    // Optional copied custom-editor selection; VALUE supplies its UTF8 bytes.
    bool has_editor_text;text::editing::Selection editor_selection;
}
// Compact borrowed authoring view. No allocation owner lives in plain Element.
// Strings, source spec and handler slice live through checked admission only.
struct SemanticRef
{
    Semantics* source;Handler[] handlers;String label,author_id;
    a11y::Role role;uint overrides;
}
struct Owned @private {Semantics value;char[] bytes;}
struct Scope @private {Registry* registry;ulong serial;}
struct Control {Scope scope;}
struct Event {a11y::ActionRequest request;ui::elements::ElementId element;}
alias DeliverFn @private=fn void?(void* capture,gpui::App* app,Scope scope,Event event);
alias DropFn @private=fn void(void* capture);
struct HandlerData @private
{Registry* registry;void* capture;void* payload;typeid value_type;DeliverFn deliver;DropFn drop;a11y::Action action;}
struct Resource @private {HandlerData* data;}
alias Leases=lease::Registry{Resource};alias Owner=lease::Owner{Resource};alias WeakOwner=lease::Weak{Resource};
struct Registry
{
    Registry* anchor;gpui::App* app;ulong app_identity,serial;Leases leases;
    HandlerData* running;ui::elements::Tree* tree;a11y::ActionRequest* request;uint cleanup;bool closed;
}
struct Handler {Registry* registry;Owner token;}
struct WeakHandler {Registry* registry;WeakOwner token;}
struct Status {bool enabled,requested,active,needs_initial;ulong revision,epoch;}
struct SemanticDispatch {bool delivered; a11y::Builtin fallback;ui::elements::ElementId element;a11y::Dispatch source;}

// Selected GPUI release/bounds/activation behavior. Zed f0d896f2c18a543335eb155f729d36b624695591,
// Apache-2.0. Bounded queued C3 notices and pre-reserved dying-state transport
// are explicit adaptations; no implicit retain, Rust move or native owner.
module gpui;
import ui::windows;
excuse { RELEASE_VALUE_EMPTY }
const LIFECYCLE_LIMIT=64;
enum ReleasePhase @private { EMPTY,HELD,LIVE,QUEUED }
alias AdoptDying @private=fn void(void* box,void* source);
alias ReleaseDeliver @private=fn void?(void* capture,App* app,ScopeToken dying);
struct ReleaseSubject @private
{
    EntityId entity;typeid value_type;void* box;void* value;bool* present;
    AdoptDying adopt;DropFn drop;ulong generation;uint listeners;ReleasePhase phase;
}
struct ReleaseAdmission @private {App* app;ulong identity,generation;uint slot;bool fresh;}
struct DyingScope @private
{DyingScope* previous;ScopeToken scope;EntityId entity;typeid value_type;void* value;bool* present;}
enum WindowNoticeKind : uint { BOUNDS,ACTIVATION,VISIBILITY,APPEARANCE,DISPLAY,BUTTON_LAYOUT,PENDING_INPUT }
struct WindowNotice @private
{WindowRoute route;WindowNoticeKind kind;float x,y,width,height,scale;bool active;ulong serial,observer_cutoff;WindowPropertyPacket* property;PendingInputPacket* pending;}
alias WindowNoticeDeliver @private=fn void?(void* capture,App* app,WindowNotice notice);
struct WindowNoticePlan @private {WindowNotice[2] notices;uint[2] indices;uint count;}
struct WindowLifecycleState @private
{
    ReleaseSubject[LIFECYCLE_LIMIT] subjects;WindowNotice[LIFECYCLE_LIMIT] notices;
    bool[LIFECYCLE_LIMIT] ready_notices;uint reserved,release_count,notice_count;ulong serial;
    DyingScope* dying;uint property_packets;
    PendingInputSource*[LIFECYCLE_LIMIT] pending_sources;
    bool[LIFECYCLE_LIMIT] promised_notices;uint pending_reserved,pending_packets;
    KeyReportState* keys;
    ActiveWindowProvider[LIFECYCLE_LIMIT] active_providers;ulong active_provider_serial;
    bool active_window_query;
}
fn WindowLifecycleState* lifecycle_state(App* app) @private
{if(!app.window_lifecycle)app.window_lifecycle=mem::new(WindowLifecycleState);return app.window_lifecycle;}
fn uint release_reservations(App* app) @private => app.window_lifecycle ? app.window_lifecycle.reserved : 0;

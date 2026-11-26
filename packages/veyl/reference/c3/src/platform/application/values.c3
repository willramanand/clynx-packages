// Copied application/menu facade adapts pinned GPUI platform/app_menu.rs and
// Windows platform.rs (f0d896f2c18a543335eb155f729d36b624695591).
// Zed Industries, Apache-2.0. Bounded checked C3 representation is original.
module platform::application;
import gpui @public, gpui::action, ownership, text::unicode;
excuse { CLOSED, MOVED, BUSY, INVALID_PHASE, INVALID_MENU, MENU_FULL, STALE_COMMAND,
    STALE_CALLBACK, INVALID_CAPTURE, UNAVAILABLE, GENERATION_EXHAUSTED, EVENT_QUEUE_FULL }
const MENU_LIMIT=128;
const ROOT_MENU_LIMIT=16;
const MENU_DEPTH=8;
enum MenuKind : uint { MENU, ACTION, SEPARATOR, SYSTEM_SERVICES }
enum OsAction : uint { NONE, CUT, COPY, PASTE, SELECT_ALL, UNDO, REDO }
struct MenuNode
{
    MenuKind kind; uint parent; gpui::action::Id action; OsAction os_action;
    bool checked,disabled; char[256] label_storage; uint label_length;
}
struct MenuModel { MenuNode[MENU_LIMIT] nodes; uint count; }
struct CommandToken { ulong runtime,revision; uint node; }
struct MenuSnapshot { MenuModel model; ulong runtime,revision; }
enum Phase : uint { CREATED, STARTING, RUNNING, FINISHING, FINISHED, FAILED }
enum CallbackKind : uint { LAUNCH, QUIT, WILL_OPEN_MENU, VALIDATE_COMMAND, COMMAND, SYSTEM_SLEEP, SYSTEM_WAKE,
    KEYBOARD_LAYOUT_CHANGE, POWER_MODE_CHANGE, RESTART, OPEN_URLS, NOTIFICATION_RESPONSE }
const CALLBACK_COUNT @private=CallbackKind::values.len;
struct Event { CallbackKind kind; gpui::action::Id action; }
struct Status { Phase phase; bool quit_requested,quit_posted; fault last_error; ulong menu_revision; }
// Keep address-stable Runtime/App storage alive through close and any checked
// use of cached tokens. Assignment does not retain or transfer this owner.
struct Runtime { Runtime* anchor; gpui::App* app; ulong app_identity,identity; State* state; bool closed; }
struct CallbackToken { Runtime* runtime; ulong identity,generation; CallbackKind kind; }
struct CallbackScope @private { Runtime* runtime; ulong identity,serial; CallbackKind kind; }
alias QuitFn=fn void?();
alias DeliverFn=fn bool?(void* capture,Runtime* runtime,CallbackScope scope,Event event);
alias DropFn=fn void(void* capture);
alias PowerOpenFn @private=fn void*?();
alias PowerCloseFn @private=fn void(void* source);
alias PowerCountFn @private=fn uint?(void* source);
alias PowerNextFn @private=fn CallbackKind?(void* source);
struct PowerDriver @private { PowerOpenFn open; PowerCloseFn close; PowerCountFn count; PowerNextFn next; }
struct CallbackRecord @private { void* capture; void* payload; typeid value_type; DeliverFn deliver; DropFn drop; ulong generation; bool active; }
struct Invocation @private { void* capture; void* payload; typeid value_type; ulong serial; CallbackKind kind; bool active; }
struct State @private
{
    MenuModel menus; ulong menu_revision;
    Phase phase; fault last_error;
    CallbackRecord[CALLBACK_COUNT] callbacks; Invocation invocation;
    ulong callback_generation,invocation_generation;
    bool busy,closing,mutating,quit_requested,quit_posted,quit_due;
    gpui::Deferred quit_deferred; QuitFn quit;
    PowerDriver power_driver; void* power_source;
    FacadeState* facade;
}

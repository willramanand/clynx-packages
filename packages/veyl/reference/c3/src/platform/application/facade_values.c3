// App facade values adapt pinned GPUI app.rs (QuitMode, CursorHideMode,
// restart, keyboard layout, notifications, jump list) and platform.rs
// ThermalState/PowerMode/SystemNotification (f0d896f2c18a543335eb155f729d36b624695591),
// Zed Industries, Apache-2.0. Bounded checked C3 representation is original.
module platform::application;
import gpui @public, gpui::action;
excuse { UNSUPPORTED, INVALID_ARGUMENT, LIMIT_EXCEEDED, PLATFORM_FAILED, MISSING_APP_IDENTITY, STALE_GUARD }
// DEFAULT resolves to LAST_WINDOW_CLOSED off macOS (app.rs QuitMode).
enum QuitMode : uint { DEFAULT, LAST_WINDOW_CLOSED, EXPLICIT }
enum CursorHideMode : uint { NEVER, ON_TYPING, ON_TYPING_AND_ACTION }
enum ThermalState : uint { NOMINAL, FAIR, SERIOUS, CRITICAL }
enum PowerMode : uint { HIGH_POWER, LOW_POWER }
const RESTART_ARGUMENT_LIMIT=64;
const RESTART_ARGUMENT_BYTES=4096;
const RESTART_ENCODED_BYTES=16384;
const RESTART_PATH_BYTES=4096;
const KEYBOARD_ID_BYTES=16;
const KEYBOARD_NAME_BYTES=512;
const APP_ID_UNITS=128;
const APP_ID_BYTES=512;
const APP_NAME_BYTES=256;
const IDLE_REASON_BYTES=256;
const IDLE_GUARD_LIMIT=16;
const NOTIFICATION_TAG_BYTES=256;
const NOTIFICATION_TEXT_BYTES=2048;
const NOTIFICATION_ACTION_LIMIT=5;
const NOTIFICATION_ACTION_BYTES=256;
const ACTIVE_NOTIFICATION_LIMIT=32;
const DOCK_MENU_LIMIT=16;
const DOCK_NAME_BYTES=256;
const DOCK_ACTION_QUEUE=16;
const JUMP_ENTRY_LIMIT=32;
const JUMP_PATH_LIMIT=8;
const JUMP_PATH_BYTES=1024;
// INFOTIPSIZE: shell link descriptions carry the joined path list.
const JUMP_DESCRIPTION_UNITS=1024;
const JUMP_REMOVED_LIMIT=16;
const JUMP_REMOVED_BYTES=JUMP_REMOVED_LIMIT*3*JUMP_DESCRIPTION_UNITS;
const JUMP_STORAGE_BYTES=JUMP_ENTRY_LIMIT*3*JUMP_DESCRIPTION_UNITS;

struct KeyboardLayout { char[KEYBOARD_ID_BYTES] id_storage; char[KEYBOARD_NAME_BYTES] name_storage; uint id_length,name_length; }
fn String KeyboardLayout.id(&self) => (String)self.id_storage[:self.id_length];
fn String KeyboardLayout.name(&self) => (String)self.name_storage[:self.name_length];
struct DockMenuItem { String name; gpui::action::Id action; }
struct JumpListEntry { String[] paths; }
struct NotificationAction { String id,label; }
struct SystemNotification { String tag,title,body; NotificationAction[] actions; }
struct NotificationResponse
{ char[NOTIFICATION_TAG_BYTES] tag_storage; char[NOTIFICATION_ACTION_BYTES] action_storage; uint tag_length,action_length; bool has_action; }
fn String NotificationResponse.tag(&self) => (String)self.tag_storage[:self.tag_length];
// Empty when the notification body (not a button) was activated.
fn String NotificationResponse.action_id(&self) => (String)self.action_storage[:self.action_length];
// Caller storage for user-removed jump-list entries; copied, validated paths.
struct RemovedJumpList
{
    char[JUMP_REMOVED_BYTES] storage;
    uint[JUMP_REMOVED_LIMIT*JUMP_PATH_LIMIT] starts,lengths;
    uint[JUMP_REMOVED_LIMIT] first,path_counts;
    uint count,rejected,used;
}
fn uint RemovedJumpList.path_count(&self,uint entry) => entry<self.count?self.path_counts[entry]:0;
fn String? RemovedJumpList.path(&self,uint entry,uint index)
{
    if (entry>=self.count || index>=self.path_counts[entry]) return INVALID_ARGUMENT~;
    uint slot=self.first[entry]+index;
    return (String)self.storage[self.starts[slot]:self.lengths[slot]];
}
// Explicit release handle; assignment does not retain the power request.
struct IdleSleepGuard { Runtime* runtime; ulong identity,generation; uint slot; }

// Raw native packets (private ABI, see native/app_facade.h).
struct RawLayout @private { ushort[16] id; uint id_length; ushort[256] name; uint name_length; }
struct RawResponse @private { char[16] tag; uint length,truncated; ushort[512] units; }
struct JumpLink @private { char* arguments; uint arguments_length; char* description; uint description_length; char* title; uint title_length; uint folder_icon; }
struct RawRemoved @private { uint count,overflow; uint[JUMP_REMOVED_LIMIT] lengths; ushort[JUMP_REMOVED_LIMIT*JUMP_DESCRIPTION_UNITS] units; }

alias RestartSpawnFn @private=fn void?(String path,String arguments);
alias LayoutQueryFn @private=fn int(RawLayout* output);
alias LayoutSerialFn @private=fn ulong();
alias AutoHideFn @private=fn int();
alias PackageFn @private=fn bool();
alias IdentityFn @private=fn void?(String identifier);
alias IdleOpenFn @private=fn void*?(String reason);
alias IdleCloseFn @private=fn void(void* request);
alias BeepFn @private=fn void();
alias ToastOpenFn @private=fn void?(bool packaged,String identifier,String name);
alias ToastShowFn @private=fn void*?(String xml,String tag);
alias ToastHideFn @private=fn void?(void* toast);
alias ToastReleaseFn @private=fn void(void* toast);
alias ResponseCountFn @private=fn uint?();
alias ResponseNextFn @private=fn void?(RawResponse* output);
alias JumpBeginFn @private=fn void*?(RawRemoved* output);
alias JumpCommitFn @private=fn void?(void* list,JumpLink[] recent,JumpLink[] tasks);
alias JumpAbortFn @private=fn void(void* list);
alias ShutdownFn @private=fn void();
// Null source = live query; else the open power source's cached value.
alias PowerModeFn @private=fn PowerMode?(void* source);
struct FacadeDriver @private
{
    RestartSpawnFn restart; LayoutQueryFn layout; LayoutSerialFn layout_serial; AutoHideFn auto_hide;
    PackageFn packaged; IdentityFn identity; IdleOpenFn idle_open; IdleCloseFn idle_close; BeepFn beep;
    ToastOpenFn toast_open; ToastShowFn toast_show; ToastHideFn toast_hide; ToastReleaseFn toast_release;
    ResponseCountFn response_count; ResponseNextFn response_next;
    JumpBeginFn jump_begin; JumpCommitFn jump_commit; JumpAbortFn jump_abort; ShutdownFn shutdown; PowerModeFn power_mode;
}
struct IdleSlot @private { void* request; ulong generation; }
struct ActiveToast @private { char[16] hashed; char[NOTIFICATION_TAG_BYTES] tag; uint tag_length; void* toast; ulong sequence; }
struct DockEntry @private { char[DOCK_NAME_BYTES] name; uint name_length; gpui::action::Id action; }
struct StoredJumpEntry @private { uint[JUMP_PATH_LIMIT] starts,lengths; uint count; }
struct FacadeState @private
{
    FacadeDriver driver;
    QuitMode quit_mode; CursorHideMode cursor_hide_mode;
    char[RESTART_PATH_BYTES] restart_path; uint restart_path_length;
    char[RESTART_ENCODED_BYTES] restart_arguments; uint restart_arguments_length;
    gpui::Deferred restart_deferred; bool restart_pending,restart_due,restart_observers_due;
    char[RESTART_PATH_BYTES] pending_path; uint pending_path_length;
    char[RESTART_ENCODED_BYTES] pending_arguments; uint pending_arguments_length;
    char[APP_ID_BYTES] app_id; char[APP_NAME_BYTES] app_name; uint app_id_length,app_name_length;
    bool has_identity,packaged,notifier_ready;
    ulong layout_serial;
    IdleSlot[IDLE_GUARD_LIMIT] idle; ulong idle_generation;
    ActiveToast[ACTIVE_NOTIFICATION_LIMIT] toasts; ulong toast_sequence;
    NotificationResponse response; bool response_active;
    DockEntry[DOCK_MENU_LIMIT] dock; uint dock_count;
    uint[DOCK_ACTION_QUEUE] dock_queue; uint dock_queue_count;
    char[JUMP_STORAGE_BYTES] jump_storage; uint jump_used;
    StoredJumpEntry[JUMP_ENTRY_LIMIT] jump_entries; uint jump_count;
    uint rejected_inputs;
}

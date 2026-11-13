// Copied Windows creation/state/controls adapt pinned GPUI PlatformWindow.
// Zed Industries, Apache-2.0. Checked C3 ownership and bounded values original.
module platform::windowing;
import text::unicode, std::math;
excuse { INVALID_OPTIONS, INVALID_STATE, UNAVAILABLE, STALE_CLOSE_REQUEST, WINDOW_CLOSED }
enum Kind : uint { NORMAL, DIALOG, POPUP }
enum OpenState : uint { WINDOWED,MAXIMIZED,FULLSCREEN }
enum Command : uint { ACTIVATE, MINIMIZE, MAXIMIZE, RESTORE, TOGGLE_FULLSCREEN, SHOW, HIDE }
enum DpiAwareness : uint { UNAWARE, SYSTEM, PER_MONITOR, PER_MONITOR_V2, UNKNOWN }
// Requested styles. Windows aliases/fallbacks match pinned GPUI util.rs.
enum CursorStyle : uint { ARROW, IBEAM, CROSSHAIR, CLOSED_HAND, OPEN_HAND, POINTING_HAND,
    RESIZE_LEFT, RESIZE_RIGHT, RESIZE_LEFT_RIGHT, RESIZE_UP, RESIZE_DOWN, RESIZE_UP_DOWN,
    RESIZE_UP_LEFT_DOWN_RIGHT, RESIZE_UP_RIGHT_DOWN_LEFT, RESIZE_COLUMN, RESIZE_ROW,
    IBEAM_VERTICAL, OPERATION_NOT_ALLOWED, DRAG_LINK, DRAG_COPY, CONTEXTUAL_MENU }
// Bounds describe the client rectangle in the caller's Win32 coordinate space,
// including OS DPI virtualization when applicable. Native options/state stay raw.
// Host converts queried client extent/pointers to logical Tree coordinates;
// standalone clients choose their explicit logical/device conversion.
struct Bounds { int x,y; uint width,height; }
// Restore geometry stays in the same explicit caller client/screen coordinates.
struct WindowBounds {OpenState state;Bounds restore;}
fn bool WindowBounds.valid(self)=>((uint)self.state<=2&&self.restore.valid());
fn Bounds? WindowBounds.get_bounds(self)
{if(!self.valid())return INVALID_OPTIONS~;return self.restore;}
fn WindowBounds? window_bounds(OpenState state,Bounds restore)
{WindowBounds result={state,restore};if(!result.valid())return INVALID_OPTIONS~;return result;}
struct CloseRequest { ulong window,sequence; }
struct Options
{
    char[256] title_storage; uint title_length;
    Bounds bounds; uint min_width,min_height; Kind kind;
    bool positioned,resizable,minimizable,show,focus,titlebar,close_requests;
    char[128] display_storage; uint display_length;
    ChromeMode chrome;
    // Controls custom drag/button hit regions, not arbitrary OS window moves.
    bool movable;
    BackgroundAppearance background;
    OpenState initial_state;
}
struct State
{
    Bounds bounds,restore_bounds;
    uint dpi; float scale; DpiAwareness awareness;
    bool visible,active,minimized,maximized,fullscreen;
    CloseRequest close_request;
    char[128] display_storage; uint display_length;
    char[256] title_storage; uint title_length;
}
fn bool valid_name(String name,uint limit) @private
{
    if (name.len>limit || !unicode::valid_utf8(name)) return false;
    foreach (byte : name) if (!byte || byte<32 || byte==127) return false;
    return true;
}
fn bool Bounds.valid(self,bool allow_empty=false)
{
    return (allow_empty || (self.width && self.height)) && self.width<=16384 && self.height<=16384 &&
        math::abs((long)self.x)<=1000000 && math::abs((long)self.y)<=1000000 &&
        math::abs((long)self.x+self.width)<=1016384 && math::abs((long)self.y+self.height)<=1016384;
}
fn Options? Options.canonical(self)
{
    if (self.title_length>=self.title_storage.len || self.display_length>=self.display_storage.len || (uint)self.kind>2 ||
        !self.bounds.valid() || self.min_width>16384 || self.min_height>16384 || (!self.min_width != !self.min_height) ||
        !valid_name((String)self.title_storage[:self.title_length],255) || !valid_name((String)self.display_storage[:self.display_length],127)) return INVALID_OPTIONS~;
    if((uint)self.chrome>1 || (uint)self.background>4 || (uint)self.initial_state>2 || (self.chrome==ChromeMode.CLIENT&&(self.kind==Kind.POPUP||self.titlebar)))return INVALID_OPTIONS~;
    return self;
}
fn Options? options(String title="GPUI C3",uint width=960,uint height=640)
{
    if (!valid_name(title,255)) return INVALID_OPTIONS~;
    Options result={.bounds={0,0,width,height},.resizable=true,.minimizable=true,.show=true,.focus=true,.titlebar=true,.movable=true};
    foreach (i,byte : title) result.title_storage[i]=byte; result.title_length=(uint)title.len;
    return result.canonical();
}
fn Options? Options.with_title(self,String title)
{
    if (!valid_name(title,255)) return INVALID_OPTIONS~;
    self.title_storage={}; self.title_length=(uint)title.len;
    foreach (i,byte : title) self.title_storage[i]=byte;
    return self.canonical();
}
fn Options? Options.with_window_bounds(self,WindowBounds bounds)
{if(!bounds.valid())return INVALID_OPTIONS~;self.bounds=bounds.restore;self.positioned=true;self.initial_state=bounds.state;return self.canonical();}
fn Options? Options.on_display(self,String display)
{
    if (!valid_name(display,127)) return INVALID_OPTIONS~;
    self.display_storage={}; self.display_length=(uint)display.len;
    foreach (i,byte : display) self.display_storage[i]=byte;
    return self.canonical();
}
fn bool State.valid(&self)
{
    return self.bounds.valid(true) && self.restore_bounds.valid(true) && self.dpi>=1 && self.dpi<=9600 && (uint)self.awareness<=4 &&
        math::is_finite(self.scale) && self.scale==(float)self.dpi/96.0f && self.display_length<128 && self.title_length<256 &&
        valid_name((String)self.display_storage[:self.display_length],127) && valid_name((String)self.title_storage[:self.title_length],255) &&
        ((!self.close_request.window && !self.close_request.sequence) || (self.close_request.window && self.close_request.sequence));
}
fn String? State.title(&self)
{ if (!self.valid()) return INVALID_STATE~; return (String)self.title_storage[:self.title_length]; }
fn String? State.display_name(&self)
{ if (!self.valid()) return INVALID_STATE~; return (String)self.display_storage[:self.display_length]; }
fn bool CloseRequest.present(self) => self.window && self.sequence;
fn WindowBounds? State.window_bounds(&self)
{if(!self.valid()||!self.restore_bounds.valid())return INVALID_STATE~;return {.state=self.fullscreen?OpenState.FULLSCREEN:self.maximized?OpenState.MAXIMIZED:OpenState.WINDOWED,.restore=self.restore_bounds};}

module platform::desktop;
import platform::windowing, accessibility;
alias OpenOptionsFn=fn void*?(void* user,windowing::Options options);
alias WindowQueryFn=fn windowing::State?(void* user,void* target);
alias WindowCommandFn=fn void?(void* user,void* target,windowing::Command command);
alias WindowTitleFn=fn void?(void* user,void* target,String title);
alias WindowResizeFn=fn void?(void* user,void* target,uint width,uint height);
alias WindowCloseFn=fn void?(void* user,void* target,windowing::CloseRequest request,bool accept);
alias WindowCursorFn=fn void?(void* user,void* target,windowing::CursorStyle style);
alias WindowCursorQueryFn=fn windowing::CursorStyle?(void* user,void* target);
alias AccessibilityPublishFn=fn accessibility::ProviderStatus?(void* user,void* target,accessibility::Snapshot* snapshot);
alias AccessibilityStatusFn=fn accessibility::ProviderStatus?(void* user,void* target);
alias AccessibilityInstallFn=fn accessibility::ProviderStatus?(void* user,void* target);
alias AccessibilityClearFn=fn void?(void* user,void* target);
alias AccessibilityDrainFn=fn uint?(void* user,void* target,accessibility::ActionRequest[] output);
struct TextRenderingCapabilities { bool subpixel,opaque; }
alias TextRenderingCapabilitiesFn=fn TextRenderingCapabilities?(void* user,void* target);
struct WindowServices { OpenOptionsFn open; WindowQueryFn query; WindowCommandFn command; WindowTitleFn title; WindowResizeFn resize; WindowCloseFn close; WindowCursorFn cursor; WindowCursorQueryFn cursor_query;
    AccessibilityPublishFn a11y_publish; AccessibilityStatusFn a11y_status; AccessibilityClearFn a11y_clear; AccessibilityDrainFn a11y_drain; AccessibilityInstallFn a11y_install; WindowChromeSetFn chrome_set; WindowChromeQueryFn chrome_query; WindowFrameSetFn frame_set; WindowFrameQueryFn frame_query; WindowFileDropFn file_drop; WindowFileDropQueryFn file_drop_query; WindowBackgroundSetFn background_set; WindowBackgroundQueryFn background_query; TextRenderingCapabilitiesFn text_rendering; PromptOpenFn prompt; ChoosePathFn choose_path; SavePathFn save_path; ChoosePathsFn choose_paths; }

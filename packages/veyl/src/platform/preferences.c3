// Theme classifier follows pinned GPUI Windows util.rs, Zed Industries,
// f0d896f2, Apache-2.0. Contrast/system-motion following are C3 SDK extensions.
module platform::preferences;
import platform::windowing;
excuse {UNAVAILABLE,READ_FAILED,APARTMENT_MISMATCH,BUSY,INVALID_SNAPSHOT}
enum Appearance : uint {LIGHT,DARK}
enum FollowPolicy : uint {MANUAL,FOLLOW_SYSTEM}
struct Snapshot {
    Appearance appearance;bool high_contrast,reduce_motion;
    uint foreground_rgb,background_rgb,accent_rgb;
    // COLOR_WINDOWTEXT/WINDOW form the user's contrast palette. UISettings
    // colors above remain exact source values, including in contrast mode.
    uint contrast_foreground_rgb,contrast_background_rgb;
    uint highlight_rgb,highlight_text_rgb,disabled_text_rgb;
}
fn bool Snapshot.valid(self)
{
    return (uint)self.appearance<=1&&self.foreground_rgb<=0xffffff&&self.background_rgb<=0xffffff&&self.accent_rgb<=0xffffff&&
        self.contrast_foreground_rgb<=0xffffff&&self.contrast_background_rgb<=0xffffff&&self.highlight_rgb<=0xffffff&&self.highlight_text_rgb<=0xffffff&&self.disabled_text_rgb<=0xffffff;
}
fn bool Snapshot.equals(self,Snapshot other)
{
    return self.appearance==other.appearance&&self.high_contrast==other.high_contrast&&self.reduce_motion==other.reduce_motion&&
        self.foreground_rgb==other.foreground_rgb&&self.background_rgb==other.background_rgb&&self.accent_rgb==other.accent_rgb&&
        self.contrast_foreground_rgb==other.contrast_foreground_rgb&&self.contrast_background_rgb==other.contrast_background_rgb&&self.highlight_rgb==other.highlight_rgb&&self.highlight_text_rgb==other.highlight_text_rgb&&self.disabled_text_rgb==other.disabled_text_rgb;
}
alias SnapshotReadFn @private=fn Snapshot?();
SnapshotReadFn snapshot_reader @private=&read_snapshot;
// Synchronous readonly query. Windows borrows the caller's compatible STA/MTA
// policy and balances only its own successful scoped WinRT initialization.
// Getter calls are sequential; only the copied result publication is atomic.
// No callback/subscription is retained. Other backends can report UNAVAILABLE.
fn Snapshot? snapshot()
{Snapshot result=snapshot_reader()!;if(!result.valid())return INVALID_SNAPSHOT~;return result;}
struct FrameBinding @private {FollowPolicy policy;Snapshot snapshot;windowing::FrameAppearance manual;bool known,dirty;}
struct FramePreferenceStatus {FollowPolicy policy;bool has_snapshot;Snapshot snapshot;windowing::FrameAppearance manual;windowing::FrameAppearanceStatus applied;}
// Explicit C3 following policy: preserve custom corner/color choices, follow
// source dark classification, relinquish custom colors under high contrast.
// MANUAL restores the saved base; explicit frame/motion setters stop following.
fn windowing::FrameAppearance? frame_appearance(windowing::FrameAppearance manual,Snapshot value)
{
    manual=manual.canonical()!;if(!value.valid())return INVALID_SNAPSHOT~;
    windowing::FrameAppearance result=manual;result.dark=value.appearance==Appearance.DARK;
    if(value.high_contrast){result.border={};result.caption={};result.text={};}
    return result;
}
fn bool same_frame(windowing::FrameAppearance a,windowing::FrameAppearance b) @private
{return a.dark==b.dark&&a.corners==b.corners&&a.border.mode==b.border.mode&&a.border.rgb==b.border.rgb&&a.caption.mode==b.caption.mode&&a.caption.rgb==b.caption.rgb&&a.text.mode==b.text.mode&&a.text.rgb==b.text.rgb;}

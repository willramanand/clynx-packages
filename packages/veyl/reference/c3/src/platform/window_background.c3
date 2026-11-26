// Selected GPUI WindowBackgroundAppearance / gpui_windows window.rs behavior,
// Zed f0d896f2c18a543335eb155f729d36b624695591, Apache-2.0.
module platform::windowing;
import render::color;
enum BackgroundAppearance : uint { OPAQUE,TRANSPARENT,BLURRED,MICA,MICA_ALT }
enum SurfaceTransparency : uint { UNKNOWN,UNSUPPORTED,PREMULTIPLIED }
fn color::Linear? BackgroundAppearance.clear_color(self)
{if((uint)self>4)return INVALID_OPTIONS~;return self==BackgroundAppearance.OPAQUE?(color::Linear){1,1,1,1}:(color::Linear){};}
// API acceptance does not establish a visible compositor effect. Native-only
// queries have UNKNOWN surface support; renderer queries add actual capability.
struct BackgroundStatus
{BackgroundAppearance requested;bool configured,available,accepted;SurfaceTransparency surface;}
fn bool BackgroundStatus.valid(self)
{
    return (uint)self.requested<=4 && (uint)self.surface<=2 && (!self.accepted || self.available) &&
        (self.configured || (self.requested==BackgroundAppearance.OPAQUE && !self.available && !self.accepted));
}

module platform::desktop;
import platform::windowing;
alias WindowBackgroundSetFn=fn windowing::BackgroundStatus?(void* user,void* target,windowing::BackgroundAppearance appearance);
alias WindowBackgroundQueryFn=fn windowing::BackgroundStatus?(void* user,void* target);

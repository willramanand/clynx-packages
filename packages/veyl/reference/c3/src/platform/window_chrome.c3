// Copied custom client chrome and explicit DWM frame requests. Hit semantics
// adapt pinned gpui_windows/events.rs at f0d896f2, Zed Industries Apache-2.0.
module platform::windowing;
import std::math;
excuse { STALE_CHROME }
const CHROME_REGION_LIMIT=32;
enum ChromeMode : uint { SYSTEM,CLIENT }
enum ChromeHit : uint { CLIENT,DRAG,MINIMIZE,MAXIMIZE,CLOSE }
struct ChromeBounds { float x,y,width,height; }
struct ChromeRegion { ChromeBounds bounds; ChromeHit hit; }
// Caller Win32 client pixels, matching State.bounds width/height and DPI.
// Physical under a PMv2 host; another embedding policy may virtualize them.
// Last matching region wins; CLIENT regions cut interactive holes in DRAG.
// The OS does not rescale these values. Republish after size/DPI/fullscreen.
// Re-publishing identical current geometry preserves an in-flight native press.
struct ChromeLayout { ChromeRegion[CHROME_REGION_LIMIT] regions;uint count,width,height,dpi; }
struct ChromeStatus { ChromeMode mode;ChromeHit hover,pressed;bool regions_ready;uint width,height,dpi,regions; }
enum CornerStyle : uint { DEFAULT,SQUARE,ROUND,ROUND_SMALL }
enum FrameColorMode : uint { DEFAULT,CUSTOM,NONE }
struct FrameColor { FrameColorMode mode;uint rgb; }
struct FrameAppearance { bool dark;CornerStyle corners;FrameColor border,caption,text; }
struct FrameAccepted { bool dark,corners,border,caption,text; }
// Accepted means DwmSetWindowAttribute accepted that request, not proof of its
// visible effect. Attributes are independent; partial OS updates do not roll back.
struct FrameAppearanceStatus { FrameAppearance requested;FrameAccepted accepted;bool configured; }
fn bool ChromeBounds.valid(self)
{
    return math::is_finite(self.x)&&math::is_finite(self.y)&&math::is_finite(self.width)&&math::is_finite(self.height)&&
        self.width>=0&&self.height>=0&&math::abs((double)self.x)<=16384&&math::abs((double)self.y)<=16384&&
        self.width<=16384&&self.height<=16384&&math::abs((double)self.x+self.width)<=32768&&math::abs((double)self.y+self.height)<=32768;
}
// Explicit logical-to-caller-pixel conversion. The caller supplies the scale
// appropriate for its awareness policy; this function never changes that policy.
fn ChromeBounds? chrome_bounds(float x,float y,float width,float height,float scale=1)
{
    if(!math::is_finite(scale)||scale<=0||scale>8)return INVALID_OPTIONS~;
    ChromeBounds source={x,y,width,height};if(!source.valid())return INVALID_OPTIONS~;
    double dx=(double)x*scale;double dy=(double)y*scale;double dw=(double)width*scale;double dh=(double)height*scale;
    ChromeBounds result={(float)dx,(float)dy,(float)dw,(float)dh};if(!result.valid())return INVALID_OPTIONS~;return result;
}
fn ChromeLayout? ChromeLayout.canonical(self)
{
    if(self.count>CHROME_REGION_LIMIT||self.width>16384||self.height>16384||!self.dpi||self.dpi>9600||
        (self.count&&(!self.width||!self.height)))return INVALID_OPTIONS~;
    for(uint i=0;i<self.count;i++)if(!self.regions[i].bounds.valid()||(uint)self.regions[i].hit>4)return INVALID_OPTIONS~;
    return self;
}
fn ChromeLayout? chrome_layout(State state,ChromeRegion[] regions)
{
    if(!state.valid())return INVALID_STATE~;if(regions.len>CHROME_REGION_LIMIT)return INVALID_OPTIONS~;
    ChromeLayout result={.count=(uint)regions.len,.width=state.bounds.width,.height=state.bounds.height,.dpi=state.dpi};
    foreach(i,region:regions)result.regions[i]=region;return result.canonical();
}
fn bool ChromeStatus.valid(self)
{
    return (uint)self.mode<=1&&(uint)self.hover<=4&&(uint)self.pressed<=4&&self.width<=16384&&self.height<=16384&&
        self.dpi>=1&&self.dpi<=9600&&self.regions<=CHROME_REGION_LIMIT&&
        (self.regions_ready||(!self.regions&&self.hover==ChromeHit.CLIENT&&self.pressed==ChromeHit.CLIENT))&&
        (self.mode==ChromeMode.CLIENT || (!self.regions_ready&&!self.regions&&self.hover==ChromeHit.CLIENT&&self.pressed==ChromeHit.CLIENT));
}
fn FrameColor frame_rgb(uint rgb)=>{FrameColorMode.CUSTOM,rgb};
fn FrameColor frame_color_none()=>{.mode=FrameColorMode.NONE};
fn bool FrameColor.valid(self,bool border=false)
{return (uint)self.mode<=2&&self.rgb<=0xffffff&&(self.mode==FrameColorMode.CUSTOM||!self.rgb)&&(self.mode!=FrameColorMode.NONE||border);}
fn FrameAppearance? FrameAppearance.canonical(self)
{if((uint)self.corners>3||!self.border.valid(true)||!self.caption.valid()||!self.text.valid())return INVALID_OPTIONS~;return self;}
fn bool FrameAppearanceStatus.valid(self)
{
    if(catch self.requested.canonical())return false;
    return self.configured || (!self.accepted.dark&&!self.accepted.corners&&!self.accepted.border&&!self.accepted.caption&&!self.accepted.text&&
        !self.requested.dark&&self.requested.corners==CornerStyle.DEFAULT&&self.requested.border.mode==FrameColorMode.DEFAULT&&
        self.requested.caption.mode==FrameColorMode.DEFAULT&&self.requested.text.mode==FrameColorMode.DEFAULT);
}
fn Options? Options.with_chrome(self,ChromeMode mode)
{self.chrome=mode;if(mode==ChromeMode.CLIENT)self.titlebar=false;return self.canonical();}

module platform::desktop;
import platform::windowing;
alias WindowChromeSetFn=fn void?(void* user,void* target,windowing::ChromeLayout layout);
alias WindowChromeQueryFn=fn windowing::ChromeStatus?(void* user,void* target);
alias WindowFrameSetFn=fn windowing::FrameAccepted?(void* user,void* target,windowing::FrameAppearance appearance);
alias WindowFrameQueryFn=fn windowing::FrameAppearanceStatus?(void* user,void* target);

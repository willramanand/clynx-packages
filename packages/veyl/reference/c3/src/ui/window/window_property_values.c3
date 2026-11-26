// Selected WindowVisibility/WindowAppearance/display observer contracts from
// GPUI platform.rs/window.rs, Zed f0d896f2c18a543335eb155f729d36b624695591,
// Apache-2.0. Copied C3 descriptors do not own platform objects or set DPI policy.
module ui::windows;
import platform::displays @public;
alias observed_displays=module platform::displays;
excuse { PROPERTY_UNAVAILABLE, INVALID_WINDOW_PROPERTY }
enum WindowVisibility : uint { VISIBLE,HIDDEN }
// Preserve source enum ordering; Windows reports LIGHT or DARK.
enum WindowAppearance : uint { LIGHT,VIBRANT_LIGHT,DARK,VIBRANT_DARK }
enum WindowPropertyKind : uint { VISIBILITY,APPEARANCE,DISPLAY,BUTTON_LAYOUT }
struct WindowDisplay
{
    bool present;
    observed_displays::DpiAwareness awareness;
    observed_displays::Info info;
}
struct WindowProperties
{
    bool visibility_known,appearance_known,display_known;
    WindowVisibility visibility;
    WindowAppearance appearance;
    WindowDisplay display;
}
struct WindowPropertyChange {WindowPropertyKind kind;WindowProperties state;ulong serial;}
fn bool WindowDisplay.valid(&self)
{
    if((uint)self.awareness>2)return false;
    if(self.present)return self.info.valid();
    return !self.info.name_length && !self.info.bounds.width && !self.info.bounds.height &&
        !self.info.bounds.x && !self.info.bounds.y && !self.info.work_area.x && !self.info.work_area.y &&
        !self.info.work_area.width && !self.info.work_area.height && !self.info.preferred_scale_percent &&
        !self.info.primary && !self.info.refresh_interval_known && !self.info.refresh_interval_ns;
}
fn bool WindowProperties.valid(&self)
{return (uint)self.visibility<=1 && (uint)self.appearance<=3 && self.display.valid();}
fn bool same_display(WindowDisplay* a,WindowDisplay* b) @private
{
    if(a.present!=b.present || a.awareness!=b.awareness)return false;
    if(!a.present)return true;
    observed_displays::Info* x=&a.info;observed_displays::Info* y=&b.info;
    if(x.name_length!=y.name_length || x.bounds.x!=y.bounds.x || x.bounds.y!=y.bounds.y ||
        x.bounds.width!=y.bounds.width || x.bounds.height!=y.bounds.height ||
        x.work_area.x!=y.work_area.x || x.work_area.y!=y.work_area.y || x.work_area.width!=y.work_area.width ||
        x.work_area.height!=y.work_area.height || x.preferred_scale_percent!=y.preferred_scale_percent ||
        x.primary!=y.primary || x.refresh_interval_known!=y.refresh_interval_known ||
        x.refresh_interval_ns!=y.refresh_interval_ns)return false;
    for(uint i=0;i<x.name_length;i++)if(x.name_storage[i]!=y.name_storage[i])return false;
    return true;
}

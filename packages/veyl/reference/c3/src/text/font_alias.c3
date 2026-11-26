// Exact virtual family mapping adapts pinned GPUI text_system.rs,
// Zed Industries, Apache-2.0. Returned strings are borrowed, never owners.
module text;
fn String font_name_with_fallbacks(String name,String system)
{
    switch (name)
    {
        case ".SystemUIFont": return system;
        case ".ZedSans": return "IBM Plex Sans";
        case "Zed Plex Sans": return "IBM Plex Sans";
        case ".ZedMono": return "Lilex";
        case "Zed Plex Mono": return "Lilex";
        default: return name;
    }
}

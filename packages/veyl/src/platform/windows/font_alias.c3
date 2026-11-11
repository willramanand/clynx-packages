// Read-only system font lookup adapts pinned GPUI gpui_windows/direct_write.rs,
// Zed Industries, Apache-2.0. Copied process snapshot and strict decode are C3 policy.
module platform::windows::dwrite @private;
import text @public;
struct NativeLogFont
{
    int height,width,escapement,orientation,weight;
    char italic,underline,strikeout,charset,out_precision,clip_precision,quality,pitch;
    ushort[32] family;
}
const uint ICON_TITLE_FONT=0x001f;
const uint STRICT_UTF16=128;
extern fn int system_parameters(uint action,uint size,void* output,uint flags) @cname("SystemParametersInfoW");
alias SystemFontQuery=fn int(uint,uint,void*,uint);
SystemFontQuery system_font_query=&system_parameters;
struct UiFamilySnapshot { text::Font font; bool ready; }
UiFamilySnapshot ui_family_snapshot;
fn text::Font read_system_ui_font()
{
    NativeLogFont info;
    if (!system_font_query(ICON_TITLE_FONT,NativeLogFont::size,&info,0)) return text::font("Segoe UI")!!;
    uint length;
    while (length<info.family.len && info.family[length]) length++;
    if (!length) return text::font("Segoe UI")!!;
    char[128] buffer;
    int count=from_utf16(65001,STRICT_UTF16,&info.family[0],(int)length,&buffer[0],127,null,null);
    if (count<=0) return text::font("Segoe UI")!!;
    text::Font? selected=text::font((String)buffer[:count]);
    if (catch selected) return text::font("Segoe UI")!!;
    return selected;
}
fn String system_ui_family()
{
    if (!ui_family_snapshot.ready)
    { ui_family_snapshot.font=read_system_ui_font(); ui_family_snapshot.ready=true; }
    return (String)ui_family_snapshot.font.storage[:ui_family_snapshot.font.length];
}
fn bool family_to_utf16(String logical,ushort[] output)
{
    if (output.len<128 || !logical.len || logical.len>text::FAMILY_LIMIT) return false;
    String system=logical==".SystemUIFont" ? system_ui_family() : "";
    String family=text::font_name_with_fallbacks(logical,system);
    int length=to_utf16(65001,8,family.ptr,(int)family.len,output.ptr,127);
    if (length<=0) return false;
    output[length]=0; return true;
}

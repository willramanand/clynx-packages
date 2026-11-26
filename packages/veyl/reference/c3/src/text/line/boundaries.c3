// Source FontRun boundaries include paint changes even when font IDs match.
// GPUI text_system.rs/Windows line_layout policy, Zed, Apache-2.0.
module text;
import text::unicode;
struct LineBoundaries @private { uint[FONT_RUN_LIMIT] lengths; uint count; }
fn bool same_boundaries(LineBoundaries a,LineBoundaries b) @private
{
    if (a.count!=b.count) return false;
    foreach (i,length : a.lengths[:a.count]) if (length!=b.lengths[i]) return false;
    return true;
}
fn void? valid_boundaries(String value,LineBoundaries boundaries) @private
{
    if (boundaries.count>FONT_RUN_LIMIT) return INVALID_TEXT~;
    if (!boundaries.count) return;
    uint offset=0;
    foreach (length : boundaries.lengths[:boundaries.count])
    {
        if (!length || length>value.len-offset) return INVALID_TEXT~;
        offset+=length; (void)unicode::utf16_offset(value,offset)!;
    }
    if (offset!=value.len) return INVALID_TEXT~;
}

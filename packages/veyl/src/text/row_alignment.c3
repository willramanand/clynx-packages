// Selected offsets follow pinned GPUI text_system/line.rs aligned_origin_x.
// Copyright Zed Industries, Apache-2.0. Copied C3 admission is original.
module text;
import std::math;
enum TextAlignment : uint { START, CENTER, END }
fn float? row_alignment_offset(float row_width,float width,TextAlignment alignment=TextAlignment.START)
{
    if ((uint)alignment>(uint)TextAlignment.END || !math::is_finite(width) || !math::is_finite(row_width) || width<0 || row_width<0 || width>1000000 || row_width>1000000) return INVALID_TEXT~;
    switch (alignment)
    {
        case TextAlignment.CENTER: return (width-row_width)/2;
        case TextAlignment.END: return width-row_width;
        default: return 0;
    }
}

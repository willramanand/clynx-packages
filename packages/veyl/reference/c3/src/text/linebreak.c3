// ICU configuration follows pinned GPUI LineWrapper::break_indices.
module text;
import text::linebreak::raw @public, text::unicode;
struct LineBreaks { uint[MAX_TEXT+1] offsets; uint count; }
fn LineBreaks? line_breaks(String value)
{
    if (value.len>MAX_TEXT || !unicode::valid_utf8(value)) return INVALID_TEXT~;
    if (raw::abi()!=1) return TEXT_FAILED~;
    LineBreaks result;
    if (raw::breaks(value.ptr,(usz)value.len,&result.offsets[0],(usz)result.offsets.len,&result.count)) return TEXT_FAILED~;
    if (!result.count || result.count>result.offsets.len || result.offsets[0] || result.offsets[result.count-1]!=(uint)value.len) return TEXT_FAILED~;
    foreach (i,offset : result.offsets[:result.count])
    {
        if (offset>value.len || (i && offset<=result.offsets[i-1]) || (offset<value.len && (value[offset]&0xc0)==0x80)) return TEXT_FAILED~;
    }
    return result;
}

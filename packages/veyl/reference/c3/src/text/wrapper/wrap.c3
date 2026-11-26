// Boundary order and continuation indentation follow pinned GPUI LineWrapper.
// Zed Industries, Apache-2.0. Eager copied C3 result replaces the Rust iterator.
module text;
import text::unicode, text::grapheme, std::math;
struct WrapperCandidate @private { uint scalar,len; float width; bool element; }
struct WrapperWork @private
{
    char[MAX_TEXT] bytes; uint length;
    WrapperCandidate[MAX_TEXT] candidates; uint count;
}
fn WrapperWork? wrapper_fragments(LineFragment[] fragments) @private
{
    if (fragments.len>MAX_TEXT) return TEXT_FULL~;
    WrapperWork work;
    foreach (fragment : fragments)
    {
        if (fragment.kind==LineFragmentKind.TEXT)
        {
            if (!unicode::valid_utf8(fragment.text)) return INVALID_TEXT~;
            if (fragment.text.len>(sz)(MAX_TEXT-work.length)) return TEXT_FULL~;
            foreach (byte : fragment.text) work.bytes[work.length++]=byte;
            uint cursor=0;
            while (cursor<fragment.text.len)
            {
                if (work.count==MAX_TEXT) return TEXT_FULL~;
                uint start=cursor; uint scalar=truncation_scalar(fragment.text,&cursor);
                work.candidates[work.count++]={.scalar=scalar,.len=cursor-start};
            }
        }
        else if (fragment.kind==LineFragmentKind.ELEMENT)
        {
            wrapper_width_valid(fragment.width)!;
            if (fragment.len_utf8>MAX_TEXT-work.length || work.count==MAX_TEXT) return TEXT_FULL~;
            for (uint i=0;i<fragment.len_utf8;i++) work.bytes[work.length++]='a';
            work.candidates[work.count++]={.len=fragment.len_utf8,.width=fragment.width,.element=true};
        }
        else { return INVALID_TEXT~; }
    }
    return work;
}
fn WrapperBoundaries? LineWrapperHandle.wrap_line(self,LineFragment[] fragments,float wrap_width,IndentAdjustment adjustment={}) @noinline
{
    WrapperData* data=wrapper_data(self)!; wrapper_width_valid(wrap_width)!;
    if (adjustment.mode!=IndentMode.NO_INDENT && adjustment.mode!=IndentMode.SAME_INDENT && adjustment.mode!=IndentMode.EXTRA_COLUMNS) return INVALID_TEXT~;
    WrapperWork work=wrapper_fragments(fragments)!;
    String value=(String)work.bytes[:work.length];
    LineBreaks breaks=line_breaks(value)!;
    grapheme::Boundaries graphemes=grapheme::boundaries(value)!;
    WrapperBoundaries result;
    float width=0; float candidate_width=0; float before_grapheme=0;
    uint first_non_whitespace=0; uint base_indent=0; uint last_candidate=0; uint last_wrap=0; uint index=0; uint grapheme_ix=0;
    uint break_cursor=0; uint grapheme_cursor=0;
    bool first_set=false; bool indent_set=false;
    foreach (candidate : work.candidates[:work.count])
    {
        uint ix=index; index+=candidate.len;
        // Source grapheme_indices contains starts, excluding the terminal offset.
        // This matters for a zero-byte inline element at the end of the text.
        while (grapheme_cursor+1<graphemes.count && graphemes.offsets[grapheme_cursor]<ix) grapheme_cursor++;
        bool is_grapheme=grapheme_cursor+1<graphemes.count && graphemes.offsets[grapheme_cursor]==ix;
        if (is_grapheme) { grapheme_cursor++; grapheme_ix=ix; before_grapheme=width; }
        bool is_break=break_cursor<breaks.count && breaks.offsets[break_cursor]==ix;
        if (is_break) break_cursor++;
        if (is_break && is_grapheme && first_set) { last_candidate=ix; candidate_width=width; }
        float item_width=candidate.width;
        if (!candidate.element)
        {
            if (candidate.scalar=='\n') continue;
            if (candidate.scalar!=' ' && !first_set) { first_set=true; first_non_whitespace=ix; }
            item_width=wrapper_char_width(self,data,candidate.scalar)!;
        }
        else if (!first_set) { first_set=true; first_non_whitespace=ix; }
        width+=item_width;
        if (!math::is_finite(width)) return TEXT_FULL~;
        if (width<=wrap_width || grapheme_ix<=last_wrap) continue;
        bool at_candidate=last_candidate>last_wrap && width-candidate_width<=wrap_width;
        float carried=at_candidate ? width-candidate_width : width-before_grapheme;
        if (!indent_set && first_set)
        { base_indent=math::min((uint)LINE_WRAPPER_MAX_INDENT,first_non_whitespace>last_wrap ? first_non_whitespace-last_wrap : 0); indent_set=true; }
        uint next_indent=0;
        if (adjustment.mode==IndentMode.SAME_INDENT && indent_set) next_indent=base_indent;
        if (adjustment.mode==IndentMode.EXTRA_COLUMNS && indent_set)
        {
            uint proposal=adjustment.extra>uint::max-base_indent ? uint::max : base_indent+adjustment.extra;
            float space=wrapper_char_width(self,data,' ')!;
            float headroom=math::max(carried,space*2.0f);
            if (space*(float)proposal+headroom<=wrap_width) next_indent=math::min((uint)LINE_WRAPPER_MAX_INDENT,proposal);
        }
        if (at_candidate) { last_wrap=last_candidate; width-=candidate_width; before_grapheme-=candidate_width; }
        else { last_wrap=grapheme_ix; width-=before_grapheme; before_grapheme=0; }
        last_candidate=0;
        float indent_width=wrapper_char_width(self,data,' ')!*(float)next_indent;
        width+=indent_width; before_grapheme+=indent_width;
        if (result.count==MAX_TEXT) return TEXT_FULL~;
        result.entries[result.count++]={last_wrap,next_indent};
    }
    return result;
}



// Selected TextLayout overflow/probe decisions follow pinned GPUI elements/text.rs.
// Copyright Zed Industries, Apache-2.0. Copied C3 integration/global clamp original.
module ui::elements;
import text, ui, std::math;
struct OverflowWork @private
{
    text::TruncatedText output; text::FontRuns fonts; text::TextRuns styles;
}
fn bool limited_text(Element value) @private => value.overflow.enabled || value.max_text_lines;
fn bool responsive_text(Element value) @private => limited_text(value) || value.colored_text;
fn void? select_overflow(State* state,NodeData* node,OverflowWork* work,String value,float width,bool wrap,bool constrained,bool known,uint limit) @noinline @private
{
    if (node.style.overflow.enabled && constrained)
    {
        String affix=(String)node.style.overflow.bytes[:node.style.overflow.length];
        text::TruncateFrom from=node.style.overflow.from;
        float budget=(!known && limit) ? math::min(1000000.0f,width*(float)limit) : width;
        if (node.style.rich)
        {
            text::TruncatedStyled selected=(wrap && limit) ?
                state.staging.atlas.truncate_wrapped_styled(value,node.style.font_size,width,limit,work.styles.entries[:work.styles.count],from,affix,node.style.text_options)! :
                state.staging.atlas.truncate_paragraph_styled(value,node.style.font_size,budget,work.styles.entries[:work.styles.count],from,affix,node.style.text_options)!;
            work.output=selected.text; work.styles=selected.styles;
        }
        else if (work.fonts.count)
        {
            text::TruncatedRuns selected=(wrap && limit) ?
                state.staging.atlas.truncate_wrapped_runs(value,node.style.font_size,width,limit,work.fonts.entries[:work.fonts.count],from,affix,node.style.text_options)! :
                state.staging.atlas.truncate_paragraph_runs(value,node.style.font_size,budget,work.fonts.entries[:work.fonts.count],from,affix,node.style.text_options)!;
            work.output=selected.text; work.fonts=selected.fonts;
        }
        else
        {
            work.output=(wrap && limit) ? state.staging.atlas.truncate_wrapped(value,node.style.font_size,width,limit,node.style.font_face,from,affix,node.style.text_options)! :
                state.staging.atlas.truncate_paragraph(value,node.style.font_size,budget,node.style.font_face,from,affix,node.style.text_options)!;
        }

    }
}
fn text::Run? request_colored(State* state,NodeData* node,OverflowWork* work,String value,float width,bool paint,bool wrap,uint limit,text::Font base) @noinline @private
{
        if (!node.style.rich)
        {
            work.styles={};
            if (work.fonts.count)
            {
                foreach (i,entry : work.fonts.entries[:work.fonts.count]) work.styles.entries[work.styles.count++]={.length=entry.length,.font=entry.font,.color=node.style.foreground};
            }
            else if (value.len)
            { work.styles.count=1; work.styles.entries[0]={.length=(uint)value.len,.font=node.style.font_face,.color=node.style.foreground}; }
        }
        text::TextAlignment alignment=paint ? wrapped_alignment(node.style.text_alignment) : text::TextAlignment.START;
        if(state.text_bound)return service_colored(state,node,value,width,work.styles,paint,wrap,alignment,limit,base);
        if (paint)
        {
            node.color_run=state.staging.atlas.prepare_colored(value,node.style.font_size,width,work.styles.entries[:work.styles.count],node.style.text_options,wrap,alignment,limit,node.style.color_palette,base)!;
            return {.width=node.color_run.width,.height=node.color_run.height};
        }
        text::ParagraphPlan measured=state.staging.atlas.measure_colored(value,node.style.font_size,width,work.styles.entries[:work.styles.count],node.style.text_options,wrap,alignment,limit,node.style.color_palette,base)!;
        return {.width=measured.width,.height=measured.height};
}
fn text::Run? request_gray(State* state,NodeData* node,OverflowWork* work,String value,float width,bool paint,bool wrap,uint limit,text::Font base) @noinline @private
{
    if(state.text_bound)return service_paragraph(state,node,value,width,work.fonts,work.styles,paint,wrap,paint ? wrapped_alignment(node.style.text_alignment) : text::TextAlignment.START,limit,base);
    if (!value.len)
    {
        text::Run empty=state.staging.atlas.measure("",node.style.font_size,base,node.style.text_options)!;
        if (paint) node.styled_line={.height=empty.height};
        return empty;
    }
    text::TextAlignment alignment=paint ? wrapped_alignment(node.style.text_alignment) : text::TextAlignment.START;
    if (node.style.rich)
    {
        text::StyledParagraph paragraph=paint ?
            state.staging.atlas.prepare_paragraph_styled(value,node.style.font_size,width,work.styles.entries[:work.styles.count],node.style.text_options,wrap,alignment,limit)! :
            state.staging.atlas.measure_paragraph_styled(value,node.style.font_size,width,work.styles.entries[:work.styles.count],node.style.text_options,wrap,alignment,limit)!;
        if (paint) node.styled_line=paragraph.line;
        return {.width=paragraph.line.width,.height=paragraph.line.height};
    }
    text::ParagraphRun paragraph;
    if (work.fonts.count)
    {
        paragraph=paint ? state.staging.atlas.prepare_paragraph_runs(value,node.style.font_size,width,work.fonts.entries[:work.fonts.count],node.style.text_options,wrap,alignment,limit)! :
            state.staging.atlas.measure_paragraph_runs(value,node.style.font_size,width,work.fonts.entries[:work.fonts.count],node.style.text_options,wrap,alignment,limit)!;
    }
    else
    {
        paragraph=paint ? state.staging.atlas.prepare_paragraph(value,node.style.font_size,width,node.style.font_face,node.style.text_options,wrap,alignment,limit)! :
            state.staging.atlas.measure_paragraph(value,node.style.font_size,width,node.style.font_face,node.style.text_options,wrap,alignment,limit)!;
    }
    return paragraph.run;
}
fn text::Run? limited_text_request(State* state,NodeData* node,float width,bool paint,bool constrained,bool known) @noinline @private
{
    OverflowWork* work=mem::new(OverflowWork); defer mem::free(work);
    work.fonts=node.font_runs; work.styles=node.styled_runs;
    String value=(String)state.text[node.text_offset:node.text_length];
    bool wrap=node.style.wrap_text && constrained;
    uint limit=node.style.max_text_lines;
    text::Font base=node.styled_runs.count ? node.styled_runs.entries[0].font : node.font_runs.count ? node.font_runs.entries[0].font : node.style.font_face;
    select_overflow(state,node,work,value,width,wrap,constrained,known,limit)!;
    if (node.style.overflow.enabled && constrained) value=work.output.value()!;
    return node.style.colored_text ? request_colored(state,node,work,value,width,paint,wrap,limit,base) : request_gray(state,node,work,value,width,paint,wrap,limit,base);
}

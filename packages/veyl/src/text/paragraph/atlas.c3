module text;
import platform, std::math;
struct ParagraphCache @private
{
    StyledParagraph result; Font font; FontRuns fonts; TextRuns styles;
    LineOptions options; TextAlignment alignment;
    sz offset,length; float size; float width; bool wrap,rich; uint max_lines;
}
fn sz paragraph_string(Atlas* atlas,String value) @private
{
    foreach (&entry : atlas.colors.entries[:atlas.colors.count]) if (entry.length==value.len && (String)atlas.strings[entry.offset:entry.length]==value) return entry.offset;
    foreach (&entry : atlas.cache[:atlas.count]) if (entry.length==value.len && (String)atlas.strings[entry.offset:entry.length]==value) return entry.offset;
    foreach (&entry : atlas.styled_cache[:atlas.styled_count]) if (entry.length==value.len && (String)atlas.strings[entry.offset:entry.length]==value) return entry.offset;
    foreach (&entry : atlas.wrapped_cache[:atlas.wrapped_count]) if (entry.length==value.len && (String)atlas.strings[entry.offset:entry.length]==value) return entry.offset;
    foreach (&entry : atlas.wrapped_styled_cache[:atlas.wrapped_styled_count]) if (entry.length==value.len && (String)atlas.strings[entry.offset:entry.length]==value) return entry.offset;
    foreach (&entry : atlas.paragraph_cache[:atlas.paragraph_count]) if (entry.length==value.len && (String)atlas.strings[entry.offset:entry.length]==value) return entry.offset;
    return -1;
}
fn StyledParagraph? paragraph_request(Atlas* atlas,String value,float size,float width,Font font,FontRuns fonts,TextRuns styles,LineOptions options,bool wrap,TextAlignment alignment,bool rich,bool paint,uint max_lines) @private
{
    valid_paragraph(value,size)!; options=options.canonical()!; font=canonical_font(font)!;
    (void)row_alignment_offset(0,width,alignment)!;
    if (fonts.count) fonts=fonts.canonical_paragraph(value)!;
    if (rich) styles=styles.canonical_paragraph(value)!;
    if (atlas.thread!=platform::thread_id()) return WRONG_THREAD~;
    PhysicalLines physical=physical_lines(value,max_lines)!;
    sz string_offset=-1;
    if (paint && value.len)
    {
        string_offset=paragraph_string(atlas,value);
        foreach (&entry : atlas.paragraph_cache[:atlas.paragraph_count])
        {
            if (entry.length==value.len && (String)atlas.strings[entry.offset:entry.length]==value && entry.size==size && entry.width==width && entry.wrap==wrap && entry.rich==rich && entry.alignment==alignment && entry.max_lines==max_lines && same_font(entry.font,font) && same_runs(entry.fonts,fonts) && same_text_runs(entry.styles,styles) && same_options(entry.options,options)) return entry.result;
        }
        if (atlas.paragraph_count==atlas.paragraph_cache.len || (string_offset<0 && value.len>atlas.strings.len-atlas.string_count)) return TEXT_FULL~;
    }
    ParagraphWork* work=mem::new(ParagraphWork); defer { work.dispose(); mem::free(work); }
    float density=atlas.raster_scale();
    if (paint) { work.scratch=mem::new(Atlas); work.scratch.set_raster_scale(density)!; }
    if (rich) { work.groups=glyph_groups(styles); }
    else { work.groups.count=1; work.groups.entries[0].color={1,1,1,1}; }
    StyledParagraph result; result.plan.physical_count=physical.total; result.plan.clamped=physical.clamped;
    foreach (i,source : physical.lines[:physical.count])
    {
        ParagraphPiece* piece=&work.pieces[work.count++]; piece.source=source; piece.y=result.plan.height;
        String line=value[source.start:source.length];
        TextRuns local_styles; FontRuns local_fonts; TextRuns local_groups;
        if (rich) { local_styles=paragraph_slice_styles(value,styles,source.start,source.length)!; local_groups=glyph_groups(local_styles); }
        else if (fonts.count) { local_fonts=paragraph_slice_runs(value,fonts,source.start,source.length)!; }
        Font selected=paragraph_font_at(font,fonts.entries[:fonts.count],styles.entries[:styles.count],source.start);
        Atlas* target=paint ? work.scratch : atlas;
        if (paint) target.reset()!;
        if (!source.length)
        {
            Run empty=target.measure("",size,selected,options)!;
            piece.line={.height=empty.height}; piece.plan.count=1;
        }
        else if (rich)
        {
            float phase=paint ? piece.y-math::floor(piece.y*density)/density : 0;
            WrappedStyledLine styled=wrapped_styled(target,line,size,width,local_styles,options,max_lines ? max_lines-result.plan.count : 0,alignment,paint,wrap,phase)!;
            piece.line=styled.line; piece.plan=styled.plan;
        }
        else
        {
            float phase=paint ? piece.y-math::floor(piece.y*density)/density : 0;
            WrappedRun mono=wrapped(target,line,size,width,max_lines ? max_lines-result.plan.count : 0,selected,local_fonts,options,paint,alignment,wrap,phase)!;
            piece.line={.width=mono.run.width,.height=mono.run.height}; piece.plan=mono.plan;
            if (paint && mono.run.pixel_width) { piece.line.count=1; piece.line.layers[0]={mono.run,{1,1,1,1}}; }
        }
        if (!piece.plan.count || piece.plan.count>WRAP_ROW_LIMIT-result.plan.count) return TEXT_FULL~;
        float height=piece.line.height/(float)piece.plan.count;
        if (!math::is_finite(height) || height<=0) return TEXT_FAILED~;
        foreach (j,row : piece.plan.rows[:piece.plan.count])
        {
            float offset=row_alignment_offset(row.width,width,alignment)!;
            uint ordinal=result.plan.count++;
            result.plan.rows[ordinal]={source.start,source.length,(uint)i,row.first,row.last,piece.y+(float)j*height,height,row.origin,row.width,offset};
        }
        result.plan.height=piece.y+piece.line.height;
        result.plan.width=math::max(result.plan.width,piece.line.width);
        if (!math::is_finite(result.plan.height) || result.plan.height>1000000) return TEXT_FULL~;
        result.plan.clamped=result.plan.clamped || piece.plan.clamped;
        if (paint) paragraph_stage_piece(work,piece,local_groups,rich)!;
        if (max_lines && result.plan.count==max_lines)
        { result.plan.clamped=result.plan.clamped || i+1<physical.count; break; }
    }
    result.line={.width=result.plan.width,.height=result.plan.height};
    if (!paint) return result;
    StyledLine staged=paragraph_flatten(work,result.plan)!;
    uint x=atlas.x; uint y=atlas.y; uint shelf=atlas.shelf_height;
    result.line=staged;
    foreach (&layer : result.line.layers[:result.line.count])
    {
        uint w=layer.run.pixel_width; uint h=layer.run.pixel_height;
        if (x+w>WIDTH) { x=0; y+=shelf; shelf=0; }
        if (y+h>HEIGHT) return TEXT_FULL~;
        layer.run.x=x; layer.run.y=y; x+=w; shelf=math::max(shelf,h);
    }
    // All physical lines, effects, paint geometry and final placement succeeded.
    foreach (i,layer : result.line.layers[:result.line.count])
    {
        Run src=staged.layers[i].run;
        for (uint row=0;row<src.pixel_height;row++) for (uint col=0;col<src.pixel_width;col++) atlas.pixels[(layer.run.y+row)*WIDTH+layer.run.x+col]=work.scratch.pixels[(src.y+row)*WIDTH+src.x+col];
    }
    if (value.len)
    {
        if (string_offset<0)
        {
            string_offset=atlas.string_count;
            foreach (i,byte : value) atlas.strings[atlas.string_count+i]=byte;
            atlas.string_count+=value.len;
        }
        atlas.paragraph_cache[atlas.paragraph_count++]={result,font,fonts,styles,options,alignment,string_offset,value.len,size,width,wrap,rich,max_lines};
    }
    atlas.x=x; atlas.y=y; atlas.shelf_height=shelf; return result;
}
fn ParagraphRun paragraph_mono(StyledParagraph value) @private
{
    Run run={.width=value.line.width,.height=value.line.height};
    if (value.line.count) run=value.line.layers[0].run;
    return {run,value.plan};
}
fn ParagraphRun? Atlas.prepare_paragraph(&self,String value,float size,float width,Font font={},LineOptions options={},bool wrap=true,TextAlignment alignment=TextAlignment.START,uint max_lines=0)
    => paragraph_mono(paragraph_request(self,value,size,width,font,{},{},options,wrap,alignment,false,true,max_lines)!);
fn ParagraphRun? Atlas.measure_paragraph(&self,String value,float size,float width,Font font={},LineOptions options={},bool wrap=true,TextAlignment alignment=TextAlignment.START,uint max_lines=0)
    => paragraph_mono(paragraph_request(self,value,size,width,font,{},{},options,wrap,alignment,false,false,max_lines)!);
fn ParagraphRun? Atlas.prepare_paragraph_runs(&self,String value,float size,float width,FontRun[] fonts,LineOptions options={},bool wrap=true,TextAlignment alignment=TextAlignment.START,uint max_lines=0)
    => paragraph_mono(paragraph_request(self,value,size,width,{},paragraph_runs(value,fonts)!,{},options,wrap,alignment,false,true,max_lines)!);
fn ParagraphRun? Atlas.measure_paragraph_runs(&self,String value,float size,float width,FontRun[] fonts,LineOptions options={},bool wrap=true,TextAlignment alignment=TextAlignment.START,uint max_lines=0)
    => paragraph_mono(paragraph_request(self,value,size,width,{},paragraph_runs(value,fonts)!,{},options,wrap,alignment,false,false,max_lines)!);
fn StyledParagraph? Atlas.prepare_paragraph_styled(&self,String value,float size,float width,TextRun[] styles,LineOptions options={},bool wrap=true,TextAlignment alignment=TextAlignment.START,uint max_lines=0)
    => paragraph_request(self,value,size,width,{},{},paragraph_styles(value,styles)!,options,wrap,alignment,true,true,max_lines);
fn StyledParagraph? Atlas.measure_paragraph_styled(&self,String value,float size,float width,TextRun[] styles,LineOptions options={},bool wrap=true,TextAlignment alignment=TextAlignment.START,uint max_lines=0)
    => paragraph_request(self,value,size,width,{},{},paragraph_styles(value,styles)!,options,wrap,alignment,true,false,max_lines);

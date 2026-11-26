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
fn StyledParagraph? paragraph_request(Atlas* atlas,String value,float size,float width,Font font,FontRuns fonts,TextRuns styles,LineOptions options,bool wrap,TextAlignment alignment,bool rich,bool paint,uint max_lines,WindowTextSystem* service=null) @private
{
    valid_paragraph(value,size)!; options=options.canonical()!;
    ParagraphWork* work=mem::new(ParagraphWork);defer {work.dispose();mem::free(work);}
    work.font=canonical_font(font)!;work.fonts=fonts;work.styles=styles;
    (void)row_alignment_offset(0,width,alignment)!;
    if (work.fonts.count) work.fonts=work.fonts.canonical_paragraph(value)!;
    if (rich) work.styles=work.styles.canonical_paragraph(value)!;
    if (atlas.thread!=platform::thread_id()) return WRONG_THREAD~;
    work.physical=physical_lines(value,max_lines)!;PhysicalLines* physical=&work.physical;
    sz string_offset=-1;
    if (paint && value.len)
    {
        string_offset=paragraph_string(atlas,value);
        foreach (&entry : atlas.paragraph_cache[:atlas.paragraph_count])
        {
            if (entry.length==value.len && (String)atlas.strings[entry.offset:entry.length]==value && entry.size==size && entry.width==width && entry.wrap==wrap && entry.rich==rich && entry.alignment==alignment && entry.max_lines==max_lines && same_font(entry.font,work.font) && same_runs_ref(&entry.fonts,&work.fonts) && same_text_runs_ref(&entry.styles,&work.styles) && same_options(entry.options,options))
            {
                if (service) cached_atlas_paragraph_rows(service,value,size,width,work.font,work.fonts,work.styles,options,wrap,max_lines,rich)!;
                return entry.result;
            }
        }
        if (atlas.paragraph_count==atlas.paragraph_cache.len || (string_offset<0 && value.len>atlas.strings.len-atlas.string_count)) return TEXT_FULL~;
    }
    float density=atlas.raster_scale();
    if (paint) { work.scratch=mem::new(Atlas); work.scratch.set_raster_scale(density)!; }
    if (rich) { glyph_groups_into(&work.styles,&work.groups); }
    else { work.groups.count=1; work.groups.entries[0].color={1,1,1,1}; }
    StyledParagraph* result=&work.result; result.plan.physical_count=physical.total; result.plan.clamped=physical.clamped;
    foreach (i,source : physical.lines[:physical.count])
    {
        ParagraphPiece* piece=&work.pieces[work.count++]; piece.source=source; piece.y=result.plan.height;
        String line=value[source.start:source.length];
        work.local_styles={};work.local_fonts={};work.local_groups={};
        if (rich) { paragraph_slice_styles_into(value,&work.styles,source.start,source.length,&work.local_styles)!; glyph_groups_into(&work.local_styles,&work.local_groups); }
        else if (work.fonts.count) { paragraph_slice_runs_into(value,&work.fonts,source.start,source.length,&work.local_fonts)!; }
        Font selected=paragraph_font_at(work.font,work.fonts.entries[:work.fonts.count],work.styles.entries[:work.styles.count],source.start);
        Atlas* target=paint ? work.scratch : atlas;
        if (paint) target.reset()!;
        WrappedLine retained; defer retained.dispose();
        WrappedLineData* retained_wrap=null; TextLineData* retained_line=null;
        if (service)
        {
            retained=cached_atlas_physical_line(service,line,size,width,selected,work.local_fonts,work.local_styles,options,wrap,max_lines ? max_lines-result.plan.count : 0,rich)!;
            retained_wrap=wrapped_line_resource(retained)!; retained_line=line_resource(retained_wrap.original)!;
        }
        if (!source.length)
        {
            Run empty=retained_line ? (Run){.height=retained_line.snapshot.height} : target.measure("",size,selected,options)!;
            piece.line={.height=empty.height}; piece.plan.count=1;
        }
        else if (rich)
        {
            float phase=paint ? piece.y-math::floor(piece.y*density)/density : 0;
            work.local_styled=wrapped_styled(target,line,size,width,work.local_styles,options,max_lines ? max_lines-result.plan.count : 0,alignment,paint,wrap,phase,retained_line ? &retained_line.layout : null,retained_line ? &retained_line.snapshot : null,retained_wrap ? &retained_wrap.plan : null)!;
            piece.line=work.local_styled.line; piece.plan=work.local_styled.plan;
        }
        else
        {
            float phase=paint ? piece.y-math::floor(piece.y*density)/density : 0;
            work.local_mono=wrapped(target,line,size,width,max_lines ? max_lines-result.plan.count : 0,selected,work.local_fonts,options,paint,alignment,wrap,phase,retained_line ? &retained_line.layout : null,retained_line ? &retained_line.snapshot : null,retained_wrap ? &retained_wrap.plan : null)!;
            piece.line={.width=work.local_mono.run.width,.height=work.local_mono.run.height}; piece.plan=work.local_mono.plan;
            if (paint && work.local_mono.run.pixel_width) { piece.line.count=1; piece.line.layers[0]={work.local_mono.run,{1,1,1,1}}; }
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
        if (paint) paragraph_stage_piece(work,piece,&work.local_groups,rich)!;
        if (max_lines && result.plan.count==max_lines)
        { result.plan.clamped=result.plan.clamped || i+1<physical.count; break; }
    }
    result.line={.width=result.plan.width,.height=result.plan.height};
    if (!paint) return *result;
    work.staged=paragraph_flatten(work,result.plan)!;
    uint x=atlas.x; uint y=atlas.y; uint shelf=atlas.shelf_height;
    result.line=work.staged;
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
        Run src=work.staged.layers[i].run;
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
        ParagraphCache* entry=&atlas.paragraph_cache[atlas.paragraph_count];
        entry.result=*result;entry.font=work.font;entry.fonts=work.fonts;entry.styles=work.styles;
        entry.options=options;entry.alignment=alignment;entry.offset=string_offset;entry.length=value.len;
        entry.size=size;entry.width=width;entry.wrap=wrap;entry.rich=rich;entry.max_lines=max_lines;atlas.paragraph_count++;
    }
    atlas.x=x; atlas.y=y; atlas.shelf_height=shelf; return *result;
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

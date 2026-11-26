// Original regression coverage for retained physical-row atlas integration.
module retained_atlas_service_checks;
import text @public, platform, ui, font_fixture, fractional_text_checks, std::io;
alias checks=module fractional_text_checks;
fn bool same_line(text::WeakTextLine a,text::WeakTextLine b)
{ return a.system==b.system && a.token.registry_identity==b.token.registry_identity && a.token.slot==b.token.slot && a.token.generation==b.token.generation; }
fn void same_plan(text::ParagraphPlan a,text::ParagraphPlan b)
{
    checks::check(a.count==b.count && a.physical_count==b.physical_count && a.clamped==b.clamped && checks::near(a.width,b.width) && checks::near(a.height,b.height),"Retained paragraph preserves legacy row counts, clamp and extent");
    foreach(i,row:a.rows[:a.count])
    {
        text::ParagraphRow other=b.rows[i];
        checks::check(row.start==other.start && row.length==other.length && row.physical==other.physical && row.first==other.first && row.last==other.last && checks::near(row.y,other.y) && checks::near(row.height,other.height) && checks::near(row.origin,other.origin) && checks::near(row.width,other.width) && checks::near(row.offset,other.offset),"Retained rows preserve source offsets, cluster ranges and aligned fractional geometry");
    }
}
fn void same_mask(text::Atlas* a,text::Run ar,text::Atlas* b,text::Run br)
{
    checks::check(ar.pixel_width==br.pixel_width && ar.pixel_height==br.pixel_height && checks::near(ar.offset_x,br.offset_x) && checks::near(ar.offset_y,br.offset_y) && ar.raster_scale==br.raster_scale,"Retained mask preserves raster bounds and density");
    for(uint y=0;y<ar.pixel_height;y++) for(uint x=0;x<ar.pixel_width;x++)
    { checks::check(a.pixels[(ar.y+y)*text::WIDTH+ar.x+x]==b.pixels[(br.y+y)*text::WIDTH+br.x+x],"Retained flattened mask equals legacy coverage at every pixel"); }
}
fn void mono(text::Font font,bool native)
{
    text::TextSystem system;system.init()!!;text::WindowTextSystem service;service.init(&system)!!;
    text::Atlas* retained=mem::new(text::Atlas);text::Atlas* legacy=mem::new(text::Atlas);
    defer {mem::free(retained);mem::free(legacy);}
    retained.reset()!!;legacy.reset()!!;retained.set_raster_scale(1.5f)!!;legacy.set_raster_scale(1.5f)!!;
    String value=native ? "ABAB\n\nAB\n" : "ABAB\nAB";
    text::FontRun[1] runs={{(uint)value.len,font}};
    text::LineOptions options=text::line_options(25.5f)!!;
    text::ParagraphRun actual=retained.cached_paragraph_runs(&service,value,20,13,runs[..],options,true,text::TextAlignment.END,3,font)!!;
    text::ParagraphRun reference=legacy.prepare_paragraph(value,20,13,font,options,true,text::TextAlignment.END,3)!!;
    same_plan(actual.plan,reference.plan);if(native)same_mask(retained,actual.run,legacy,reference.run);
    checks::check(actual.plan.count==3 && actual.plan.clamped && actual.plan.physical_count==(native ? 4 : 2),"UI row clamp counts soft rows before later physical lines");
    uint wrapped=service.cache.state.current.wrapped_used;
    text::WeakTextLine first=text::wrapped_line_resource(service.cache.state.current.wrapped[0])!!.original.downgrade()!!;
    uint x=retained.x;uint y=retained.y;sz entries=retained.paragraph_count;
    service.finish_frame()!!;
    text::ParagraphRun hit=retained.cached_paragraph_runs(&service,value,20,13,runs[..],options,true,text::TextAlignment.END,3,font)!!;
    checks::check(hit.run.x==actual.run.x && hit.run.y==actual.run.y && retained.x==x && retained.y==y && retained.paragraph_count==entries,"Paragraph pixel hit preserves placement and cache size");
    text::WeakTextLine repeated=text::wrapped_line_resource(service.cache.state.current.wrapped[0])!!.original.downgrade()!!;
    checks::check(service.cache.state.current.wrapped_used==wrapped && same_line(first,repeated),"Pixel hit journals retained wrapped uses and reuses native line identity across frames");
    service.finish_frame()!!;
    text::ParagraphRun measured=retained.cached_paragraph_runs(&service,value,20,13,runs[..],options,true,text::TextAlignment.END,3,font,false)!!;
    same_plan(actual.plan,measured.plan);checks::check(!measured.run.pixel_width && retained.paragraph_count==entries,"Retained measurement publishes no raster cache entry");
    // V274: omitted runs select the uniform font for nonempty paragraphs too.
    text::ParagraphRun uniform=retained.cached_paragraph_runs(&service,value,20,13,{},options,true,text::TextAlignment.END,3,font)!!;
    same_plan(uniform.plan,reference.plan);if(native)same_mask(retained,uniform.run,legacy,reference.run);
    service.finish_frame()!!;
    text::ParagraphRun uniform_hit=retained.cached_paragraph_runs(&service,value,20,13,{},options,true,text::TextAlignment.END,3,font)!!;
    same_plan(uniform_hit.plan,reference.plan);
    checks::check(uniform_hit.run.x==uniform.run.x && uniform_hit.run.y==uniform.run.y,"Omitted uniform runs reuse the retained paragraph pixel entry");
    text::ParagraphRun uniform_measure=retained.cached_paragraph_runs(&service,value,20,13,{},options,true,text::TextAlignment.END,3,font,false)!!;
    same_plan(uniform_measure.plan,reference.plan);
    if(native)
    {
        retained.reset()!!;legacy.reset()!!;
        String blank="\n\n";
        text::ParagraphRun empty=retained.cached_paragraph_runs(&service,blank,20,40,{},options,false,text::TextAlignment.CENTER,0,font)!!;
        text::ParagraphRun old=legacy.prepare_paragraph(blank,20,40,font,options,false,text::TextAlignment.CENTER)!!;
        same_plan(empty.plan,old.plan);checks::check(empty.plan.count==3 && !empty.run.pixel_width && empty.run.height==76.5f,"Empty physical rows retain fractional line boxes without pixels");
    }
    service.close()!!;system.close()!!;
}
fn void rich_and_color()
{
    text::FontRegistry registry;registry.init()!!;text::FontFile file=text::font_bytes(&registry,font_fixture::COLOR[..])!!;
    text::Font font=file.select("GPUI-C3-ColorFont")!!;
    text::TextSystem system;system.init()!!;text::WindowTextSystem service;service.init(&system)!!;
    text::Atlas* a=mem::new(text::Atlas);text::Atlas* b=mem::new(text::Atlas);defer {mem::free(a);mem::free(b);}
    text::TextRun[2] styles={{.length=3,.font=font,.color=ui::rgb(0xff0000),.has_background=true,.background=ui::rgb(0x112233)},
        {.length=2,.font=font,.color=ui::rgb(0x00ff00),.underline=text::decoration()!!}};
    text::LineOptions options=text::line_options(25.5f)!!;
    foreach(text::TextAlignment alignment:{text::TextAlignment.CENTER,text::TextAlignment.END})
    {
        a.reset()!!;b.reset()!!;a.set_raster_scale(1.5f)!!;b.set_raster_scale(1.5f)!!;
        text::StyledParagraph actual=a.cached_paragraph(&service,"AB\nAB",20,19,styles[..],options,true,alignment,2,font)!!;
        text::StyledParagraph old=b.prepare_paragraph_styled("AB\nAB",20,19,styles[..],options,true,alignment,2)!!;
        same_plan(actual.plan,old.plan);
        checks::check(actual.line.count==old.line.count && actual.line.rectangle_count==old.line.rectangle_count,"Retained rich paragraph preserves style layer/paint counts");
        foreach(i,layer:actual.line.layers[:actual.line.count])
        { checks::check(text::same_color(layer.color,old.line.layers[i].color),"Retained rich layers preserve foreground colors");same_mask(a,layer.run,b,old.line.layers[i].run); }
        foreach(i,rect:actual.line.rectangles[:actual.line.rectangle_count])
        { text::PaintRect other=old.line.rectangles[i];checks::check(checks::near(rect.bounds.x,other.bounds.x) && checks::near(rect.bounds.y,other.bounds.y) && checks::near(rect.bounds.width,other.bounds.width) && checks::near(rect.bounds.height,other.bounds.height),"Retained decorations preserve aligned physical row geometry"); }
        a.reset()!!;b.reset()!!;
        text::ColorRun colored=a.cached_colored(&service,"AB\nAB",20,19,styles[..],options,true,alignment,2,0,font)!!;
        text::ColorRun reference=b.prepare_colored("AB\nAB",20,19,styles[..],options,true,alignment,2,0,font)!!;
        same_plan(a.color_plan(colored)!!,b.color_plan(reference)!!);
        text::ColorText ac=a.color_snapshot(colored)!!;text::ColorText bc=b.color_snapshot(reference)!!;
        checks::check(ac.count==bc.count && ac.rectangle_count==bc.rectangle_count,"Retained native color preserves ordered layer/paint counts");
        foreach(i,layer:ac.layers[:ac.count])
        { checks::check(text::same_color(layer.color,bc.layers[i].color),"Retained native color preserves palette/current foreground colors");same_mask(a,layer.run,b,bc.layers[i].run); }
        service.finish_frame()!!;
        text::WeakTextLine first=text::wrapped_line_resource(service.cache.state.previous.wrapped[service.cache.state.previous.wrapped_count-1])!!.original.downgrade()!!;
        text::ColorRun hit=a.cached_colored(&service,"AB\nAB",20,19,styles[..],options,true,alignment,2,0,font)!!;
        text::WeakTextLine repeated=text::wrapped_line_resource(service.cache.state.current.wrapped[service.cache.state.current.wrapped_count-1])!!.original.downgrade()!!;
        checks::check(hit.index==colored.index && service.cache.state.current.wrapped_used>0 && same_line(first,repeated),"Color pixel hit journals unchanged retained native line identity");
    }
    service.close()!!;system.close()!!;file.release()!!;registry.close()!!;
}
fn void run()
{
    bool native=platform::capabilities().shaped_text;
    mono(text::font(native ? "Segoe UI" : "GPUI-C3-WrapProbe")!!,native);
    if(native)rich_and_color();
    if(native){io::printn("Retained atlas services native passed: legacy rows/masks, physical clamp, empty rows, rich/color layers, fractional density and retained use identity");}
    else {io::printn("Retained atlas services synthetic passed: legacy row geometry, physical clamp, fractional density and retained use identity; native masks/rich/empty/color qualification separate");}
}

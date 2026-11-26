// Selected retained line behavior follows pinned GPUI text_system/line_layout,
// Zed Industries, Apache-2.0. Explicit C3 lease/lifetime rules are original.
module text;
import ownership, ownership::bounded_lease @public, text::backend @public;
struct LineFontPin @private { SourcePin file; FontFallbacks policy; }
struct TextLineData @private
{
    backend::Layout layout;
    char[MAX_TEXT] storage; uint length; float size;
    Font primary; FontRuns fonts; LineOptions options;
    LineBoundaries boundaries;
    LineFontPin[FONT_RUN_LIMIT] pins; uint pin_count;
    ShapedLine snapshot; // Always original native cluster geometry.
    LineForceWidth force_option; ForceLineData* forced; LineRasterCache* rasters;
    // Length-only views borrow native/forced geometry through an explicit root
    // owner. Physical source bytes and glyph indices remain unchanged.
    TextLine source; bool adjusted_length,length_view; uint reported_length;
    StoredLineData* stored; bool borrowed_stored;
}
struct LineResource @private { TextLineData* data; }
fn void LineResource.dispose(&self)
{
    if (self.data)
    {
        close_line_rasters(self.data);
        if (self.data.stored && !self.data.borrowed_stored) self.data.stored.dispose();
        if (self.data.source.system) { self.data.source.dispose(); }
        else
        {
            mem::free(self.data.forced);
            self.data.layout.close();
            for (uint i=self.data.pin_count;i>0;i--)
            { self.data.pins[i-1].policy.dispose(); self.data.pins[i-1].file.dispose(); }
        }
        mem::free(self.data);
    }
    *self={};
}
alias LineLeases=bounded_lease::Registry{LineResource,LINE_OBJECT_CAPACITY,LINE_LEASE_CAPACITY};
alias LineOwner=bounded_lease::Owner{LineResource,LINE_OBJECT_CAPACITY,LINE_LEASE_CAPACITY};
alias LineToken=bounded_lease::Weak{LineResource,LINE_OBJECT_CAPACITY,LINE_LEASE_CAPACITY};
struct TextLine { TextSystem* system; LineOwner token; }
struct WeakTextLine { TextSystem* system; LineToken token; }
struct FontIdRun { uint length; FontId font; }
struct LineMeasurements { float width,height,baseline,ascent,descent; }
fn TextLineData*? line_resource(TextLine value) @private
{
    if (!value.system) return ownership::STALE_HANDLE~;
    text_system_ok(value.system)!;
    if (value.token.registry!=&value.system.state.lines) return ownership::STALE_HANDLE~;
    LineResource* resource=bounded_lease::access{LineResource,LINE_OBJECT_CAPACITY,LINE_LEASE_CAPACITY}(value.token)!;
    if (!resource.data) return ownership::STALE_HANDLE~;
    return resource.data;
}
fn TextLine? TextLine.clone(self)
{ (void)line_resource(self)!; return {self.system,self.token.clone()!}; }
// Pinned ShapedLine::with_len changes layout metadata only; it does not slice
// text, clamp source glyph indices or reshape. Each result is a checked owner.
fn TextLine? TextLine.with_len(self,uint length)
{
    TextLineData* data=line_resource(self)!;
    TextLine root=data.length_view ? data.source : self;
    data=line_resource(root)!;
    LineResource resource={mem::new(TextLineData)}; bool published=false;
    defer { if (!published) resource.dispose(); }
    TextLineData* view=resource.data;
    view.source=root.clone()!;
    view.layout=data.layout; view.forced=data.forced; view.force_option=data.force_option;
    view.storage=data.storage; view.length=data.length; view.size=data.size;
    view.primary=data.primary; view.fonts=data.fonts; view.options=data.options;
    view.boundaries=data.boundaries; view.snapshot=data.snapshot;
    view.stored=data.stored; view.borrowed_stored=data.stored!=null;
    view.adjusted_length=true; view.length_view=true; view.reported_length=length;
    LineOwner token=self.system.state.lines.new(resource)!; published=true;
    return {self.system,token};
}
fn TextLine TextLine.take(&self) { TextLine value=*self; *self={}; return value; }
fn void? TextLine.release(&self)
{ (void)line_resource(*self)!; self.token.release()!; *self={}; }
fn void TextLine.dispose(&self) { if (self.system) self.release()!!; }
fn WeakTextLine? TextLine.downgrade(self)
{ (void)line_resource(self)!; return {self.system,self.token.downgrade()!}; }
fn TextLine? WeakTextLine.upgrade(self)
{
    if (!self.system) return ownership::STALE_HANDLE~;
    text_system_ok(self.system)!;
    if (self.token.registry!=&self.system.state.lines) return ownership::STALE_HANDLE~;
    return {self.system,self.token.upgrade()!};
}
fn void? pin_line_font(TextLineData* data,Font font) @private
{
    LineFontPin* pin=&data.pins[data.pin_count++];
    if (sourced(font)) pin.file=pin_font_source(font)!;
    if (sourced_fallbacks(font)) pin.policy=font.fallbacks.upgrade()!;
}
fn TextLine? retain_layout(TextSystem* system,String value,float size,Font primary,FontRuns fonts,LineOptions options,LineForceWidth force={},LineBoundaries boundaries={}) @private @noinline
{
    LineResource resource={mem::new(TextLineData)}; bool published=false;
    defer { if (!published) resource.dispose(); }
    TextLineData* data=resource.data;
    data.force_option=force.canonical()!;
    valid_boundaries(value,boundaries)!; data.boundaries=boundaries;
    data.length=(uint)value.len; data.size=size; data.primary=primary; data.fonts=fonts; data.options=options;
    if (!fonts.count) { pin_line_font(data,primary)!; }
    else { foreach (entry : fonts.entries[:fonts.count]) pin_line_font(data,entry.font)!; }
    foreach (i,byte : value) data.storage[i]=byte;
    if (fonts.count>1)
    { if (!data.layout.open_runs(value,size,fonts)) return TEXT_FAILED~; }
    else { if (!data.layout.open_font(value,size,primary)) return TEXT_FAILED~; }
    if (boundaries.count && !data.layout.apply_boundaries(value,size,boundaries.lengths[:boundaries.count])) return TEXT_FAILED~;
    if (!data.layout.configure(value,options)) return TEXT_FAILED~;
    data.snapshot=shape_snapshot(&data.layout,value)!;
    if (data.force_option.enabled) build_force_line(data)!;
    LineOwner token=system.state.lines.new(resource)!; published=true;
    return {system,token};
}
fn TextLine? TextSystem.layout_line(&self,String value,float size,FontId id,LineOptions options={},LineForceWidth force={})
{
    Font primary=self.get_font_for_id(id)!; valid(value,size)!; options=options.canonical()!;
    FontRuns fonts;
    if (value.len) { fonts.count=1; fonts.entries[0]={(uint)value.len,primary}; }
    return retain_layout(self,value,size,primary,fonts,options,force);
}
fn TextLine? TextSystem.layout_line_runs(&self,String value,float size,FontIdRun[] entries,LineOptions options={},FontId empty_font={},LineForceWidth force={})
{
    text_system_ok(self)!; valid(value,size)!; options=options.canonical()!;
    if (entries.len>FONT_RUN_LIMIT) return INVALID_TEXT~;
    if (!value.len && !entries.len) return self.layout_line(value,size,empty_font,options,force);
    FontRun[FONT_RUN_LIMIT] converted;
    foreach (i,entry : entries) converted[i]={entry.length,self.get_font_for_id(entry.font)!};
    FontRuns fonts=font_runs(value,converted[:entries.len])!;
    if (!fonts.count) return INVALID_TEXT~;
    return retain_layout(self,value,size,fonts.entries[0].font,fonts,options,force);
}

// Selected apply_force_width_to_layout/cache semantics: GPUI, Zed Industries,
// f0d896f2c18a543335eb155f729d36b624695591, Apache-2.0. Raw capture and source
// width remain unchanged. This is stored-order glyph adjustment, not a Unicode
// cell counter, ligature expansion, or RTL normalization algorithm.
module text;
import std::math, text::backend @public, text::geometry;
excuse { FORCE_WIDTH_UNSUPPORTED }
struct LineForceWidth { bool enabled; float width; }
fn LineForceWidth? line_force_width(float width) => ((LineForceWidth){true,width}).canonical();
fn LineForceWidth? LineForceWidth.canonical(self)
{
    if (!self.enabled) return {};
    if (!math::is_finite(self.width) || self.width<=0 || self.width>1000000) return INVALID_TEXT~;
    return self;
}
fn bool same_force_width(LineForceWidth a,LineForceWidth b) @private => a.enabled==b.enabled && a.width==b.width;
struct ForceScalar @private { uint start,end,cluster; Caret leading,trailing; }
struct ForceLineData @private
{
    ShapedGlyph[SHAPED_GLYPH_LIMIT] glyphs;
    ShapedLine projected;
    ForceScalar[MAX_TEXT] scalars; uint count;
    text::geometry::Rect bounds; Caret empty;
}
fn void? apply_force_positions(ShapedGlyph[] glyphs,float width) @private
{
    uint ordinal=0; float last_original=0; float last_actual=0; bool first=true;
    foreach (&glyph : glyphs)
    {
        float original=glyph.position.x;
        if (!math::is_finite(original) || !math::is_finite(glyph.position.y)) return TEXT_FAILED~;
        if (first || original>last_original+width*0.5f)
        {
            float forced=(float)ordinal*width;
            if (math::abs(original-forced)>1) glyph.position.x=forced;
            last_original=original; last_actual=glyph.position.x; ordinal++; first=false;
        }
        else { glyph.position.x=last_actual+(original-last_original); }
        if (!math::is_finite(glyph.position.x) || math::abs(glyph.position.x)>1000000) return TEXT_FULL~;
    }
}
fn LineForceWidth? TextLine.force_width(self) => line_resource(self)!.force_option;
// This projected cluster value keeps the original source width. It is an
// advance-geometry extension; snapshot() remains the raw native cluster value.
fn ShapedLine? TextLine.positioned_snapshot(self)
{ TextLineData* data=line_resource(self)!; if (data.stored) return STORED_LINE_GEOMETRY_UNAVAILABLE~; return data.forced ? data.forced.projected : data.snapshot; }
fn text::geometry::Rect advance_bounds(ShapedLine* snapshot) @private
{
    if (!snapshot.count) return {0,0,0,snapshot.height};
    float left=snapshot.clusters[0].x; float right=left+snapshot.clusters[0].width;
    foreach (cluster : snapshot.clusters[:snapshot.count])
    { left=math::min(left,cluster.x); right=math::max(right,cluster.x+cluster.width); }
    return {left,0,right-left,snapshot.height};
}
fn text::geometry::Rect? TextLine.positioned_bounds(self)
{ TextLineData* data=line_resource(self)!; if (data.stored) return STORED_LINE_GEOMETRY_UNAVAILABLE~; return data.forced ? data.forced.bounds : advance_bounds(&data.snapshot); }
fn Caret? force_source_caret(TextLineData* data,ShapedCluster cluster,uint offset,float delta) @private
{
    Caret result;
    if (!data.layout.caret((String)data.storage[:data.length],offset,&result) ||
        !math::is_finite(result.x) || !math::is_finite(result.y) || !math::is_finite(result.height) || result.height<=0) return TEXT_FAILED~;
    if (offset==cluster.start) result.x=cluster.rtl ? cluster.x+cluster.width : cluster.x;
    if (offset==cluster.end) result.x=cluster.rtl ? cluster.x : cluster.x+cluster.width;
    result.x+=delta;
    if (!math::is_finite(result.x) || math::abs(result.x)>1000000) return TEXT_FULL~;
    return result;
}
fn void? build_force_line(TextLineData* data) @private @noinline
{
    ForceLineData* staged=mem::new(ForceLineData); bool published=false;
    defer { if (!published) mem::free(staged); }
    ShapedCounts counts=line_shaped_counts(data)!;
    (void)copy_line_original_glyphs(data,0,staged.glyphs[:counts.glyphs])!;
    apply_force_positions(staged.glyphs[:counts.glyphs],data.force_option.width)!;
    staged.projected=data.snapshot;
    ShapedGlyph[] original=data.layout.shaped_glyphs();
    foreach (i,cluster : data.snapshot.clusters[:data.snapshot.count])
    {
        float delta=0;
        foreach (j,glyph : original)
        {
            if (glyph.index<cluster.start || glyph.index>=cluster.end) continue;
            delta=staged.glyphs[j].position.x-glyph.position.x; break;
        }
        staged.projected.clusters[i].x+=delta;
        for (uint start=cluster.start;start<cluster.end;)
        {
            uint end=start+1;
            while (end<cluster.end && (data.storage[end]&0xc0)==0x80) end++;
            ForceScalar scalar={start,end,(uint)i,force_source_caret(data,cluster,start,delta)!,force_source_caret(data,cluster,end,delta)!};
            staged.scalars[staged.count++]=scalar; start=end;
        }
    }
    // Rebuild stable visual order after projected cluster origins move.
    staged.projected=shaped_line((String)data.storage[:data.length],staged.projected.clusters[:staged.projected.count],data.snapshot.width,data.snapshot.height)!;
    staged.bounds=advance_bounds(&staged.projected);
    if (!staged.count)
    {
        if (!data.layout.caret("",0,&staged.empty) || !math::is_finite(staged.empty.x) || !math::is_finite(staged.empty.y) ||
            !math::is_finite(staged.empty.height) || staged.empty.height<=0) return TEXT_FAILED~;
    }
    data.forced=staged; published=true;
}

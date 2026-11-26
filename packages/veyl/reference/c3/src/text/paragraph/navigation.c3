// Row projection follows pinned GPUI WrappedLineLayout position_for_index and
// closest_index_for_position, Zed Industries, Apache-2.0 (docs/port-map.md).
// Explicit grapheme/affinity stops, preferred-X movement and bounded copied
// native selection fragments are original application-editor support.
module text;
import text::backend @public, text::geometry, text::grapheme, platform, std::math;

struct ParagraphPosition { uint offset; CaretAffinity affinity; }
struct ParagraphMove { ParagraphPosition position; float preferred_x; }
struct ParagraphCaret { ParagraphPosition position; uint row; Caret bounds; }
struct ParagraphRegion { uint start,row; geometry::Rect bounds; }
const PARAGRAPH_CARET_LIMIT = 2 * (MAX_TEXT + 1);
const PARAGRAPH_REGION_LIMIT = 2 * MAX_TEXT;
// Contains no native handles or borrowed strings. Offsets are UTF8 bytes.
// Rebuild after changing text, font, width or typography. No max-line clamp:
// successful snapshots always cover the entire admitted paragraph.
struct ParagraphNavigation
{
    ParagraphPlan plan;
    ParagraphCaret[PARAGRAPH_CARET_LIMIT] carets;
    ParagraphRegion[PARAGRAPH_REGION_LIMIT] regions;
    uint count,region_count,length;
}
struct ParagraphNavigationWork @private
{
    ParagraphNavigation result; ShapedLine source; WrapPlan wrap;
    uint[MAX_TEXT] cluster_rows;
}
fn bool paragraph_finite_caret(Caret value) @private =>
    math::is_finite(value.x) && math::is_finite(value.y) &&
    math::is_finite(value.height) && value.height > 0;
fn void? valid_paragraph_navigation(ParagraphNavigation* self) @private
{
    if (!self.plan.count || self.plan.count>WRAP_ROW_LIMIT || self.plan.clamped ||
        !self.count || self.count>PARAGRAPH_CARET_LIMIT || self.region_count>PARAGRAPH_REGION_LIMIT ||
        self.length>MAX_TEXT || !math::is_finite(self.plan.height) || self.plan.height<=0) return INVALID_TEXT~;
    foreach (row : self.plan.rows[:self.plan.count])
        if (!math::is_finite(row.y) || !math::is_finite(row.height) || row.height<=0 ||
            !math::is_finite(row.offset) || !math::is_finite(row.width) || row.width<0 ||
            row.start>self.length || row.length>self.length-row.start) return INVALID_TEXT~;
    foreach (entry : self.carets[:self.count])
        if (entry.position.offset>self.length || (uint)entry.position.affinity>(uint)CaretAffinity.DOWNSTREAM ||
            entry.row>=self.plan.count || !paragraph_finite_caret(entry.bounds)) return INVALID_TEXT~;
    foreach (entry : self.regions[:self.region_count])
        if (entry.start>=self.length || entry.row>=self.plan.count || !math::is_finite(entry.bounds.x) ||
            !math::is_finite(entry.bounds.y) || !math::is_finite(entry.bounds.width) || !math::is_finite(entry.bounds.height) ||
            entry.bounds.width<0 || entry.bounds.height<0) return INVALID_TEXT~;
}
fn uint? paragraph_caret_index(ParagraphNavigation* self,ParagraphPosition position) @private
{
    valid_paragraph_navigation(self)!;
    if ((uint)position.affinity>(uint)CaretAffinity.DOWNSTREAM) return INVALID_TEXT~;
    foreach (i,entry : self.carets[:self.count])
        if (entry.position.offset==position.offset && entry.position.affinity==position.affinity) return (uint)i;
    return INVALID_TEXT~;
}
fn Caret? ParagraphNavigation.caret(&self,ParagraphPosition position)
    => self.carets[paragraph_caret_index(self,position)!].bounds;
fn uint? ParagraphNavigation.row_index(&self,ParagraphPosition position)
    => self.carets[paragraph_caret_index(self,position)!].row;
fn bool paragraph_before(ParagraphCaret a,ParagraphCaret b) @private =>
    a.row<b.row || (a.row==b.row && (a.bounds.x<b.bounds.x ||
        (a.bounds.x==b.bounds.x && a.position.offset<b.position.offset)));
fn uint? paragraph_nearest(ParagraphNavigation* self,uint row,float x) @private
{
    uint result=uint::max; float distance;
    foreach (i,entry : self.carets[:self.count])
    {
        if (entry.row!=row) continue;
        float next=math::abs(entry.bounds.x-x);
        if (result==uint::max || next<distance || (next==distance && paragraph_before(entry,self.carets[result])))
        { result=(uint)i; distance=next; }
    }
    if (result==uint::max) return INVALID_TEXT~;
    return result;
}
// preserve_x=false starts a new vertical sequence at the current shaped X.
// Keep the returned preferred_x for subsequent Up/Down through shorter rows.
fn ParagraphMove? ParagraphNavigation.vertical(&self,ParagraphPosition position,bool down,float preferred_x=0,bool preserve_x=false)
{
    uint index=paragraph_caret_index(self,position)!; ParagraphCaret current=self.carets[index];
    float x=preserve_x ? preferred_x : current.bounds.x;
    if (!math::is_finite(x)) return INVALID_TEXT~;
    if ((!down && !current.row) || (down && current.row+1==self.plan.count)) return {position,x};
    uint row=down ? current.row+1 : current.row-1;
    return {self.carets[paragraph_nearest(self,row,x)!].position,x};
}
fn ParagraphPosition? ParagraphNavigation.row_edge(&self,ParagraphPosition position,bool end)
{
    uint index=paragraph_caret_index(self,position)!; uint row=self.carets[index].row;
    uint result=index;
    foreach (i,entry : self.carets[:self.count])
        if (entry.row==row && (end ? paragraph_before(self.carets[result],entry) : paragraph_before(entry,self.carets[result]))) result=(uint)i;
    return self.carets[result].position;
}
// Traverse physical rows and X positions. Equivalent affinity stops are one
// destination; distinct bidi positions and opposite soft-wrap sides remain.
fn ParagraphPosition? ParagraphNavigation.horizontal(&self,ParagraphPosition position,bool forward)
{
    uint index=paragraph_caret_index(self,position)!; ParagraphCaret current=self.carets[index]; uint result=uint::max;
    foreach (i,entry : self.carets[:self.count])
    {
        bool eligible=forward ? paragraph_before(current,entry) : paragraph_before(entry,current);
        if (!eligible) continue;
        if (result==uint::max || (forward ? paragraph_before(entry,self.carets[result]) : paragraph_before(self.carets[result],entry))) result=(uint)i;
    }
    return result==uint::max ? position : self.carets[result].position;
}
fn ParagraphPosition? ParagraphNavigation.hit_text(&self,float x,float y)
{
    valid_paragraph_navigation(self)!;
    if (!math::is_finite(x) || !math::is_finite(y)) return INVALID_TEXT~;
    uint row;
    for (uint i=1;i<self.plan.count;i++) { if (y<self.plan.rows[i].y) break; row=i; }
    return self.carets[paragraph_nearest(self,row,x)!].position;
}
// The existing wrapped-region policy selects whole shaped clusters whose
// leading source byte falls in the range. LF separators have no ink rectangle.
fn Regions? ParagraphNavigation.selection_regions(&self,uint start,uint end)
{
    valid_paragraph_navigation(self)!;
    (void)paragraph_caret_index(self,{start,CaretAffinity.UPSTREAM})!;
    (void)paragraph_caret_index(self,{end,CaretAffinity.UPSTREAM})!;
    if (start>end) return INVALID_TEXT~;
    Regions result;
    foreach (entry : self.regions[:self.region_count])
    {
        if (entry.start<start || entry.start>=end || !entry.bounds.width || !entry.bounds.height) continue;
        // Merge touching fragments on the same visual row, keeping native bidi
        // gaps rather than inventing one rectangle between logical endpoints.
        bool merged;
        foreach (&prior : result.storage[:result.count])
        {
            if (prior.y!=entry.bounds.y || prior.height!=entry.bounds.height ||
                prior.x+prior.width<entry.bounds.x || entry.bounds.x+entry.bounds.width<prior.x) continue;
            float right=math::max(prior.x+prior.width,entry.bounds.x+entry.bounds.width);
            prior.x=math::min(prior.x,entry.bounds.x); prior.width=right-prior.x; merged=true; break;
        }
        if (merged) continue;
        if (result.count==result.storage.len) return TEXT_FULL~;
        result.storage[result.count++]=entry.bounds;
    }
    return result;
}
fn ParagraphCaret paragraph_project_caret(ParagraphNavigationWork* work,uint offset,CaretAffinity affinity,Caret native,uint row_base) @private
{
    ShapedLine* source=&work.source; uint selected=uint::max;
    foreach (i,cluster : source.clusters[:source.count])
    {
        bool contains=affinity==CaretAffinity.UPSTREAM ? offset>cluster.start && offset<=cluster.end : offset>=cluster.start && offset<cluster.end;
        if (contains) { selected=(uint)i; break; }
    }
    if (selected==uint::max) selected=offset ? source.count-1 : 0;
    ShapedCluster cluster=source.clusters[selected];
    if (offset==cluster.start) native.x=cluster.rtl ? cluster.x+cluster.width : cluster.x;
    if (offset==cluster.end) native.x=cluster.rtl ? cluster.x : cluster.x+cluster.width;
    uint row_index=row_base+work.cluster_rows[selected];
    ParagraphRow row=work.result.plan.rows[row_index];
    native.x+=row.offset-row.origin; native.y+=row.y;
    return {{offset,affinity},row_index,native};
}
// Heap-backed staging publishes to output only after all rows succeed. Prefer
// this form when keeping several snapshots in one caller's stack frame.
fn void? Atlas.paragraph_navigation_into(&self,String value,float size,float width,ParagraphNavigation* output,Font font={},LineOptions options={},bool wrap=true,TextAlignment alignment=TextAlignment.START)
{
    if (!output) return INVALID_TEXT~;
    valid_paragraph(value,size)!; options=options.canonical()!; font=canonical_font(font)!;
    (void)row_alignment_offset(0,width,alignment)!;
    if (self.thread!=platform::thread_id()) return WRONG_THREAD~;
    PhysicalLines physical=physical_lines(value)!;
    ParagraphNavigationWork* work=mem::new(ParagraphNavigationWork); defer mem::free(work);
    ParagraphNavigation* result=&work.result; result.length=(uint)value.len; result.plan.physical_count=physical.total;
    foreach (physical_index,line : physical.lines[:physical.count])
    {
        String local=value[line.start:line.length]; float height=options.height;
        backend::Layout layout; defer layout.close();
        work.source={}; work.wrap={};
        if (local.len)
        {
            if (!layout.open_font(local,size,font) || !layout.configure(local,options)) return TEXT_FAILED~;
            shape_snapshot_into(&layout,local,&work.source)!; height=work.source.height;
            if (wrap) { work.wrap=work.source.wrap_plan(width)!; }
            else { work.wrap.count=1; work.wrap.rows[0]={0,work.source.count,0,work.source.width}; }
        }
        else { work.wrap.count=1; }
        if (!math::is_finite(height) || height<=0) return TEXT_FAILED~;
        uint row_base=result.plan.count;
        if (work.wrap.count>WRAP_ROW_LIMIT-row_base) return TEXT_FULL~;
        float y=result.plan.height;
        foreach (i,row : work.wrap.rows[:work.wrap.count])
        {
            float shift=row_alignment_offset(row.width,width,alignment)!;
            result.plan.rows[result.plan.count++]={line.start,line.length,(uint)physical_index,row.first,row.last,y+(float)i*height,height,row.origin,row.width,shift};
            for (uint j=row.first;j<row.last;j++) work.cluster_rows[work.source.visual[j]]=(uint)i;
        }
        result.plan.width=math::max(result.plan.width,wrap ? math::min(width,work.source.width) : work.source.width);
        result.plan.height=y+(float)work.wrap.count*height;
        grapheme::Boundaries stops=grapheme::boundaries(local)!;
        foreach (offset : stops.offsets[:stops.count])
        {
            Caret native={0,0,height};
            if (local.len && (!layout.caret(local,offset,&native) || !paragraph_finite_caret(native))) return TEXT_FAILED~;
            for (uint a=0;a<2;a++)
            {
                CaretAffinity affinity=(CaretAffinity)a; Caret bounds=native; uint row=row_base;
                if (local.len)
                {
                    ParagraphCaret projected=paragraph_project_caret(work,offset,affinity,native,row_base);
                    bounds=projected.bounds; row=projected.row;
                }
                else { bounds.x=result.plan.rows[row].offset; bounds.y=y; }
                if (result.count==PARAGRAPH_CARET_LIMIT || !paragraph_finite_caret(bounds)) return TEXT_FULL~;
                result.carets[result.count++]={{line.start+offset,affinity},row,bounds};
            }
        }
        foreach (cluster_index,cluster : work.source.clusters[:work.source.count])
        {
            Regions regions;
            if (!layout.regions(local,cluster.start,cluster.end,&regions) || regions.count>regions.storage.len) return TEXT_FAILED~;
            uint row=row_base+work.cluster_rows[cluster_index]; ParagraphRow projected=result.plan.rows[row];
            foreach (region : regions.storage[:regions.count])
            {
                if (!math::is_finite(region.x) || !math::is_finite(region.width) || region.width<0) return TEXT_FAILED~;
                if (result.region_count==PARAGRAPH_REGION_LIMIT) return TEXT_FULL~;
                result.regions[result.region_count++]={line.start+cluster.start,row,{region.x+projected.offset-projected.origin,projected.y,region.width,height}};
            }
        }
    }
    valid_paragraph_navigation(result)!;
    *output=*result;
}
fn ParagraphNavigation? Atlas.paragraph_navigation(&self,String value,float size,float width,Font font={},LineOptions options={},bool wrap=true,TextAlignment alignment=TextAlignment.START)
{
    ParagraphNavigation* result=mem::new(ParagraphNavigation); defer mem::free(result);
    self.paragraph_navigation_into(value,size,width,result,font,options,wrap,alignment)!;
    return *result;
}

// Copied cluster geometry; no native pointers, font leases or implicit ownership.
module text;
import text::unicode, text::backend @public, std::math, platform;
struct ShapedCluster { uint start,end; float x,width; bool rtl; }
struct ShapedLine
{
    char[MAX_TEXT] storage;
    ShapedCluster[MAX_TEXT] clusters;
    uint[MAX_TEXT] visual;
    uint length,count;
    float width,height;
}
fn ShapedLine? shaped_line(String value,ShapedCluster[] clusters,float width,float height)
{
    if (value.len>MAX_TEXT || !unicode::single_line(value) || clusters.len>MAX_TEXT ||
        !math::is_finite(width) || !math::is_finite(height) || width<0 || width>1000000 || height<0 || height>1000000) return INVALID_TEXT~;
    ShapedLine result; uint offset=0;
    foreach (i,cluster : clusters)
    {
        if (cluster.start!=offset || cluster.end<=offset || cluster.end>value.len ||
            (cluster.end<value.len && (value[cluster.end]&0xc0)==0x80) ||
            !math::is_finite(cluster.x) || !math::is_finite(cluster.width) ||
            math::abs(cluster.x)>1000000 || cluster.width<0 || cluster.width>1000000 ||
            math::abs(cluster.x+cluster.width)>1000000) return INVALID_TEXT~;
        result.clusters[i]=cluster; result.visual[i]=(uint)i; offset=cluster.end;
    }
    if (offset!=value.len) return INVALID_TEXT~;
    foreach (i,byte : value) result.storage[i]=byte;
    result.length=(uint)value.len; result.count=(uint)clusters.len; result.width=width; result.height=height;
    // Stable visual order: increasing left edge, then original logical ordinal.
    for (uint i=1;i<result.count;i++)
    {
        uint selected=result.visual[i]; uint j=i;
        while (j && result.clusters[result.visual[j-1]].x>result.clusters[selected].x)
        { result.visual[j]=result.visual[j-1]; j--; }
        result.visual[j]=selected;
    }
    return result;
}
fn ShapedLine? ShapedLine.canonical(&self)
{
    if (self.length>MAX_TEXT || self.count>MAX_TEXT) return INVALID_TEXT~;
    ShapedLine result=shaped_line((String)self.storage[:self.length],self.clusters[:self.count],self.width,self.height)!;
    foreach (i,index : self.visual[:self.count]) if (index!=result.visual[i]) return INVALID_TEXT~;
    return result;
}
fn void? ShapedLine.validate(&self)
{
    if (self.length>MAX_TEXT || self.count>MAX_TEXT || !unicode::single_line((String)self.storage[:self.length]) ||
        !math::is_finite(self.width) || !math::is_finite(self.height) || self.width<0 || self.width>1000000 || self.height<0 || self.height>1000000) return INVALID_TEXT~;
    uint offset=0;
    foreach (cluster : self.clusters[:self.count])
    {
        if (cluster.start!=offset || cluster.end<=offset || cluster.end>self.length ||
            (cluster.end<self.length && (self.storage[cluster.end]&0xc0)==0x80) ||
            !math::is_finite(cluster.x) || !math::is_finite(cluster.width) || math::abs(cluster.x)>1000000 || cluster.width<0 || cluster.width>1000000 || math::abs(cluster.x+cluster.width)>1000000) return INVALID_TEXT~;
        offset=cluster.end;
    }
    if (offset!=self.length) return INVALID_TEXT~;
    bool[MAX_TEXT] seen;
    uint previous=0;
    foreach (i,index : self.visual[:self.count])
    {
        if (index>=self.count || seen[index]) return INVALID_TEXT~;
        if (i && (self.clusters[index].x<self.clusters[previous].x || (self.clusters[index].x==self.clusters[previous].x && index<previous))) return INVALID_TEXT~;
        seen[index]=true; previous=index;
    }
}
// The destination is fresh private staging, discarded on failure. Internal
// nested layout callers avoid a full ShapedLine return temporary on the stack.
fn void? shape_snapshot_into(backend::Layout* layout,String value,ShapedLine* output) @private
{
    if(value.len>MAX_TEXT || !unicode::single_line(value))return TEXT_FAILED~;
    uint count;
    if(!layout.clusters(value,output.clusters[..],&count) || count>MAX_TEXT)return TEXT_FAILED~;
    output.length=(uint)value.len;output.count=count;
    output.width=layout.metrics.trailing_width;output.height=layout.metrics.height;
    foreach(i,byte:value)output.storage[i]=byte;
    for(uint i=0;i<count;i++)output.visual[i]=i;
    for(uint i=1;i<count;i++)
    {
        uint selected=output.visual[i];uint j=i;
        while(j && output.clusters[output.visual[j-1]].x>output.clusters[selected].x)
        {output.visual[j]=output.visual[j-1];j--;}
        output.visual[j]=selected;
    }
    if(catch output.validate())return TEXT_FAILED~;
}
fn ShapedLine? shape_snapshot(backend::Layout* layout,String value) @private
{
    ShapedLine result;shape_snapshot_into(layout,value,&result)!;return result;
}

fn ShapedLine? Atlas.shape(&self,String value,float size,Font font={},LineOptions options={})
{
    valid(value,size)!; options=options.canonical()!; font=canonical_font(font)!;
    if (self.thread!=platform::thread_id()) return WRONG_THREAD~;
    backend::Layout layout; defer layout.close();
    if (!layout.open_font(value,size,font) || !layout.configure(value,options)) return TEXT_FAILED~;
    return shape_snapshot(&layout,value);
}
fn ShapedLine? Atlas.shape_runs(&self,String value,float size,FontRun[] entries,LineOptions options={})
{
    valid(value,size)!; options=options.canonical()!; FontRuns runs=font_runs(value,entries)!;
    if (self.thread!=platform::thread_id()) return WRONG_THREAD~;
    backend::Layout layout; defer layout.close();
    if (!layout.open_runs(value,size,runs) || !layout.configure(value,options)) return TEXT_FAILED~;
    return shape_snapshot(&layout,value);
}
fn ShapedLine? Atlas.shape_styled(&self,String value,float size,TextRun[] entries,LineOptions options={})
{
    valid(value,size)!; options=options.canonical()!; TextRuns runs=text_runs(value,entries)!;
    if (self.thread!=platform::thread_id()) return WRONG_THREAD~;
    backend::Layout layout; defer layout.close();
    if (!layout.open_styled(value,size,runs) || !layout.configure(value,options)) return TEXT_FAILED~;
    return shape_snapshot(&layout,value);
}

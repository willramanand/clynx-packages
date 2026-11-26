module platform::windows::dwrite;
import platform::windows::dwrite::slots @public;
struct NativeCluster { float width; ushort length,flags; }
alias GetClusters=fn int(Object*,NativeCluster*,uint,uint*);
fn bool Layout.read_clusters(&self,NativeCluster[] output,uint* count)
{
    if (!self.layout || !output.len || output.len>2048) return false;
    uint found;
    if (((GetClusters)self.layout.table[slots::IDWRITETEXTLAYOUT_GETCLUSTERMETRICS])(self.layout,output.ptr,(uint)output.len,&found)<0 || found>output.len) return false;
    *count=found; return true;
}

module text::backend;
import platform::windows::dwrite @public, text::unicode, text;
alias dw=module platform::windows::dwrite;
fn bool Layout.clusters(&self,String value,text::ShapedCluster[] output,uint* count)
{
    dw::Layout* state=self.state;
    if (!state || output.len<2048 || value.len>2048) return false;
    dw::NativeCluster[2048] metrics; uint found;
    if (!state.read_clusters(metrics[..],&found)) return false;
    text::ShapedCluster[2048] result; uint position=0; uint previous=0;
    foreach (i,metric : metrics[:found])
    {
        if (!metric.length) return false;
        position+=metric.length;
        uint? end=unicode::utf8_offset(value,position); if (catch end) return false;
        dw::HitMetrics hit; float x; float y;
        if (!state.position(position-metric.length,&x,&y,&hit)) return false;
        result[i]={previous,end,hit.x,metric.width,(bool)(metric.flags&16)}; previous=end;
    }
    if (previous!=value.len) return false;
    foreach (i,cluster : result[:found]) output[i]=cluster;
    *count=found; return true;
}

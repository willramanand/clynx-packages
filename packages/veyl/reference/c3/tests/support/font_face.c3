// Synthetic retained-face provider. No native parsing/shaping qualification.
module text::backend;
import text @public, text::geometry;
struct FakeFace { text::Font font; }
uint face_opened,face_closed,face_metric_calls,face_index_calls,face_glyph_calls,face_open_attempts;
bool face_fail_open,face_fail_metrics,face_fail_index,face_fail_glyph;
uint face_layout_opened,face_layout_closed;
bool face_fail_layout,face_fail_configure;
bool face_fail_clusters;
fn bool FaceData.open(&self,text::Font font,bool* missing=null)
{
    if (missing) *missing=false;
    face_open_attempts++;
    String family=(String)font.storage[:font.length];
    if (self.state || face_fail_open) return false;
    if (family!="GPUI-C3-MetricsProbe" && family!="GPUI-C3-TestFont" && family!="GPUI-C3-WrapProbe" && family!="GPUI-C3-ShapedProbe")
    { if (missing) *missing=true; return false; }
    FakeFace* face=mem::new(FakeFace); face.font=font; self.state=face; face_opened++; return true;
}
fn void FaceData.close(&self)
{ if (self.state) { mem::free(self.state); self.state=null; face_closed++; } }
fn bool FaceData.metrics(&self,text::FontMetrics* output)
{
    face_metric_calls++;
    if (!self.state || face_fail_metrics) return false;
    *output={1000,800,-200,0,-100,50,700,500,{50,0,900,700}}; return true;
}
fn uint FaceData.glyph_count(&self) => self.state ? 512 : 0;
fn bool FaceData.glyph_index(&self,uint scalar,uint* output)
{
    face_index_calls++;
    if (!self.state || face_fail_index) return false;
    switch (scalar)
    {
        case 32: *output=1;
        case 65: *output=2;
        case 66: *output=3;
        case 48: *output=4;
        case 109: *output=5;
        default: *output=0;
    }
    return true;
}
fn bool FaceData.glyph_metrics(&self,uint index,text::GlyphMeasurements* output)
{
    face_glyph_calls++;
    if (!self.state || face_fail_glyph || index>=512) return false;
    float width=index==1 ? 300 : index==4 ? 500 : index==5 ? 1000 : 600;
    *output={index,width,0,index==1 ? (text::geometry::Rect){} : (text::geometry::Rect){50,0,width-100,700},index==0};
    return true;
}

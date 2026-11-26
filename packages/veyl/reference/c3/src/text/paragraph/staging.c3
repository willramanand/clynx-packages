// Original scoped paragraph staging. No native layout/face survives a line call.
module text;
import std::math, platform;
const PARAGRAPH_STAGE_BYTES=64*1024*1024;
struct ParagraphPiece @private
{
    StyledLine line; WrapPlan plan; PhysicalLine source; float y;
    char[] pixels; usz[FONT_RUN_LIMIT] offsets; uint[FONT_RUN_LIMIT] groups;
}
struct ParagraphWork @private
{
    ParagraphPiece[WRAP_ROW_LIMIT] pieces; uint count;
    TextRuns groups; bool[FONT_RUN_LIMIT] active; usz bytes;
    Atlas* scratch;
    Font font;FontRuns fonts,local_fonts;TextRuns styles,local_styles,local_groups;
    PhysicalLines physical;StyledParagraph result;WrappedStyledLine local_styled;
    WrappedRun local_mono;StyledLine staged;
}
fn void ParagraphWork.dispose(&self)
{
    foreach (&piece : self.pieces[:self.count]) mem::free(piece.pixels);
    mem::free(self.scratch);
}
fn uint? paragraph_group(TextRuns* groups,uint position) @private
{
    uint offset=0;
    foreach (i,group : groups.entries[:groups.count])
    { offset+=group.length; if (position<offset) return (uint)i; }
    return TEXT_FAILED~;
}
fn void? paragraph_stage_piece(ParagraphWork* work,ParagraphPiece* piece,TextRuns* local_groups,bool rich) @private
{
    usz bytes=0; uint position=piece.source.start;
    foreach (i,layer : piece.line.layers[:piece.line.count])
    {
        if (layer.run.x>WIDTH || layer.run.y>HEIGHT || layer.run.pixel_width>WIDTH-layer.run.x || layer.run.pixel_height>HEIGHT-layer.run.y) return TEXT_FAILED~;
        uint group=rich ? paragraph_group(&work.groups,position)! : 0;
        if (group>=FONT_RUN_LIMIT) return TEXT_FAILED~;
        piece.groups[i]=group; work.active[group]=true;
        piece.offsets[i]=bytes;
        usz area=(usz)layer.run.pixel_width*layer.run.pixel_height;
        if (area>PARAGRAPH_STAGE_BYTES-bytes || bytes+area>PARAGRAPH_STAGE_BYTES-work.bytes) return TEXT_FULL~;
        bytes+=area;
        if (rich) position+=local_groups.entries[i].length;
    }
    piece.pixels=mem::new_array(char,(sz)bytes); work.bytes+=bytes;
    foreach (i,layer : piece.line.layers[:piece.line.count])
    {
        for (uint y=0;y<layer.run.pixel_height;y++) for (uint x=0;x<layer.run.pixel_width;x++)
        { piece.pixels[piece.offsets[i]+(usz)y*layer.run.pixel_width+x]=work.scratch.pixels[(layer.run.y+y)*WIDTH+layer.run.x+x]; }
    }
}
fn StyledLine? paragraph_flatten(ParagraphWork* work,ParagraphPlan plan) @private
{
    float density=work.scratch.raster_scale();
    StyledLine result={.width=plan.width,.height=plan.height};
    uint[FONT_RUN_LIMIT] indices;
    foreach (i,active : work.active)
    {
        indices[i]=uint::max;
        if (active)
        {
            indices[i]=result.count;
            result.layers[result.count++].color=work.groups.entries[i].color;
        }
    }
    float min_x=0; float min_y=0; float max_x=plan.width; float max_y=plan.height;
    foreach (&piece : work.pieces[:work.count])
    {
        foreach (rect : piece.line.rectangles[:piece.line.rectangle_count])
        { rect.bounds.y+=piece.y; add_paint(&result,rect.bounds,rect.color,rect.decoration,rect.wavy)!; }
        foreach (layer : piece.line.layers[:piece.line.count])
        {
            float x=-layer.run.offset_x; float y=piece.y-layer.run.offset_y;
            if (!math::is_finite(x) || !math::is_finite(y)) return TEXT_FAILED~;
            min_x=math::min(min_x,x); min_y=math::min(min_y,y);
            max_x=math::max(max_x,x+(float)layer.run.pixel_width/density); max_y=math::max(max_y,y+(float)layer.run.pixel_height/density);
        }
    }
    if (!result.count) return result;
    float left=math::ceil(-min_x*density)/density; float top=math::ceil(-min_y*density)/density;
    float rw=math::ceil((max_x+left)*density); float rh=math::ceil((max_y+top)*density);
    if (!math::is_finite(rw) || !math::is_finite(rh) || rw<1 || rh<1 || rw>WIDTH || rh>HEIGHT) return TEXT_FULL~;
    // The composed masks live temporarily on the scratch atlas's pixel buffer only
    // after every physical line has been copied to independent piece storage.
    uint width=(uint)rw; uint height=(uint)rh; usz area=(usz)width*height;
    if (area*(usz)result.count>PARAGRAPH_STAGE_BYTES-work.bytes) return TEXT_FULL~;
    char[] masks=mem::new_array(char,(sz)(area*(usz)result.count)); defer mem::free(masks);
    foreach (&piece : work.pieces[:work.count])
    {
        foreach (i,layer : piece.line.layers[:piece.line.count])
        {
            float px=(left-layer.run.offset_x)*density; float py=(top+piece.y-layer.run.offset_y)*density;
            float ix=math::round(px); float iy=math::round(py);
            if (math::abs(px-ix)>0.001f || math::abs(py-iy)>0.001f || ix<0 || iy<0 || ix+(float)layer.run.pixel_width>rw || iy+(float)layer.run.pixel_height>rh) return TEXT_FAILED~;
            usz destination=area*(usz)indices[piece.groups[i]];
            for (uint y=0;y<layer.run.pixel_height;y++) for (uint x=0;x<layer.run.pixel_width;x++)
            {
                uint coverage=piece.pixels[piece.offsets[i]+(usz)y*layer.run.pixel_width+x];
                usz target=destination+(usz)((uint)iy+y)*width+(uint)ix+x;
                uint prior=masks[target]; masks[target]=(char)(coverage+prior*(255-coverage)/255);
            }
        }
    }
    // Repack composed planes into the scratch atlas for one final atomic copy.
    work.scratch.reset()!;
    uint x=1; uint y=1; uint shelf=0;
    foreach (i,&layer : result.layers[:result.count])
    {
        if (x+width>WIDTH) { x=0; y+=shelf; shelf=0; }
        if (y+height>HEIGHT) return TEXT_FULL~;
        layer.run={plan.width,plan.height,x,y,width,height,left,top,0,density};
        for (uint row=0;row<height;row++) for (uint col=0;col<width;col++) work.scratch.pixels[(y+row)*WIDTH+x+col]=masks[area*(usz)i+(usz)row*width+col];
        x+=width; shelf=math::max(shelf,height);
    }
    return result;
}

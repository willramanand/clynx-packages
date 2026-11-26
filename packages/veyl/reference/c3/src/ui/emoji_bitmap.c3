// Ordered COLR composition before paint_emoji opacity follows pinned GPUI
// direct_write.rs::ColorGlyphBitmap / window.rs::paint_emoji (Zed Industries,
// Apache-2.0). Alpha correction derives upstream from Microsoft Terminal (MIT).
// C3 adaptation: palette values and accumulation are LINEAR, then straight RGB
// is encoded for the existing sRGB image atlas. Encoded source-byte parity is
// deliberately not claimed. Only copied A8 planes are read; no native leases.
module ui;
import text @public, image @public, gpu, render::color, std::math;
const sz GLYPH_PAINT_STAGING_LIMIT @private=32*1024*1024;
struct EmojiBitmapPending @private
{
    text::GlyphAtlasEntry* entry; image::Run tile; text::SubpixelSettings settings; char[] pixels;
}
struct GlyphPaintBatch @private
{
    image::GlyphTileBatch images;
    EmojiBitmapPending[text::GLYPH_ATLAS_ENTRY_LIMIT] pending;
    uint count; sz bytes;
}
fn void GlyphPaintBatch.close(&self)
{ foreach (item : self.pending[:self.count]) mem::free(item.pixels); *self={}; }
fn bool same_emoji_settings(text::SubpixelSettings a,text::SubpixelSettings b) @private
{
    foreach(i,v:a.gamma_ratios) if(bitcast(v,uint)!=bitcast(b.gamma_ratios[i],uint)) return false;
    return bitcast(a.contrast,uint)==bitcast(b.contrast,uint) && a.bgr==b.bgr &&
        bitcast(a.grayscale_contrast,uint)==bitcast(b.grayscale_contrast,uint);
}
fn float emoji_coverage(float raw,Color ink,text::SubpixelSettings settings) @private
{
    float brightness=0.30f*color::encode_channel(ink.r)+0.59f*color::encode_channel(ink.g)+0.11f*color::encode_channel(ink.b);
    float k=settings.grayscale_contrast*math::clamp(4*(0.75f-brightness),0.0f,1.0f);
    float x=raw*(k+1)/(raw*k+1);
    float y=x+x*(1-x)*((settings.gamma_ratios[0]*brightness+settings.gamma_ratios[1])*x+settings.gamma_ratios[2]*brightness+settings.gamma_ratios[3]);
    return math::clamp(y*ink.a,0.0f,1.0f);
}
fn image::Run? stage_emoji_bitmap(Scene* scene,text::GlyphAtlasEntry* entry,text::GlyphAtlasLayer[] layers,text::SubpixelSettings settings,GlyphPaintBatch* batch) @private
{
    // Reservation validates the address/thread/identity even on a cache hit.
    if(!batch.images.atlas) image::stage_glyph_tiles(&scene.images,&batch.images)!;
    if(entry.emoji_cached)
    {
        if(entry.emoji_tile.atlas!=batch.images.identity || entry.emoji_tile.epoch>batch.images.epoch ||
            entry.emoji_tile.width!=entry.info.raster.bounds.width || entry.emoji_tile.height!=entry.info.raster.bounds.height) return image::STALE_RUN~;
        if(entry.emoji_tile.epoch==batch.images.epoch)
        {
            image::validate_glyph_tile(&scene.images,entry.emoji_tile)!;
            if(same_emoji_settings(settings,entry.emoji_settings)) return entry.emoji_tile;
        }
    }
    foreach(item:batch.pending[:batch.count]) if(item.entry==entry && same_emoji_settings(settings,item.settings)) return item.tile;
    if(batch.count==batch.pending.len) return text::TEXT_FULL~;
    text::GlyphRasterBounds bounds=entry.info.raster.bounds;
    sz length=(sz)bounds.width*bounds.height*4;
    if(length>GLYPH_PAINT_STAGING_LIMIT-batch.bytes) return text::TEXT_FULL~;
    image::Run tile=image::reserve_glyph_tile(&batch.images,bounds.width,bounds.height)!;
    char[] pixels=mem::new_array(char,length);
    // One output pixel at a time avoids a second full float-image allocation.
    for(uint y=0;y<bounds.height;y++) for(uint x=0;x<bounds.width;x++)
    {
        float red=0; float green=0; float blue=0; float alpha=0;
        long px=(long)bounds.x+x; long py=(long)bounds.y+y;
        foreach(layer:layers)
        {
            text::GlyphRasterBounds b=layer.raster.bounds;
            if(px<b.x || py<b.y || px>=(long)b.x+b.width || py>=(long)b.y+b.height) continue;
            Color ink=layer.raster.foreground ? (Color){0,0,0,1} : layer.raster.color;
            float raw=(float)scene.atlas.pixels[((sz)layer.y+(sz)(py-b.y))*text::WIDTH+layer.x+(sz)(px-b.x)]/255;
            float a=emoji_coverage(raw,ink,settings); float remaining=1-a;
            red=ink.r*a+red*remaining; green=ink.g*a+green*remaining; blue=ink.b*a+blue*remaining; alpha=a+alpha*remaining;
        }
        sz offset=((sz)y*bounds.width+x)*4;
        float unpremultiply=alpha>0 ? 1/alpha : 0;
        pixels[offset]=(char)math::round(math::clamp(color::encode_channel(red*unpremultiply),0.0f,1.0f)*255);
        pixels[offset+1]=(char)math::round(math::clamp(color::encode_channel(green*unpremultiply),0.0f,1.0f)*255);
        pixels[offset+2]=(char)math::round(math::clamp(color::encode_channel(blue*unpremultiply),0.0f,1.0f)*255);
        pixels[offset+3]=(char)math::round(math::clamp(alpha,0.0f,1.0f)*255);
    }
    batch.pending[batch.count++]={entry,tile,settings,pixels}; batch.bytes+=length;
    return tile;
}
fn void commit_glyph_paint(GlyphPaintBatch* batch) @private
{
    // All validation and allocations precede publication of bytes/cache/shelves.
    foreach(item:batch.pending[:batch.count])
    {
        image::Run tile=item.tile;
        for(uint row=0;row<tile.height+2;row++) for(uint col=0;col<tile.width+2;col++) for(uint c=0;c<4;c++)
        {
            char value=0;
            if(row && col && row<=tile.height && col<=tile.width) value=item.pixels[((sz)(row-1)*tile.width+col-1)*4+c];
            batch.images.atlas.pixels[((sz)(tile.y-1+row)*image::WIDTH+tile.x-1+col)*4+c]=value;
        }
    }
    image::commit_glyph_tiles(&batch.images);
    foreach(item:batch.pending[:batch.count])
    { item.entry.emoji_tile=item.tile; item.entry.emoji_settings=item.settings; item.entry.emoji_cached=true; }
}

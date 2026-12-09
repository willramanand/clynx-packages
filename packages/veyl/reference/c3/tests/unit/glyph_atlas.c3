module glyph_atlas_checks;
import text @public, ui, glyph_snapshot_checks, std::io, ownership;
alias checks=module glyph_snapshot_checks;
fn text::GlyphRasterSnapshot colored(text::GlyphRasterRegistry* registry)
{
    char[12] masks={10,20,30,40,50,60,70,80,90,100,110,120};
    text::GlyphRasterLayer[3] layers={{{-1,-2,2,2},0,4,{1,0,0,0.75f},false},{{0,-1,2,2},4,4,{0,1,0,0.5f},false},{{-1,-2,2,2},8,4,{1,1,1,1},true}};
    text::GlyphRasterOptions options=text::glyph_raster_options(20,1.25f); options.mode=text::GlyphRasterMode.PREFER_COLR; options.phase.x=3;
    return text::glyph_raster_snapshot(registry,options,{{-1,-2,3,3},3,12,text::GlyphRasterKind.COLR},masks[..],layers[..])!!;
}
fn void depth(ui::Scene* scene,text::GlyphRasterSnapshot snapshot,uint remaining) @noinline
{
    if (remaining) { depth(scene,snapshot,remaining-1); return; }
    text::GlyphSprite sprite=scene.atlas.prepare_glyph(snapshot)!!;
    scene.glyph_sprite(sprite,{20,20,{3,0},1.25f},{0.1f,0.2f,0.3f,0.4f})!!;
}
fn void run() @noinline
{
    ui::Scene* scene=mem::new(ui::Scene); defer mem::free(scene); scene.reset_text()!!;
    text::GlyphRasterRegistry registry; registry.init()!!;
    text::GlyphRasterSnapshot snapshot=colored(&registry);
    text::GlyphSprite sprite=scene.atlas.prepare_glyph(snapshot)!!;
    checks::check(scene.atlas.glyph_sprite_info(sprite)!!.raster.layers==3 && scene.atlas.glyph_sprite_info(sprite)!!.options.phase.x==3,"Typed atlas sprite carries exact immutable metadata/options");
    text::GlyphAtlasLayer[] tiles=text::glyph_sprite_layers(&scene.atlas,sprite)!!;
    foreach (i,tile : tiles[:3])
    {
        uint base=tile.y*text::WIDTH+tile.x;
        checks::check(scene.atlas.pixels[base]==(char)(10+i*40) && scene.atlas.pixels[base+1]==(char)(20+i*40) &&
            !scene.atlas.pixels[base-text::WIDTH-1] && !scene.atlas.pixels[base-1] && !scene.atlas.pixels[base+2] && !scene.atlas.pixels[base+2*text::WIDTH],"Every ordered layer has an exact copied body and zero one-pixel guard border");
    }
    uint x=scene.atlas.x; uint y=scene.atlas.y; uint shelf=scene.atlas.shelf_height; ulong next=text::next_glyph_atlas_identity;
    text::GlyphRasterSnapshot clone=snapshot.clone()!!;
    text::GlyphSprite hit=scene.atlas.prepare_glyph(clone)!!;
    checks::check(hit.index==sprite.index && hit.atlas==sprite.atlas && scene.atlas.x==x && scene.atlas.y==y && scene.atlas.shelf_height==shelf && text::next_glyph_atlas_identity==next,"Clones hit immutable identity without uploads or cursor/identity mutation");
    text::GlyphRasterSnapshot fresh=colored(&registry); text::GlyphSprite distinct=scene.atlas.prepare_glyph(fresh)!!;
    checks::check(distinct.index==sprite.index,"Fresh immutable snapshots share a sprite only after exact copied content comparison"); fresh.release()!!;
    snapshot.release()!!; clone.release()!!; registry.close()!!;
    ui::GlyphPlacement placement={20,20,{3,0},1.25f}; ui::Color foreground={0.1f,0.2f,0.3f,0.4f};
    scene.glyph_sprite(sprite,placement,foreground,0.5f)!!;
    checks::check(scene.count==3 && scene.quads[0].x==19 && scene.quads[0].y==18 && scene.quads[0].r==1 && scene.quads[0].a==0.375f &&
        scene.quads[2].r==foreground.r && scene.quads[2].a==0.2f,"Sprites survive source registry closure, preserve layer order and bind foreground/opacity at paint time");
    scene.reset();
    scene.@clip({20,19,1,1}) { scene.glyph_sprite(sprite,placement,foreground)!!; }!!;
    checks::check(scene.count==3 && scene.quads[0].x==20 && scene.quads[0].y==19 && scene.quads[0].width==1 && scene.quads[0].u==(float)tiles[0].x+1 && scene.quads[0].v==(float)tiles[0].y+1,"Clipping shifts A8 UV at one texel per device pixel without stretching");
    scene.count=scene.quads.len-2; scene.quads[scene.count].x=777;
    checks::check(checks::@fault_is(scene.glyph_sprite(sprite,placement,foreground),ui::SCENE_FULL) && scene.count==scene.quads.len-2 && scene.quads[scene.count].x==777,"Late third-layer capacity failure writes no earlier staged quads");
    scene.reset(); scene.quads[0].x=777;
    ui::GlyphPlacement bad=placement; bad.phase.x=2;
    checks::check(checks::@fault_is(scene.glyph_sprite(sprite,bad,foreground),ui::INVALID_RECT) && !scene.count && scene.quads[0].x==777,"Phase disagreement cannot paint an incorrectly positioned cached mask");
    bad=placement; bad.scale=1;
    checks::check(checks::@fault_is(scene.glyph_sprite(sprite,bad,foreground),ui::INVALID_RECT),"Scale disagreement cannot stretch a cached glyph");
    ui::Color invalid=foreground; invalid.a=bitcast(0x7fc00000U,float);
    checks::check(checks::@fault_is(scene.glyph_sprite(sprite,placement,invalid),ui::INVALID_RECT) && checks::@fault_is(scene.glyph_sprite(sprite,placement,foreground,-1),ui::INVALID_RECT),"Late foreground and opacity validate before any Scene mutation");
    int saved_left=tiles[2].raster.bounds.x; tiles[2].raster.bounds.x=int::max;
    checks::check(checks::@fault_is(scene.glyph_sprite(sprite,placement,foreground),ui::INVALID_RECT) && !scene.count && scene.quads[0].x==777,"Late third-layer derived coordinate overflow publishes no earlier staged quad");
    tiles[2].raster.bounds.x=saved_left;
    bad=placement; bad.device_x=int::max;
    checks::check(checks::@fault_is(scene.glyph_sprite(sprite,bad,foreground),ui::INVALID_RECT),"Device coordinate overflow rejects before conversion to renderer floats");
    // Both independent reset epochs are preflighted before either changes.
    scene.atlas.colors.anchor=&scene.atlas; scene.atlas.colors.identity=7; scene.atlas.colors.epoch=ulong::max;
    ulong epoch=scene.atlas.glyphs.epoch; char pixel=scene.atlas.pixels[1];
    checks::check(checks::@fault_is(scene.atlas.reset(),text::COLOR_IDENTITY_EXHAUSTED) && scene.atlas.glyphs.epoch==epoch && scene.atlas.pixels[1]==pixel,"Late color reset failure preserves glyph epochs/pixels");
    scene.atlas.colors.epoch=1; scene.atlas.glyphs.epoch=ulong::max;
    checks::check(checks::@fault_is(scene.atlas.reset(),text::GLYPH_IDENTITY_EXHAUSTED) && scene.atlas.colors.epoch==1,"Glyph reset exhaustion cannot partially expire color handles");
    scene.atlas.glyphs.epoch=epoch;
    scene.atlas.reset()!!;
    checks::check(checks::@fault_is(scene.glyph_sprite(sprite,placement,foreground),text::STALE_GLYPH_SPRITE),"Reset expires previously admitted typed glyph handles");
    text::GlyphRasterRegistry other; other.init()!!; snapshot=colored(&other);
    text::GlyphRasterSnapshot alias_snapshot=snapshot;
    // Two layers fit on the last shelf, the third does not: compare all bytes.
    char[] before=mem::new_array(char,text::WIDTH*text::HEIGHT); defer mem::free(before);
    foreach (i,byte : scene.atlas.pixels) before[i]=byte;
    scene.atlas.x=text::WIDTH-8; scene.atlas.y=text::HEIGHT-4; scene.atlas.shelf_height=0;
    next=text::next_glyph_atlas_identity; epoch=scene.atlas.glyphs.epoch;
    checks::check(checks::@fault_is(scene.atlas.prepare_glyph(snapshot),text::TEXT_FULL) && !scene.atlas.glyphs.count && scene.atlas.x==text::WIDTH-8 && scene.atlas.y==text::HEIGHT-4 && !scene.atlas.shelf_height && scene.atlas.glyphs.epoch==epoch && text::next_glyph_atlas_identity==next,"Late last-layer shelf failure preserves all cache/cursor/epoch/identity state");
    foreach (i,byte : before) checks::check(byte==scene.atlas.pixels[i],"Late admission failure preserves every atlas byte");
    scene.atlas.reset()!!; depth(scene,snapshot,16);
    snapshot.release()!!;
    checks::check(checks::@fault_is(scene.atlas.prepare_glyph(alias_snapshot),ownership::STALE_HANDLE),"Released snapshot aliases reject even when their identity would otherwise hit a cached upload");
    text::GlyphRasterSnapshot empty=text::glyph_raster_snapshot(&other,text::glyph_raster_options(20),{},{},{})!!;
    x=scene.atlas.x; y=scene.atlas.y; text::GlyphSprite blank=scene.atlas.prepare_glyph(empty)!!;
    checks::check(scene.atlas.x==x && scene.atlas.y==y,"Empty raster admits a typed handle without consuming shelf pixels");
    scene.reset(); scene.glyph_sprite(blank,{0,0,{},1},foreground)!!;
    text::GlyphSprite foreign=blank; foreign.atlas++;
    checks::check(!scene.count && checks::@fault_is(scene.glyph_sprite(foreign,{0,0,{},1},foreground),text::STALE_GLYPH_SPRITE),"Empty or clipped sprites still validate atlas identity");
    ui::Scene* moved=mem::new(ui::Scene); defer mem::free(moved);
    moved.atlas.glyphs=scene.atlas.glyphs; moved.atlas.thread=scene.atlas.thread;
    checks::check(checks::@fault_is(moved.atlas.glyph_sprite_info(blank),text::GLYPH_ATLAS_MOVED),"Moved Atlas rejects a copied handle even when no pixels would paint");
    moved.atlas.glyphs={}; moved.atlas.reset()!!;
    next=text::next_glyph_atlas_identity; text::next_glyph_atlas_identity=ulong::max;
    checks::check(checks::@fault_is(moved.atlas.prepare_glyph(empty),text::GLYPH_IDENTITY_EXHAUSTED) && !moved.atlas.glyphs.anchor && !moved.atlas.glyphs.count && moved.atlas.x==1 && moved.atlas.pixels[0]==255,"First atlas identity exhaustion preserves unbound metadata/pixels/cursors"); text::next_glyph_atlas_identity=next;
    moved.atlas.reset()!!;
    for (uint i=0;i<text::GLYPH_ATLAS_ENTRY_LIMIT;i++)
    {
        char[2] pixels={(char)(i&255),(char)(i>>8)};
        text::GlyphRasterLayer[1] layers={{{0,0,2,1},0,2,{1,1,1,1},true}};
        text::GlyphRasterSnapshot item=text::glyph_raster_snapshot(&other,text::glyph_raster_options(20),{{0,0,2,1},1,2,text::GlyphRasterKind.OUTLINE},pixels[..],layers[..])!!;
        (void)moved.atlas.prepare_glyph(item)!!; item.release()!!;
    }
    uint filled_x=moved.atlas.x;
    checks::check(checks::@fault_is(moved.atlas.prepare_glyph(empty),text::TEXT_FULL) && moved.atlas.glyphs.count==text::GLYPH_ATLAS_ENTRY_LIMIT && moved.atlas.x==filled_x,"Named global entry capacity fits distinct raster contents; next admission changes no cache or shelf");
    uint thread=moved.atlas.thread; moved.atlas.thread++;
    checks::check(checks::@fault_is(moved.atlas.glyph_sprite_info({moved.atlas.glyphs.identity,moved.atlas.glyphs.epoch,0}),text::WRONG_THREAD),"Atlas sprite validation retains thread checks in optimized code"); moved.atlas.thread=thread;
    empty.release()!!; other.close()!!;
    ui::GlyphPlacement half=ui::glyph_placement(0.125f,-0.5f)!!;
    checks::check(!half.device_x && !half.device_y && !half.phase.x,"Half ties round toward zero on both axes");
    half=ui::glyph_placement(-0.375f,-1.5f)!!;
    checks::check(half.device_x==-1 && half.phase.x==3 && half.device_y==-1,"Negative quarter device origin floor-splits to integer plus a nonnegative phase");
    half=ui::glyph_placement(2.2f,3.6f,1.25f)!!;
    checks::check(half.device_x==2 && half.phase.x==3 && half.device_y==4 && half.scale==1.25f,"Scale is applied once before device quantization");
    checks::check(checks::@fault_is(ui::glyph_placement(0,0,0),ui::INVALID_RECT) && checks::@fault_is(ui::glyph_placement(bitcast(0x7fc00000U,float),0),ui::INVALID_RECT),"Placement rejects invalid scale/nonfinite input");
    io::printn("Glyph atlas/Scene V182 atomic upload, ownership, reset, placement and paint checks passed");
}

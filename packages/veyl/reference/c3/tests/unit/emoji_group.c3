module emoji_group_checks;
import text @public, ui, image @public, std::math, std::io, libc;
fn void check(bool value,String message)
{ if(!value) { io::eprintfn("EMOJI GROUP V295 FAILED: %s",message); libc::exit(1); } }
macro bool @fault_is(#expression,fault expected)
{ if(catch err=#expression) return err==expected; return false; }
fn text::GlyphSprite tile(ui::Scene* scene,text::GlyphRasterRegistry* registry,bool current=false)
{
    char[2] masks={255,255};
    text::GlyphRasterLayer[2] layers={{{0,0,1,1},0,1,{1,0,0,0.5f},false},{{0,0,1,1},1,1,{0,1,0,0.5f},false}};
    if(current) { masks={128,128}; layers[0].color={1,1,1,1}; layers[0].foreground=true; }
    text::GlyphRasterOptions options=text::glyph_raster_options(20); options.mode=text::GlyphRasterMode.EMOJI;
    text::GlyphRasterSnapshot source=text::glyph_raster_snapshot(registry,options,{{0,0,1,1},2,2,text::GlyphRasterKind.COLR},masks[..],layers[..])!!;
    text::GlyphSprite result=scene.atlas.prepare_glyph(source)!!; source.release()!!; return result;
}
fn void run() @noinline
{
    ui::Scene* scene=mem::new(ui::Scene); defer mem::free(scene); scene.reset_text()!!;
    text::GlyphRasterRegistry registry; registry.init()!!;
    text::GlyphSprite sprite=tile(scene,&registry); text::GlyphSprite current=tile(scene,&registry,true); registry.close()!!;
    ui::GlyphInstance[2] instances={{sprite,{10,11,{},1},ui::GlyphPaintPolicy.EMOJI},{current,{12,11,{},1},ui::GlyphPaintPolicy.EMOJI}};
    scene.glyph_line(instances[:1],{1,0,1,0},0.5f)!!;
    check(scene.count==1 && scene.quads[0].image_mode==1 && scene.quads[0].a==0.5f,"Selected emoji emits one group-opacity image quad after all source owners close");
    text::GlyphAtlasEntry* entry=text::glyph_sprite_resource(&scene.atlas,sprite)!!;
    image::Run first=entry.emoji_tile; sz p=((sz)first.y*image::WIDTH+first.x)*4;
    check(scene.images.pixels[p]==156 && scene.images.pixels[p+1]==213 && !scene.images.pixels[p+2] && scene.images.pixels[p+3]==191,
        "Independent red/green source-over group is linear RGB1/3,2/3 and alpha.75 before encoding");
    check(math::abs((float)scene.images.pixels[p+3]/255*0.5f-0.375f)<0.002f && math::abs((float)scene.images.pixels[p+3]/255*0.5f-0.4375f)>0.06f,"Opacity applies once: .375 group alpha instead of old .4375 per-layer alpha");
    uint x=scene.images.x; uint y=scene.images.y; uint shelf=scene.images.shelf;
    scene.reset(); scene.glyph_line(instances[:1],{0,1,0,1},0.2f)!!;
    check(scene.images.x==x && scene.images.y==y && scene.images.shelf==shelf && entry.emoji_tile.x==first.x,"Position/foreground/opacity reuse copied derived bitmap");
    text::SubpixelSettings corrected=text::subpixel_settings(1.8f,0.2f,false,0.625f);
    scene.reset(); scene.glyph_line(instances[1:1],{1,0,0,0.1f},0.5f,corrected)!!;
    text::GlyphAtlasEntry* black=text::glyph_sprite_resource(&scene.atlas,current)!!;
    image::Run black_tile=black.emoji_tile; sz bp=((sz)black_tile.y*image::WIDTH+black_tile.x)*4;
    // Independent double oracle, encoded green brightness=.59 and black=0.
    double raw=128.0/255; double[4] g={0.14805441599384853,-0.8945945098039215,1.4759080107650904,-0.32466823529411765};
    double a=oracle_alpha(raw,0,1,g,0.625); double b=oracle_alpha(raw,0.59,0.5,g,0.625); double expected=b+a*(1-b);
    check(math::abs((int)scene.images.pixels[bp+3]-(int)math::round(expected*255))<=1 && !scene.images.pixels[bp] && !scene.images.pixels[bp+2],"Current black ignores text color/alpha; palette alpha and encoded brightness gamma/contrast resolve before grouping");
    scene.reset(); ui::GlyphInstance[2] failing={instances[0],instances[1]}; failing[1].placement.phase.x=1;
    text::SubpixelSettings alternate=corrected; alternate.grayscale_contrast=1.5f;
    scene.quads[0].x=777; image::Run saved=entry.emoji_tile; x=scene.images.x; char old=scene.images.pixels[p];
    char[] image_before=mem::new_array(char,scene.images.pixels.len); defer mem::free(image_before);
    foreach(i,v:scene.images.pixels) image_before[i]=v;
    check(@fault_is(scene.glyph_line(failing[..],{1,1,1,1},0.5f,alternate),ui::INVALID_RECT) && !scene.count && scene.quads[0].x==777 && scene.images.x==x && scene.images.pixels[p]==old && entry.emoji_tile.x==saved.x && !entry.emoji_settings.grayscale_contrast,"Late line validation rolls back RGBA bytes/shelf/metadata and quads");
    foreach(i,v:scene.images.pixels) check(v==image_before[i],"Late failed line preserves every existing and unallocated shared RGBA byte");
    scene.images.reset()!!; scene.glyph_line(instances[:1],{1,1,1,1})!!;
    check(entry.emoji_tile.epoch==scene.images.epoch && entry.emoji_tile.epoch!=first.epoch && scene.images.pixels[((sz)entry.emoji_tile.y*image::WIDTH+entry.emoji_tile.x)*4+3]==191,"Image reset refills derived cache from retained copied masks");
    scene.reset(); ui::StyledGlyphInstance[1] styled={{instances[0],{1,1,1,1}}}; ui::StyledGlyphOp[2] ops={{.kind=ui::StyledGlyphOpKind.GLYPH,.glyph=0},{.kind=ui::StyledGlyphOpKind.GLYPH,.glyph=2}};
    saved=entry.emoji_tile; x=scene.images.x;
    check(@fault_is(scene.styled_glyph_line(styled[..],ops[..],1,corrected),text::INVALID_TEXT) && !scene.count && scene.images.x==x && entry.emoji_tile.x==saved.x && !entry.emoji_settings.grayscale_contrast,"Late styled op failure rolls back derived bitmap and metadata");
    scene.count=scene.quads.len-1; ops[1].glyph=0;
    check(@fault_is(scene.styled_glyph_line(styled[..],ops[..],1,corrected),ui::SCENE_FULL) && scene.images.x==x && entry.emoji_tile.x==saved.x,"Late Scene capacity failure is whole-call atomic");
    scene.reset(); scene.images.x=image::WIDTH; scene.images.y=image::HEIGHT; scene.images.shelf=0;
    check(@fault_is(scene.glyph_line(instances[:1],{1,1,1,1},1,corrected),image::CAPACITY) && !scene.count && entry.emoji_tile.x==saved.x,"Image shelf failure leaves old derived cache intact");
    scene.images.x=x; scene.images.y=0; scene.images.shelf=3;
    image::Atlas* images=mem::new(image::Atlas); defer mem::free(images); *images=scene.images;
    image::Atlas* anchor=scene.images.anchor; scene.images.anchor=images;
    check(@fault_is(scene.glyph_line(instances[:1],{1,1,1,1}),image::ATLAS_MOVED),"Moved shared image atlas rejects cached reuse"); scene.images.anchor=anchor;
    entry.emoji_tile.atlas++;
    check(@fault_is(scene.glyph_line(instances[:1],{1,1,1,1}),image::STALE_RUN),"Foreign derived tile identity rejects"); entry.emoji_tile.atlas--;
    entry.emoji_tile.epoch++;
    check(@fault_is(scene.glyph_line(instances[:1],{1,1,1,1}),image::STALE_RUN),"Future/stale derived image epoch rejects instead of inventing reset authority"); entry.emoji_tile.epoch--;
    scene.images.anchor=images;
    scene.styled_glyph_line(styled[..],ops[:0])!!;
    scene.@clip({900,900,1,1}) { scene.glyph_line(instances[..],{1,1,1,1})!!; }!!;
    check(!scene.count && scene.images.x==x,"Unused and clipped COLR validate raw instances without requiring image allocation authority");
    styled[0].instance.placement.phase.x=1;
    check(@fault_is(scene.styled_glyph_line(styled[..],ops[:0]),ui::INVALID_RECT),"Unused COLR still validates phase before image authority"); scene.images.anchor=anchor;
    scene.atlas.reset()!!; check(@fault_is(scene.glyph_line(instances[:1],{1,1,1,1}),text::STALE_GLYPH_SPRITE),"Raw epoch remains required for derived cache");
    io::printn("Emoji V295 group composition, settings cache, source closure, epoch and transactional rollback checks passed");
}
fn double oracle_alpha(double raw,double brightness,double ink_alpha,double[4] g,double contrast)
{
    double k=contrast*math::clamp(4*(0.75-brightness),0.0,1.0); double x=raw*(k+1)/(raw*k+1);
    return math::clamp((x+x*(1-x)*((g[0]*brightness+g[1])*x+g[2]*brightness+g[3]))*ink_alpha,0.0,1.0);
}

module styled_glyph_line_checks;
import text @public, ui @public, std::math, std::io, libc;
fn void check(bool ok,String message)
{ if (!ok) { io::eprintfn("Styled glyph line failure: %s",message); libc::exit(1); } }
macro bool @fault_is(#expression,fault expected)
{ if (catch error=#expression) return error==expected; return false; }
fn bool near(float a,float b) => math::abs(a-b)<0.0001f;
fn text::GlyphRasterSnapshot colored(text::GlyphRasterRegistry* registry)
{
    char[12] masks={10,20,30,40,50,60,70,80,90,100,110,120};
    text::GlyphRasterLayer[3] layers={{{-1,-2,2,2},0,4,{1,0,0,0.75f},false},{{0,-1,2,2},4,4,{0,1,0,0.5f},false},{{-1,-2,2,2},8,4,{1,1,1,1},true}};
    text::GlyphRasterOptions options=text::glyph_raster_options(20,1.25f); options.mode=text::GlyphRasterMode.PREFER_COLR; options.phase.x=3;
    return text::glyph_raster_snapshot(registry,options,{{-1,-2,3,3},3,12,text::GlyphRasterKind.COLR},masks[..],layers[..])!!;
}
fn ui::StyledGlyphOp background(ui::Rect bounds={0,0,30,30},ui::Color color={0.2f,0.3f,0.4f,0.5f})
{ return {.kind=ui::StyledGlyphOpKind.BACKGROUND,.bounds=bounds,.color=color,.start=0,.end=2}; }
fn ui::StyledGlyphOp stroke(bool wavy=false,bool strike=false)
{
    return {.kind=strike ? ui::StyledGlyphOpKind.STRIKETHROUGH : ui::StyledGlyphOpKind.UNDERLINE,
        .bounds={0.25f,20.25f,30.25f,wavy ? 3.75f : 1.25f},.color={0.6f,0.5f,0.4f,0.75f},
        .decoration={.thickness=1.25f,.enabled=true,.wavy=wavy},.start=0,.end=2};
}
fn void backgrounds() @noinline
{
    ui::Scene* scene=mem::new(ui::Scene); defer mem::free(scene);
    // An uninitialized/foreign Atlas must not matter to a rectangle-only packet.
    scene.atlas.thread=uint::max; scene.atlas.glyphs.epoch=ulong::max;
    ui::StyledGlyphOp[2] ops={background(),stroke(true)};
    scene.styled_glyph_line({},ops[..],0.5f)!!;
    check(scene.count==2 && scene.quads[0].a==0.25f && scene.quads[0].width==30 && scene.quads[1].image_mode==6 &&
        scene.quads[1].stroke==1 && scene.quads[1].shape_x==0 && scene.quads[1].shape_y==20 && scene.quads[1].a==0.375f,
        "Rectangle-only packets preserve ordered background/deco and opacity without Atlas initialization or access");
    check(scene.atlas.thread==uint::max && scene.atlas.glyphs.epoch==ulong::max && !scene.atlas.glyphs.count,"Background execution cannot upload or alter Atlas authority");
    scene.reset(); scene.quads[0].x=777;
    ops[1].color.a=bitcast(0x7fc00000U,float);
    check(@fault_is(scene.styled_glyph_line({},ops[..]),ui::INVALID_RECT) && !scene.count && scene.quads[0].x==777,"Late invalid decoration color publishes no earlier background quad");
    ops[1]=stroke(); ops[1].decoration.enabled=false;
    check(@fault_is(scene.styled_glyph_line({},ops[..]),ui::INVALID_RECT) && !scene.count,"Disabled decoration union cannot bypass packet admission");
    ops[1]=stroke(true,true);
    check(@fault_is(scene.styled_glyph_line({},ops[..]),ui::INVALID_RECT),"Wavy strikethrough rejects before execution");
    ops[1]=stroke(); ops[1].bounds.height++;
    check(@fault_is(scene.styled_glyph_line({},ops[..]),ui::INVALID_RECT),"Decoration span height and thickness must agree");
    ops[1]=background(); ops[1].end=text::MAX_TEXT+1;
    check(@fault_is(scene.styled_glyph_line({},ops[..]),ui::INVALID_RECT),"Copied source byte ranges retain explicit bound checks");
    ops[1]=background(); ops[1].bounds.width=-1;
    check(@fault_is(scene.styled_glyph_line({},ops[..]),ui::INVALID_RECT),"Negative published rectangle width is malformed");
    ops[1]=background(); ops[1].kind=bitcast((uint)99,ui::StyledGlyphOpKind);
    check(@fault_is(scene.styled_glyph_line({},ops[..]),text::INVALID_TEXT),"Unknown operation tag rejects before earlier background publication");
    ops[1]={.kind=ui::StyledGlyphOpKind.GLYPH,.glyph=0};
    check(@fault_is(scene.styled_glyph_line({},ops[..]),text::INVALID_TEXT),"Glyph indices are validated against the supplied packet");
    ops[1]=background(); scene.clipping=true; scene.clip_bounds={0,0,-1,1};
    check(@fault_is(scene.styled_glyph_line({},ops[..]),ui::INVALID_RECT) && !scene.count,"Malformed active clip rejects even when no glyph Atlas exists");
    scene.clipping=false;
    check(@fault_is(scene.styled_glyph_line({},ops[..],-1),ui::INVALID_RECT),"Opacity admission precedes operation execution");
    ui::StyledGlyphOp[] too_many=mem::new_array(ui::StyledGlyphOp,ui::STYLED_GLYPH_OP_LIMIT+1); defer mem::free(too_many);
    check(@fault_is(scene.styled_glyph_line({},too_many),text::TEXT_FULL) && !scene.count,"Operation slice is bounded before reading or staging its entries");
    scene.count=scene.quads.len-1; scene.quads[scene.count].x=777;
    check(@fault_is(scene.styled_glyph_line({},ops[..]),ui::SCENE_FULL) && scene.count==scene.quads.len-1 && scene.quads[scene.count].x==777,"Late rectangle capacity failure changes no visible count or sentinel bytes");
}
fn void packets() @noinline
{
    ui::Scene* scene=mem::new(ui::Scene); defer mem::free(scene); scene.reset_text()!!;
    text::GlyphRasterRegistry registry; registry.init()!!;
    text::GlyphRasterSnapshot snapshot=colored(&registry);
    text::GlyphSprite sprite=scene.atlas.prepare_glyph(snapshot)!!;
    snapshot.release()!!; registry.close()!!;
    ui::StyledGlyphInstance[2] instances={{{sprite,{20,20,{3,0},1.25f},ui::GlyphPaintPolicy.FOREGROUND},{0.1f,0.2f,0.3f,0.4f}},{{sprite,{22,20,{3,0},1.25f},ui::GlyphPaintPolicy.FOREGROUND},{0.7f,0.6f,0.5f,0.8f}}};
    ui::StyledGlyphOp[5] ops={background(),{.kind=ui::StyledGlyphOpKind.GLYPH,.glyph=0},stroke(),{.kind=ui::StyledGlyphOpKind.GLYPH,.glyph=1},stroke(false,true)};
    scene.styled_glyph_line(instances[..],ops[..],0.5f)!!;
    check(scene.count==9 && scene.quads[0].a==0.25f && scene.quads[1].r==1 && scene.quads[1].a==0.375f &&
        scene.quads[3].r==0.1f && scene.quads[3].a==0.2f && scene.quads[4].r==0.6f &&
        scene.quads[7].r==0.7f && scene.quads[7].a==0.4f && scene.quads[8].r==0.6f,
        "Operation stream preserves background/glyph/deco interleaving, intrinsic COLR layers and per-glyph foreground/opacity");
    scene.reset(); scene.@clip({20,19,1,1}) { scene.styled_glyph_line(instances[:1],ops[1:1])!!; }!!;
    text::GlyphAtlasLayer[] tiles=text::glyph_sprite_layers(&scene.atlas,sprite)!!;
    check(scene.count==3 && scene.quads[0].x==20 && scene.quads[0].u==(float)tiles[0].x+1 && scene.quads[0].v==(float)tiles[0].y+1,"Glyph clipping preserves existing device-pixel A8 UV placement");
    scene.reset(); scene.quads[0].x=777;
    ui::StyledGlyphInstance saved=instances[1]; instances[1].instance.sprite.atlas++;
    check(@fault_is(scene.styled_glyph_line(instances[..],ops[..],0),text::STALE_GLYPH_SPRITE) && !scene.count && scene.quads[0].x==777,"Transparent late foreign instance cannot publish preceding operations");
    check(@fault_is(scene.styled_glyph_line(instances[..],ops[:1]),text::STALE_GLYPH_SPRITE),"Unused supplied glyph instances still validate Atlas authority");
    instances[1]=saved; instances[1].foreground.r=-1;
    check(@fault_is(scene.styled_glyph_line(instances[..],ops[..]),ui::INVALID_RECT),"Late invalid per-glyph foreground rejects atomically"); instances[1]=saved;
    instances[1].instance.placement.phase.x=2;
    check(@fault_is(scene.styled_glyph_line(instances[..],ops[..]),ui::INVALID_RECT),"Baked raster phase must agree with copied placement"); instances[1]=saved;
    scene.count=scene.quads.len-8; scene.quads[scene.count].x=777;
    check(@fault_is(scene.styled_glyph_line(instances[..],ops[..]),ui::SCENE_FULL) && scene.count==scene.quads.len-8 && scene.quads[scene.count].x==777,"Late final strike capacity failure publishes none of the staged glyphs/backgrounds");
    scene.reset(); scene.atlas.reset()!!;
    check(@fault_is(scene.styled_glyph_line(instances[..],ops[..]),text::STALE_GLYPH_SPRITE) && !scene.count,"Atlas reset expires source-independent copied glyph packets");
    scene.styled_glyph_line({},ops[:1])!!; check(scene.count==1,"Background subset remains executable after glyph Atlas reset");
}
fn void run() @noinline
{
    backgrounds(); packets();
    io::printn("Styled glyph V197 packet checks passed: ordered COLR/foreground/decor/opacity/clip execution, background Atlas independence and atomic malformed/stale/capacity rejection");
}

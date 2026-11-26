module subpixel_value_checks;
import text @public,ownership,std::math,std::io,libc;
fn void check(bool condition,String message)
{if(!condition){io::eprintfn("SUBPIXEL VALUES FAILED: %s",message);libc::exit(1);}}
macro bool @fault_is(#expression,fault expected)
{if(catch error=#expression)return error==expected;return false;}
fn void run()
{
    text::SubpixelSettings identity=text::subpixel_settings(1,0);
    check(identity.valid() && !identity.bgr && !identity.contrast,"Identity correction is an explicit valid settings value");
    foreach(ratio:identity.gamma_ratios)check(ratio==0,"Gamma1 has no alpha correction");
    text::SubpixelSettings source=text::subpixel_settings(1.8f,1.7f,true);
    check(source.valid() && source.bgr && source.contrast==1.7f &&
        math::abs(source.gamma_ratios[0]-0.148054f)<0.00001f &&
        math::abs(source.gamma_ratios[1]+0.894594f)<0.00001f,
        "Pinned gamma1.8 reference coefficients keep source normalization and BGR/contrast");
    text::SubpixelSettings low=text::subpixel_settings(-100,0);
    foreach(ratio:low.gamma_ratios)check(ratio==0,"Finite gamma below source table clamps to1");
    text::SubpixelSettings bad=source;bad.gamma_ratios[0]=bitcast((uint)0x7fc00000,float);
    check(!bad.valid(),"Nonfinite correction settings reject before transport");
    check(!source.grayscale_contrast,"Factory keeps manual grayscale contrast identity default");
    bad=source;bad.grayscale_contrast=bitcast((uint)0x7fc00000,float);check(!bad.valid(),"Nonfinite grayscale contrast rejects");
    bad=source;bad.grayscale_contrast=-1;check(!bad.valid(),"Negative grayscale contrast rejects");
    bad=source;bad.grayscale_contrast=11;check(!bad.valid(),"Out-of-range grayscale contrast rejects");
    bad=source;bad.contrast=-1;check(!bad.valid(),"Negative contrast is invalid");

    text::GlyphRasterRegistry registry;registry.init()!!;
    text::GlyphRasterOptions options=text::glyph_raster_options(20,1.25f);options.mode=text::GlyphRasterMode.SUBPIXEL;
    char[8] bytes={10,20,30,0,40,50,60,0};
    text::GlyphRasterLayer[1] layers={{{-1,-2,2,1},0,8,{1,1,1,1},true}};
    text::GlyphRasterInfo info={{-1,-2,2,1},1,8,text::GlyphRasterKind.SUBPIXEL};
    ulong next=text::next_glyph_snapshot_identity;
    bytes[3]=1;
    check(@fault_is(text::glyph_raster_snapshot(&registry,options,info,bytes[..],layers[..]),text::INVALID_TEXT) &&
        !registry.leases && text::next_glyph_snapshot_identity==next,"Reserved RGB0 alpha rejects before snapshot publication");
    bytes[3]=0;
    check(@fault_is(text::glyph_raster_snapshot(&registry,options,info,bytes[:7],layers[..]),text::INVALID_TEXT),"RGB packet byte count is four times its pixel area");
    text::GlyphRasterOptions wrong=options;wrong.mode=text::GlyphRasterMode.OUTLINE;
    check(@fault_is(text::glyph_raster_snapshot(&registry,wrong,info,bytes[..],layers[..]),text::INVALID_TEXT),"RGB packet kind cannot be relabelled as grayscale options");
    text::GlyphRasterSnapshot snapshot=text::glyph_raster_snapshot(&registry,options,info,bytes[..],layers[..])!!;
    bytes[0]=99;char[8] copied;
    check(snapshot.copy_masks(0,copied[..])!!==8 && copied[0]==10 && copied[1]==20 && copied[2]==30 &&
        !copied[3] && copied[4]==40 && !copied[7],"Snapshot copies unequal RGB coverage and zero alpha without averaging or source alias");
    text::GlyphRasterSnapshot clone=snapshot.clone()!!;text::WeakGlyphRasterSnapshot weak=snapshot.downgrade()!!;
    snapshot.release()!!;
    text::GlyphRasterSnapshot upgraded=weak.upgrade()!!;
    check(upgraded.info()!!.kind==text::GlyphRasterKind.SUBPIXEL && clone.copy_masks(0,copied[..])!!==8 && copied[0]==10,
        "Independent checked owners keep the copied RGB format after original release");
    upgraded.release()!!;clone.release()!!;
    check(@fault_is(weak.upgrade(),ownership::STALE_HANDLE),"Last RGB packet owner release expires weak authority");
    registry.close()!!;
    io::printn("Subpixel values passed: source gamma settings, RGB0 admission/copy and explicit packet ownership");
}

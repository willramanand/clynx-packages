module dpi_density_checks;
import text,ui,gpui,input,ui::elements @public,std::io,libc;
alias el=module ui::elements;
fn void check(bool condition,String message)
{ if (!condition) { io::eprintfn("DPI DENSITY FAILED: %s",message); libc::exit(1); } }
macro bool @fault_is(#expression,fault expected)
{ if (catch err=#expression) return err==expected; return false; }
fn void run() @noinline
{
    text::Atlas* atlas=mem::new(text::Atlas); defer mem::free(atlas); atlas.reset()!!;
    check(atlas.raster_scale()==1,"Default Atlas density is one physical pixel per logical unit");
    float[4] scales={1,1.5f,2,1};
    foreach (scale : scales)
    {
        atlas.set_raster_scale(scale)!!;
        check(atlas.raster_scale()==scale && atlas.pixels[0]==255 && atlas.x==1 && atlas.y==1,"Density changes reset masks and preserve permanent solid texel");
    }
    atlas.pixels[7]=23; atlas.set_raster_scale(1)!!;
    check(atlas.pixels[7]==23,"Same density retains existing copied atlas bytes");
    float[5] invalid={0,-1,8.001f,bitcast(0x7fc00000U,float),bitcast(0x7f800000U,float)};
    foreach (value : invalid)
    { check(@fault_is(atlas.set_raster_scale(value),text::INVALID_TEXT) && atlas.raster_scale()==1 && atlas.pixels[7]==23,"Invalid density preserves published masks and density"); }
    gpui::App app; app.init()!!; el::Tree tree; tree.init(&app)!!;
    foreach (scale : scales)
    {
        tree.set_scale(scale)!!;
        input::Event event={.kind=input::Kind.MOVE,.x=30*scale,.y=20*scale};
        input::Event logical=tree.logical_event(event)!!;
        check(tree.scale()!!==scale && logical.x==30 && logical.y==20,"Input boundary converts physical positions exactly once while layout stays logical");
    }
    tree.close()!!; app.close()!!;
    io::printn("DPI density values passed: reset/no-op/invalid admission and logical input at1/1.5/2/return1");
}

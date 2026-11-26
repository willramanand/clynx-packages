module styled_probe_checks;
import text @public, text::backend @public, styled_text_checks, ui, std::io, libc;
alias backend=module text::backend;
fn void check(bool condition,String message)
{ if (!condition) { io::eprintfn("SYNTHETIC RICH ATLAS V141 FAILED: %s",message); libc::exit(1); } }
macro bool @fault_is(#expression,fault expected)
{ if (catch err=#expression) return err == expected; return false; }
fn ulong checksum(text::Atlas* atlas)
{ ulong result=0; foreach (i,byte : atlas.pixels) result+=(ulong)byte*(ulong)(i+1); return result; }
fn void run()
{
    text::Atlas* atlas=mem::new(text::Atlas); defer mem::free(atlas); atlas.reset()!!;
    text::TextRun[2] entries=styled_text_checks::styles(text::font("GPUI-C3-RichProbe")!!);
    text::StyledLine line=atlas.prepare_styled("AB",20,entries[..])!!;
    check(line.count == 2 && line.rectangle_count == 3 && line.width == 24 && line.layers[0].run.x != line.layers[1].run.x,"Synthetic provider prepares separately colored masks and geometry");
    ulong prior=checksum(atlas); sz count=atlas.styled_count; sz strings=atlas.string_count;
    uint x=atlas.x; uint y=atlas.y; uint shelf=atlas.shelf_height;
    entries[0].color=ui::rgb(0xffffff); backend::rich_fail_layer=1;
    check(@fault_is(atlas.prepare_styled("AB",20,entries[..]),text::TEXT_FAILED) && checksum(atlas) == prior && atlas.styled_count == count && atlas.string_count == strings && atlas.x == x && atlas.y == y && atlas.shelf_height == shelf,"Failure after first staged mask preserves every atlas byte and metadata");
    entries[0].color=ui::rgb(0xff0000); uint calls=backend::rich_calls;
    check(atlas.prepare_styled("AB",20,entries[..])!!.layers[0].run.x == line.layers[0].run.x && backend::rich_calls == calls,"Exact cached styles bypass failing synthetic raster adapter");
    backend::rich_fail_layer=uint::max;
    entries[0].color.g=0.1f; backend::rich_region_count=64;
    check(@fault_is(atlas.prepare_styled("AB",20,entries[..]),text::TEXT_FULL) && checksum(atlas) == prior && atlas.styled_count == count && atlas.string_count == strings && atlas.x == x && atlas.y == y,"Rectangle overflow after staged geometry preserves every atlas byte and metadata");
    backend::rich_region_count=1; entries[0].color.g=0;
    atlas.y=text::HEIGHT; entries[0].color.r=0.99f; calls=backend::rich_calls;
    check(@fault_is(atlas.prepare_styled("AB",20,entries[..]),text::TEXT_FULL) && checksum(atlas) == prior && backend::rich_calls == calls,"Insufficient raster placement rejects before mask work and preserves pixels");
    atlas.y=y;
    for (uint i=1;i<8;i++) { entries[0].color.r=(float)i/10; (void)atlas.prepare_styled("AB",20,entries[..])!!; }
    entries[0].color.r=0.99f; calls=backend::rich_calls;
    check(@fault_is(atlas.prepare_styled("AB",20,entries[..]),text::TEXT_FULL) && backend::rich_calls == calls && atlas.styled_count == 8,"Rich cache capacity rejects before rasterization");
    atlas.reset()!!; backend::rich_region_count=64; backend::rich_reverse_regions=true;
    entries[0].has_background=false;
    entries[0].underline=text::decoration(2,true)!!.tint(ui::rgb(0xffffff))!!;
    entries[1].underline=entries[0].underline; entries[1].strikethrough={};
    line=atlas.prepare_styled("AB",20,entries[..])!!;
    check(line.rectangle_count == 1 && line.rectangles[0].wavy && line.rectangles[0].bounds.x == 0 && line.rectangles[0].bounds.width == 87,"Reversed overlapping synthetic regions form one continuous wave without duplicate alpha");
    backend::rich_region_count=1; backend::rich_reverse_regions=false;
    io::printn("Synthetic rich atlas V141 passed: multi-layer/geometry/placement failures retain bytes/metadata, exact cache identity and bounded admission; no native shaping evidence");
}

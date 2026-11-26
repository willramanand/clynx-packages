module text_checks;
import text, platform::windows::dwrite @public, ui, ui::elements, gpui, gpu, std::io, libc;
alias el = module ui::elements;
alias n = module platform::windows::dwrite;
fn void check(bool condition, String message)
{
    if (!condition) { io::eprintfn("TEXT CHECK FAILED: %s", message); libc::exit(1); }
}
macro bool @fault_is(#expression, fault expected)
{
    if (catch err = #expression) return err == expected;
    return false;
}
fn void native_text()
{
    check(n::verify(), "66 independent Windows SDK facts and COM callback identity");
    text::Atlas* atlas = mem::new(text::Atlas);
    defer mem::free(atlas);
    atlas.reset()!!;
    text::Run latin = atlas.prepare("Hello, café!", 18)!!;
    check(latin.width > 20 && latin.height >= 18 && latin.pixel_width >= (uint)latin.width + 2, "System metrics describe shaped line");
    check(atlas.prepare("Hello, café!", 18)!!.x == latin.x && atlas.count == 1, "Exact duplicate reuses per-frame cached pixels");
    (void)atlas.prepare("Hello, café!", 20)!!;
    (void)atlas.prepare("Hello, cafe!", 18)!!;
    check(atlas.count == 3, "Font size and exact UTF8 bytes participate in cache identity");
    text::Run unicode = atlas.prepare("Ελληνικά — مرحبا — שלום — 世界 — 😀", 22)!!;
    check(unicode.width > 0 && unicode.height > 0, "Mixed scripts and supplementary scalars pass system shaping");
    bool ink = false;
    bool antialias = false;
    for (uint row = 0; row < unicode.pixel_height; row++)
    {
        for (uint col = 0; col < unicode.pixel_width; col++)
        {
            char coverage = atlas.pixels[(unicode.y + row) * text::WIDTH + unicode.x + col];
            if (coverage) ink = true;
            if (coverage > 0 && coverage < 255) antialias = true;
        }
    }
    check(ink && antialias && atlas.pixels[0] == 255, "Native raster yields grayscale ink and preserves solid texel");
    char[2] overlong = {0xc0, 0x80};
    char[3] surrogate = {0xed, 0xa0, 0x80};
    char[4] out_of_range = {0xf4, 0x90, 0x80, 0x80};
    check(@fault_is(atlas.prepare((String)overlong[..], 18), text::INVALID_TEXT), "Overlong UTF8 rejects");
    check(@fault_is(atlas.prepare((String)surrogate[..], 18), text::INVALID_TEXT), "UTF8 surrogate rejects");
    check(@fault_is(atlas.prepare((String)out_of_range[..], 18), text::INVALID_TEXT), "Scalar above Unicode range rejects");
    check(@fault_is(atlas.prepare("line\nline", 18), text::INVALID_TEXT), "Single-line API rejects controls explicitly");
    check(@fault_is(atlas.prepare("text", 0), text::INVALID_TEXT), "Zero font size rejects");
    uint baseline = n::live_objects;
    char[text::MAX_TEXT] long_line;
    foreach (&c : long_line) *c = 'W';
    for (uint i = 0; i < 20; i++)
    {
        atlas.reset()!!;
        (void)atlas.prepare("cleanup مرحبا 😀", 18)!!;
        check(@fault_is(atlas.prepare((String)long_line[..], 128), text::TEXT_FULL), "Oversized native run rejects before raster admission");
    }
    check(n::live_objects == baseline && baseline == 0, "COM releases balance across success and fault exits");
    check(atlas.count == 1, "Failed shape leaves admitted cache intact");
}
fn void geometry_and_transaction()
{
    gpui::App app; app.init()!!;
    el::Tree tree; tree.init(&app)!!;
    tree.@frame({0, 0, 300, 80}, el::box((el::Key)1, 0).column(10, 0); el::Frame f)
    {
        el::Node node = f.add(f.root()!!, el::box((el::Key)2, 0).height(el::content()).shaped_label("Mixed café مرحبا", 20, ui::rgb(0xffffff)))!!;
        f.layout()!!;
        check(f.bounds(node)!!.height >= 20, "Element content height uses actual system metrics");
        f.prepaint()!!; f.paint()!!; f.commit()!!;
    }!!;
    check(tree.quads()!!.len == 1 && tree.quads()!![0].uw > 0, "Whole shaped line paints as one atlas quad");
    char[] pixels = tree.text_pixels()!!;
    ulong before = 0;
    foreach (index, value : pixels) before += (ulong)value * ((ulong)index + 1);
    tree.@frame({0, 0, 300, 80}, el::box((el::Key)1, 0).column(0, 0); el::Frame f)
    {
        (void)f.add(f.root()!!, el::box((el::Key)3, 30).shaped_label("Uncommitted!", 30, ui::rgb(0xffffff)))!!;
        f.layout()!!; f.prepaint()!!; f.paint()!!;
    }!!;
    ulong after = 0;
    foreach (index, value : tree.text_pixels()!!) after += (ulong)value * ((ulong)index + 1);
    check(before == after && tree.quads()!!.len == 1, "Aborted frame preserves committed glyph atlas and geometry");
    ui::Scene* scene = mem::new(ui::Scene);
    defer mem::free(scene);
    scene.reset_text()!!;
    text::Run run = scene.atlas.prepare("cropped", 20)!!;
    scene.@clip({10, 10, 15, 10})
    {
        scene.shaped_run(run, 5, 5, ui::rgb(0xffffff))!!;
    }!!;
    check(scene.count == 1 && scene.quads[0].x == 10 && scene.quads[0].width == 15 &&
        scene.quads[0].u == (float)run.x + 5 + run.offset_x && scene.quads[0].v == (float)run.y + 5 + run.offset_y,
        "Geometric clipping offsets sampled texels by the same amount");
    gpu::validate_scene(scene.paint(), scene.atlas.data())!!;
    check(@fault_is(gpu::validate_scene(scene.paint()), gpu::INVALID_SCENE), "Atlas quad requires matching pixel data");
    scene.quads[0].u = text::WIDTH;
    check(@fault_is(gpu::validate_scene(scene.paint(), scene.atlas.data()), gpu::INVALID_SCENE), "Out-of-range UV rejected before GPU access");
    tree.close()!!; app.close()!!;
}
fn void run()
{
    native_text(); geometry_and_transaction();
    text::Atlas* atlas = mem::new(text::Atlas);
    defer mem::free(atlas);
    atlas.reset()!!;
    text::Caret start = atlas.caret("abc", 20, 0)!!;
    text::Caret middle = atlas.caret("abc", 20, 1)!!;
    text::Caret end = atlas.caret("abc", 20, 3)!!;
    check(start.x < middle.x && middle.x < end.x && start.height > 0, "DirectWrite provides actual caret geometry");
    text::TextHit hit = atlas.hit_text("abc", 20, middle.x + 0.01f, middle.height / 2)!!;
    check(hit.offset == 1 && hit.inside, "Hit geometry maps back to UTF8 byte position");
    start = atlas.caret("A😀B", 20, 1)!!;
    end = atlas.caret("A😀B", 20, 5)!!;
    check(end.x > start.x, "Supplementary scalar maps through two UTF16 positions");
    check(@fault_is(atlas.caret("A😀B", 20, 2), text::INVALID_TEXT), "Caret rejects inside UTF8 scalar");
    String bidi = "abc مرحبا שלום";
    text::Regions selected = atlas.selection_regions(bidi, 20, 0, (uint)bidi.len)!!;
    check(selected.count >= 1 && selected.count <= 64, "Bidi selection returns bounded shaped regions");
    foreach (region : selected.storage[:selected.count]) check(region.width >= 0 && region.height > 0, "Selection regions have valid geometry");
    check(atlas.selection_regions("abc", 20, 1, 1)!!.count == 0, "Collapsed selection has no regions");
    check(@fault_is(atlas.selection_regions("abc", 20, 2, 1), text::INVALID_TEXT), "Reversed text geometry range rejects");
    check(atlas.caret("", 20, 0)!!.height > 0, "Empty editable line retains caret height");
    check(n::live_objects == 0, "Caret/hit/selection queries release all tracked COM references");
    io::printfn("Text checks passed: %d SDK facts, COM cleanup, DirectWrite raster/cache/caret/hit/selection, UTF8 positions, atlas crop/rollback",n::DWRITE_ABI_FACTS);
}

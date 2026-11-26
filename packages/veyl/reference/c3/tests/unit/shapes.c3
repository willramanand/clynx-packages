module shape_checks;
import ui, ui::elements, gpu, gpui, std::math, std::io, libc;
alias el = module ui::elements;
fn void check(bool value, String message)
{
    if (!value) { io::eprintfn("SHAPE CHECK FAILED: %s", message); libc::exit(1); }
}
macro bool @fault_is(#expression, fault expected)
{
    if (catch err = #expression) return err == expected;
    return false;
}
fn void scene_values()
{
    ui::Scene* scene = mem::new(ui::Scene);
    defer mem::free(scene);
    ui::Color color = {.r = 0.25f, .g = 0.5f, .b = 0.75f, .a = 0.4f};
    scene.@clip({40, 30, 20, 25})
    {
        scene.rounded({10, 20, 100, 50}, color, 15)!!;
        scene.rounded({10, 20, 100, 50}, color, 15, 0.25f)!!;
    }!!;
    gpu::Quad q = scene.paint()[0];
    check(q.x == 40 && q.y == 30 && q.width == 20 && q.height == 25 &&
        q.shape_x == 10 && q.shape_y == 20 && q.shape_width == 100 && q.shape_height == 50 && q.radius == 15,
        "Rectangular crop retains original shape coordinates and radius");
    check(q.r == color.r && q.g == color.g && q.b == color.b && q.a == color.a && scene.paint()[1].stroke == 0.25f,
        "Linear color/unencoded alpha and subpixel inward stroke reach the renderer unchanged");
    gpu::validate_scene(scene.paint())!!;
    gpu::Quad[1] invalid = {q};
    invalid[0].radius = -1;
    check(@fault_is(gpu::validate_scene(invalid[..]), gpu::INVALID_SCENE), "Forged negative radius rejects in renderer admission");
    invalid[0] = q; invalid[0].radius = 26;
    check(@fault_is(gpu::validate_scene(invalid[..]), gpu::INVALID_SCENE), "Unclamped forged radius rejects");
    invalid[0] = q; invalid[0].stroke = 26;
    check(@fault_is(gpu::validate_scene(invalid[..]), gpu::INVALID_SCENE), "Unclamped forged border rejects");
    invalid[0] = q; invalid[0].shape_x = 41;
    check(@fault_is(gpu::validate_scene(invalid[..]), gpu::INVALID_SCENE), "Crop outside original shape rejects");
    invalid[0] = q; invalid[0].paint_mode = 3;
    check(@fault_is(gpu::validate_scene(invalid[..]), gpu::INVALID_SCENE), "Reserved shader attribute rejects");
    scene.reset();
    scene.rounded({0, 0, 2, 1}, color, 100, 100)!!;
    check(scene.paint()[0].radius == 0.5f && scene.paint()[0].stroke == 0.5f, "Radius/stroke clamp to half the smallest original dimension");
    gpu::validate_scene(scene.paint())!!;
    scene.rounded({0, 0, 100, 50}, color, 0)!!;
    scene.quad({0, 0, 100, 50}, color)!!;
    check(!scene.paint()[1].radius && !scene.paint()[1].stroke && !scene.paint()[2].shape_width,
        "Zero-radius and legacy solids retain the plain coverage path");
    sz count = scene.count;
    check(@fault_is(scene.rounded({0, 0, 0, 0}, color, -1), ui::INVALID_RECT) && scene.count == count,
        "Invalid style rejects before empty geometry culling without consuming output");
    float infinity = (float)math::FLOAT_MAX;
    infinity *= 2;
    check(@fault_is(scene.rounded({0, 0, 100, 50}, color, infinity), ui::INVALID_RECT), "Nonfinite radius rejects");
    scene.reset();
    for (uint i = 0; i < gpu::QUAD_CAPACITY; i++) scene.rounded({0, 0, 10, 10}, color, 2)!!;
    scene.@clip({20, 20, 1, 1}) { scene.rounded({0, 0, 10, 10}, color, 2)!!; }!!;
    check(@fault_is(scene.rounded({0, 0, 10, 10}, color, 2), ui::SCENE_FULL) && scene.count == gpu::QUAD_CAPACITY,
        "Invisible shapes consume no capacity; visible exhaustion leaves existing output intact");
}
fn void field_frame(el::Tree* tree, float radius = 10)
{
    tree.@frame({0, 0, 100, 30}, el::box((el::Key)1, 0).column(0, 0).clip(); el::Frame f)
    {
        (void)f.add(f.root()!!, el::box((el::Key)2, 50).rounded(radius).border(1, ui::rgb(0xffffff))
            .bg(ui::rgb(0x112233)).on_click((ui::Action)1))!!;
        f.finish()!!;
    }!!;
}
fn void elements()
{
    gpui::App app; app.init()!!;
    el::Tree tree; tree.init(&app)!!;
    field_frame(&tree);
    el::Key[2] path = {(el::Key)1, (el::Key)2};
    el::ElementId id = tree.find(path[..])!!;
    tree.focus(id)!!;
    field_frame(&tree);
    gpu::Quad[] quads = tree.quads()!!;
    check(quads.len == 3 && quads[0].radius == 10 && quads[1].stroke == 1 && quads[2].stroke == 2,
        "Element fill, inset border and rounded focus outline share the renderer shape path");
    foreach (q : quads) check(q.height == 30 && q.shape_height == 50 && q.radius == 10,
        "Background/border/focus crop original bounds without creating a new curve at viewport edge");
    check(tree.hit(0, 0)!!.id.equals(id), "Rounded styling preserves explicitly rectangular pointer hit policy");
    gpu::validate_scene(quads)!!;
    tree.@frame({0, 0, 100, 30}, el::box((el::Key)1, 0).column(0, 0); el::Frame f)
    {
        check(@fault_is(f.add(f.root()!!, el::box((el::Key)2, 50).rounded(-1)), el::INVALID_ELEMENT), "Negative element radius rejects");
        check(@fault_is(f.add(f.root()!!, el::box((el::Key)2, 50).border(-1, ui::rgb(0xffffff))), el::INVALID_ELEMENT), "Negative element border rejects");
        (void)f.add(f.root()!!, el::box((el::Key)2, 50).rounded(3).bg(ui::rgb(0xffffff)))!!;
        f.layout()!!; f.prepaint()!!; f.paint()!!;
    }!!;
    check(tree.quads()!!.len == 3 && tree.quads()!![0].radius == 10 && tree.focused()!!.equals(id),
        "Uncommitted style changes preserve prior committed paint and focus identity");
    tree.close()!!; app.close()!!;
}
fn void run()
{
    scene_values(); elements();
    io::printn("Shape checks passed: original crop geometry, bounded radius/stroke, linear alpha, shader admission, clipped rounded focus, capacity and rollback");
}

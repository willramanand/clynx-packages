// Historical optional check, outside core library and default validation.
module kit_button_checks;
import kit, kit::theme, ui, ui::elements, gpui, gpu, platform, text, input, std::io, libc;
alias el = module ui::elements;
const ROOT = (el::Key)1;
fn void check(bool value, String message)
{
    if (!value) { io::eprintfn("KIT BUTTON CHECK FAILED: %s", message); libc::exit(1); }
}
macro bool @fault_is(#expression, fault expected)
{
    if (catch err = #expression) return err == expected;
    return false;
}
fn bool same(ui::Color a, ui::Color b) => a.r == b.r && a.g == b.g && a.b == b.b && a.a == b.a;
fn void values()
{
    theme::Theme dark = theme::dark();
    theme::Theme light = theme::light();
    dark.validate()!!; light.validate()!!;
    check(!same(dark.background, light.background), "Light/dark values are independently selectable");
    el::Element basic = kit::button((el::Key)2, "Button", (ui::Action)1).element(dark)!!;
    check(basic.height_size.value == 36 && basic.padding == 10 && basic.font_size == dark.font_size &&
        basic.text_alignment == el::TextAlign.CENTER && basic.has_self_alignment && basic.self_alignment == el::Align.START,
        "Default control uses shaped centered text and natural width");
    float[4] heights = {24, 28, 36, 44};
    for (uint i = 0; i < 4; i++)
    {
        el::Element e = kit::button((el::Key)2, "Size", (ui::Action)1).sized((kit::Size)i).element(dark)!!;
        check(e.height_size.value == heights[i], "Four size values resolve to explicit control heights");
    }
    for (uint i = 0; i < 5; i++)
    {
        kit::Button value = kit::button((el::Key)2, "Variant", (ui::Action)1).styled((kit::ButtonVariant)i);
        el::Element enabled = value.element(dark)!!;
        el::Element selected = value.selected().element(dark)!!;
        el::Element disabled = value.selected().disabled().element(dark)!!;
        check(enabled.has_hover && enabled.has_pressed && !selected.has_hover && !selected.has_pressed &&
            same(selected.background, enabled.pressed), "Selected presentation remains controlled under pointer state");
        check(disabled.disabled && !disabled.has_hover && !disabled.has_pressed && same(disabled.background, dark.disabled.background) &&
            same(disabled.foreground, dark.disabled.foreground), "Disabled presentation overrides selection for every variant");
        check(enabled.border_width == (i == (uint)kit::ButtonVariant.GHOST ? 0 : dark.border_width), "Ghost omits its border");
    }
    theme::Theme custom = dark; custom.radius = 0; custom.font_size = 18; custom.ring = ui::rgb(0x123456);
    custom.primary.background = ui::rgb(0x654321);
    el::Element styled = kit::button((el::Key)2, "Custom", (ui::Action)1).styled(kit::ButtonVariant.PRIMARY).element(custom)!!;
    check(styled.corner_radius == 0 && styled.font_size == 18 && same(styled.background, custom.primary.background) &&
        same(styled.focus_color, custom.ring) && dark.radius == 7, "Custom themes copy values independently");
    custom.radius = -1;
    check(@fault_is(kit::button((el::Key)2, "Bad", (ui::Action)1).element(custom), theme::INVALID_THEME), "Invalid theme rejects before admission");
    custom = dark; custom.ghost.hover.a = 2;
    check(@fault_is(custom.validate(), theme::INVALID_THEME), "Unused palette colors are also validated");
    check(@fault_is(kit::button((el::Key)0, "Bad", (ui::Action)1).element(dark), kit::INVALID_BUTTON), "Zero key rejects");
    check(@fault_is(kit::button((el::Key)2, "Bad", (ui::Action)0).element(dark), kit::INVALID_BUTTON), "Zero action rejects");
    check(@fault_is(kit::button((el::Key)2, "", (ui::Action)1).element(dark), kit::INVALID_BUTTON), "Empty label rejects pending icons");
    check(@fault_is(kit::button((el::Key)2, "two\nlines", (ui::Action)1).element(dark), text::INVALID_TEXT), "Single-line policy is shared");
}
fn el::Element description(kit::Button value, theme::Theme colors)
{
    el::Element result = value.element(colors)!!;
    // Shared interaction checks have no native shaper. Use the explicit bitmap
    // fallback there; the Windows runner uses the Button's shaped description.
    if (!platform::capabilities().shaped_text) result = result.label(value.label, 1, result.foreground);
    return result;
}
fn void controls(el::Tree* tree, bool disabled = false, bool reversed = false, bool selected = false)
{
    theme::Theme colors = theme::dark();
    el::Element first = description(kit::button((el::Key)2, "Add", (ui::Action)1).styled(kit::ButtonVariant.PRIMARY)
        .disabled(disabled).selected(selected), colors).width(el::px(100)).on_action((ui::Action)1);
    el::Element second = description(kit::button((el::Key)3, "Reset", (ui::Action)2).sized(kit::Size.SMALL), colors)
        .width(el::px(80)).on_action((ui::Action)2);
    tree.@frame({0, 0, 200, 100}, el::box(ROOT, 0).column(0, 5); el::Frame f)
    {
        if (reversed) (void)f.add(f.root()!!, second)!!;
        (void)f.add(f.root()!!, first)!!;
        if (!reversed) (void)f.add(f.root()!!, second)!!;
        f.finish()!!;
    }!!;
}
fn void interaction(el::Tree* tree)
{
    controls(tree);
    el::Key[2] path = {ROOT, (el::Key)2};
    el::ElementId id = tree.find(path[..])!!;
    (void)tree.pointer({.x = 10, .y = 10, .pressed = true, .down = true})!!;
    check(tree.pointer({.x = 10, .y = 10, .released = true})!! == (ui::Action)1 && tree.focused()!!.equals(id), "Pointer activates and focuses control");
    (void)tree.key(input::Key.ENTER, true)!!;
    check(tree.key(input::Key.ENTER, false)!! == (ui::Action)1, "Keyboard release uses the same action");
    el::ActionRoute route = tree.action_route((ui::Action)1)!!;
    check(tree.next_action(&route)!!.present, "Control participates in committed action delivery");
    controls(tree, false, true, true);
    check(tree.find(path[..])!!.equals(id) && tree.focused()!!.equals(id) && tree.activations(id)!! == 2 && tree.hit(10, 40)!!.id.equals(id),
        "Reorder and selected rebuild retain keyed focus and activation count");
    (void)tree.key(input::Key.SPACE, true)!!;
    controls(tree, true, true, true);
    check(!tree.focused()!!.slot && !tree.hit(10, 40)!!.action && !tree.key(input::Key.SPACE, false)!!, "Disable clears focus and held activation");
    (void)tree.key(input::Key.TAB, true)!!;
    check(!tree.focused()!!.equals(id), "Tab skips disabled control");
    sz count = tree.quads()!!.len;
    tree.@frame({0, 0, 200, 100}, el::box(ROOT, 0).column(0, 0); el::Frame f)
    {
        (void)f.add(f.root()!!, description(kit::button((el::Key)2, "Pending", (ui::Action)1), theme::light()))!!;
        f.layout()!!; f.prepaint()!!; f.paint()!!;
    }!!;
    check(tree.quads()!!.len == count && !tree.hit(10, 40)!!.action && tree.find(path[..])!!.equals(id), "Aborted changes preserve disabled state");
}
fn void static_alignment(el::Tree* tree)
{
    tree.@frame({0, 0, 100, 80}, el::box(ROOT, 0).column(0, 0); el::Frame f)
    {
        for (uint i = 0; i < 3; i++)
        {
            (void)f.add(f.root()!!, el::box((el::Key)(i + 2), 20).width(el::px(40)).inset(4)
                .label("A", 1, ui::rgb(0xffffff)).text_align((el::TextAlign)i))!!;
        }
        check(@fault_is(f.add(f.root()!!, el::box((el::Key)8, 20).text_field((ui::Action)1, "A", 16, {}, ui::rgb(0xffffff))
            .text_align(el::TextAlign.CENTER)), el::INVALID_ELEMENT), "Static alignment cannot alter editor geometry");
        f.finish()!!;
    }!!;
    gpu::Quad[] quads = tree.quads()!!;
    sz count = quads.len / 3;
    check(count > 0 && quads.len == count * 3, "Identical labels produce matching glyph quads");
    for (sz i = 0; i < count; i++)
    {
        check(quads[i + count].x == quads[i].x + 13 && quads[i + 2 * count].x == quads[i].x + 26 &&
            quads[i + count].y == quads[i].y + 20, "Center/end translate glyphs using final padded content width");
    }
}
fn void run()
{
    values();
    gpui::App app; app.init()!!;
    el::Tree tree; tree.init(&app)!!;
    interaction(&tree); static_alignment(&tree);
    tree.close()!!; app.close()!!;
    io::printn("Kit Button checks passed: light/dark/custom values, variants/sizes, selected/disabled precedence, keyed pointer/keyboard/actions, static label alignment and rollback");
}

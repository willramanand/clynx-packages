module view_cache_key_checks;
import ui, ui::views @public, ui::dynamic @public, ui::elements @public, std::io, libc;
alias views = module ui::views;
alias dynamic = module ui::dynamic;
alias el = module ui::elements;
struct Padded { bool flag; uint value; bool tail; }
struct Nested { Padded[2] items; float scale; char mark; }
fn void check(bool value, String message)
{
    if (!value) { io::eprintfn("VIEW CACHE KEY CHECK FAILED: %s", message); libc::exit(1); }
}
fn void poison(void* target, sz size, char byte) { char* bytes = target; for (sz i = 0; i < size; i++) bytes[i] = byte; }
<* Member-wise copy that leaves the destination's padding bytes untouched. *>
fn void copy_members(Type* target, Type* source) <Type>
{
    $switch Type::kind:
        $case STRUCT:
            $foreach $member : Type::members:
                copy_members{$member.type}(&target.$member, &source.$member);
            $endforeach
        $case ARRAY:
            for (usz i = 0; i < Type::len; i++) copy_members{Type::inner}(&(*target)[i], &(*source)[i]);
        $default:
            *target = *source;
    $endswitch
}
fn void padding_is_ignored()
{
    Nested a; Nested b; poison(&a, Nested::size, 0x00); poison(&b, Nested::size, 0xA5);
    foreach (i, value : (uint[2]){ 7, 9 })
    {
        a.items[i].flag = b.items[i].flag = true; a.items[i].value = b.items[i].value = value;
        a.items[i].tail = b.items[i].tail = false;
    }
    a.scale = b.scale = 1.5; a.mark = b.mark = 'x';
    check(!views::same_cache_bytes(&a, &b, Nested::size), "Fixture keeps differing padding bytes");
    check(views::same_cache_value{Nested}(&a, &b), "Equal members match despite padding");
    b.items[1].tail = true;
    check(!views::same_cache_value{Nested}(&a, &b), "Nested array member difference misses");
    b.items[1].tail = false; b.scale = -1.5;
    check(!views::same_cache_value{Nested}(&a, &b), "Float member difference misses");
}
fn void fill_key(views::CacheKey* key, char byte)
{
    poison(key, views::CacheKey::size, byte);
    key.bounds = { 1, 2, 30, 40 }; key.viewport = { 0, 0, 800, 600 }; key.scale = 2; key.path = {};
    key.glyph_context.supported = true; key.glyph_context.opaque = false;
    key.glyph_context.mode = ui::GlyphTextRenderingMode.SUBPIXEL;
    key.glyph_context.system_recommended = true; key.glyph_context.settings_available = false;
    key.glyph_settings.gamma_ratios = { 0.1, 0.2, 0.3, 0.4 }; key.glyph_settings.contrast = 1;
    key.glyph_settings.bgr = false; key.glyph_settings.grayscale_contrast = 0.5;
    key.glyph_context_enabled = true; key.count = 1;
    views::CacheAncestor* ancestor = &key.ancestors[0];
    ancestor.bounds = { 1, 2, 30, 40 }; ancestor.padding = 4; ancestor.insets = {};
    ancestor.clip = true; ancestor.scroll_x = false; ancestor.scroll_y = true; ancestor.opacity = 1;
    ancestor.text_rendering_mode = ui::GlyphTextRenderingMode.GRAYSCALE; ancestor.has_text_rendering_mode = true;
}
fn void cache_key_ignores_padding()
{
    views::CacheKey* a = mem::new(views::CacheKey); views::CacheKey* b = mem::new(views::CacheKey);
    defer { mem::free(a); mem::free(b); }
    fill_key(a, 0x00); fill_key(b, 0xA5);
    check(!views::same_cache_bytes(&a.ancestors[0], &b.ancestors[0], views::CacheAncestor::size),
        "Ancestor fixture keeps differing padding bytes");
    check(views::same_cache_key(a, b), "Equal cache keys hit despite padding");
    b.ancestors[0].scroll_x = true;
    check(!views::same_cache_key(a, b), "Ancestor member difference misses");
    b.ancestors[0].scroll_x = false; b.glyph_context.opaque = true;
    check(!views::same_cache_key(a, b), "Glyph context member difference misses");
}
fn void description_ignores_padding()
{
    dynamic::Description* a = mem::new(dynamic::Description); dynamic::Description* b = mem::new(dynamic::Description);
    el::Element* source = mem::new(el::Element);
    defer { mem::free(a); mem::free(b); mem::free(source); }
    poison(&b.value, el::Element::size, 0xA5);
    source.paint_opacity = 0.5; source.has_opacity = true; source.padding = 3;
    copy_members{el::Element}(&a.value, source); copy_members{el::Element}(&b.value, source);
    check(!views::same_cache_bytes(&a.value, &b.value, el::Element::size), "Element fixture keeps differing padding bytes");
    check(views::same_cache_description(a, b)!!, "Equal descriptions hit despite padding");
    b.value.has_opacity = false;
    check(!views::same_cache_description(a, b)!!, "Element member difference misses");
}
fn void run()
{
    padding_is_ignored();
    cache_key_ignores_padding();
    description_ignores_padding();
    io::printn("View cache key padding checks passed.");
}

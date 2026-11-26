// GPUI architectural adaptation: retained entity state, ephemeral element/scene
// descriptions, separate hit testing. Not an upstream-compatible GPUI port yet.
module ui;
import gpu, std::math, text, render::color, gpui::action, image;

excuse { SCENE_FULL, INVALID_RECT }
alias Action = action::Id;
struct Rect { float x, y, width, height; }
alias Color = color::Linear;
struct Element { Rect bounds; Color background; Action action; }
struct Column { float x, y, width, gap; }
struct Scene
{
    gpu::Quad[8192] quads;
    sz count;
    Element[64] elements;
    sz element_count;
    Rect clip_bounds;
    bool clipping;
    // Tree primitives are logical until scale_output; physical GlyphScene
    // packets remain device pixels and are explicitly tagged on publication.
    float logical_scale;
    bool[8192] device_quads;
    text::Atlas atlas;
    image::Atlas images;
    PathAAPlacementCache path_aa_cache;
}

fn Color rgb(uint packed) => color::srgb(packed);

fn Rect Column.next(&self, float height)
{
    Rect result = { self.x, self.y, self.width, height };
    self.y += height + self.gap;
    return result;
}

fn bool Rect.contains(self, float x, float y) =>
    x >= self.x && y >= self.y && x < self.x + self.width && y < self.y + self.height;

fn bool Rect.valid(self) => math::is_finite(self.x) && math::is_finite(self.y) &&
    math::is_finite(self.width) && math::is_finite(self.height) && self.width >= 0 && self.height >= 0 &&
    math::is_finite(self.x + self.width) && math::is_finite(self.y + self.height);
fn Rect? Rect.intersection(self, Rect other)
{
    if (!self.valid() || !other.valid()) return INVALID_RECT~;
    float x = self.x > other.x ? self.x : other.x;
    float y = self.y > other.y ? self.y : other.y;
    float right = self.x + self.width < other.x + other.width ? self.x + self.width : other.x + other.width;
    float bottom = self.y + self.height < other.y + other.height ? self.y + self.height : other.y + other.height;
    return {x, y, right > x ? right - x : 0, bottom > y ? bottom - y : 0};
}

macro void? Scene.@clip(&self, Rect bounds; @body())
{
    if (!bounds.valid()) return INVALID_RECT~;
    Rect prior = self.clip_bounds;
    bool enabled = self.clipping;
    self.clip_bounds = enabled ? prior.intersection(bounds)! : bounds;
    self.clipping = true;
    defer { self.clip_bounds = prior; self.clipping = enabled; }
    @body();
}

fn Element div(Rect bounds) => { .bounds = bounds };
fn Element Element.bg(self, Color background) { self.background = background; return self; }
fn Element Element.on_click(self, Action action) { self.action = action; return self; }

fn void Scene.reset(&self) { self.count = 0; self.element_count = 0; self.device_quads={}; }
fn void? Scene.reset_text(&self) { self.reset(); self.atlas.reset()!; }

fn void? Scene.quad(&self, Rect r, Color color)
{
    if (!r.valid()) return INVALID_RECT~;
    if (self.clipping) r = r.intersection(self.clip_bounds)!;
    if (!r.width || !r.height) return;
    if (self.count == self.quads.len) return SCENE_FULL~;
    self.quads[self.count++] = {.x = r.x, .y = r.y, .width = r.width, .height = r.height,
        .r = color.r, .g = color.g, .b = color.b, .a = color.a};
}

// A border is an inward stroke; zero stroke paints the whole rounded box.
// Rectangular cropping changes only the drawn quad, retaining the full shape.
fn void? Scene.rounded(&self, Rect original, Color color, float radius, float stroke = 0)
{
    if (!original.valid() || !math::is_finite(radius) || !math::is_finite(stroke) || radius < 0 || stroke < 0) return INVALID_RECT~;
    Rect bounds = self.clipping ? original.intersection(self.clip_bounds)! : original;
    if (!bounds.width || !bounds.height) return;
    if (self.count == self.quads.len) return SCENE_FULL~;
    float half = (original.width < original.height ? original.width : original.height) / 2;
    self.quads[self.count++] = {.x = bounds.x, .y = bounds.y, .width = bounds.width, .height = bounds.height,
        .r = color.r, .g = color.g, .b = color.b, .a = color.a,
        .shape_x = original.x, .shape_y = original.y, .shape_width = original.width, .shape_height = original.height,
        .radius = radius > half ? half : radius, .stroke = stroke > half ? half : stroke};
}

fn void? Scene.sprite_run(&self, image::Run run, Rect original, Color tint = {1, 1, 1, 1},SpriteTransform transform={1,0,0,1,0,0},bool grayscale=false)
{
    self.images.validate(run)!;
    if (!original.valid() || !transform.valid() || !tint.bounded()) return INVALID_RECT~;
    if(!transform.is_identity())
    {
        gpu::Quad quad={.r=tint.r,.g=tint.g,.b=tint.b,.a=tint.a,.u=(float)run.x,.v=(float)run.y,.uw=(float)run.width,.vh=(float)run.height,.image_mode=1,.image_page=run.page,
            .gradient_x=(float)run.x,.gradient_y=(float)run.y,.stop0=(float)run.width,.stop1=(float)run.height};
        if(!transform_sprite_quad(&quad,original,transform,self.clip_bounds,self.clipping)!)return;
        if(self.count==self.quads.len)return SCENE_FULL~;
        if(grayscale)quad.paint_mode=5;
        self.quads[self.count++]=quad;return;
    }
    Rect bounds = self.clipping ? original.intersection(self.clip_bounds)! : original;
    if (!bounds.width || !bounds.height) return;
    if (self.count == self.quads.len) return SCENE_FULL~;
    double horizontal = (double)run.width / original.width;
    double vertical = (double)run.height / original.height;
    float u = sprite_coordinate(run.x, run.width, ((double)bounds.x - original.x) * horizontal);
    float v = sprite_coordinate(run.y, run.height, ((double)bounds.y - original.y) * vertical);
    float right = sprite_coordinate(run.x, run.width, ((double)bounds.x - original.x + bounds.width) * horizontal);
    float bottom = sprite_coordinate(run.y, run.height, ((double)bounds.y - original.y + bounds.height) * vertical);
    if (right <= u || bottom <= v) return;
    self.quads[self.count++] = {.x = bounds.x, .y = bounds.y, .width = bounds.width, .height = bounds.height,
        .r = tint.r, .g = tint.g, .b = tint.b, .a = tint.a,
        .u = u, .v = v, .uw = right - u, .vh = bottom - v, .image_mode = 1,.image_page=run.page,.paint_mode=grayscale ? 4 : 0,
        // Untrimmed source run: filtering clamps here, so clipping never shifts edge texels.
        .gradient_x = (float)run.x, .gradient_y = (float)run.y, .stop0 = (float)run.width, .stop1 = (float)run.height};
}
fn float sprite_coordinate(uint origin, uint extent, double offset) @private
{
    if (offset < 0) offset = 0;
    if (offset > extent) offset = extent;
    return (float)((double)origin + offset);
}
fn void? Scene.sprite(&self, image::Owner owner, Rect original, Color tint = {1, 1, 1, 1},SpriteTransform transform={1,0,0,1,0,0},bool grayscale=false,uint frame=0)
{
    (void)owner.size(frame)!;
    if (!original.valid() || !transform.valid() || !tint.bounded()) return INVALID_RECT~;
    if(!transform.is_identity())
    {
        gpu::Quad preflight;
        if(!transform_sprite_quad(&preflight,original,transform,self.clip_bounds,self.clipping)!)return;
        if(self.count==self.quads.len)return SCENE_FULL~;
        self.sprite_run(self.images.prepare(owner,frame)!,original,tint,transform,grayscale)!;return;
    }
    Rect bounds = self.clipping ? original.intersection(self.clip_bounds)! : original;
    if (!bounds.width || !bounds.height) return;
    if (self.count == self.quads.len) return SCENE_FULL~;
    self.sprite_run(self.images.prepare(owner,frame)!, original, tint,transform,grayscale)!;
}

fn void? Scene.shaped_run(&self, text::Run run, float x, float y, Color color)
{
    if (!run.pixel_width || !run.pixel_height) return;
    float density=run.pixel_scale();
    if (!math::is_finite(density) || density<=0 || density>8) return INVALID_RECT~;
    Rect original = {x - run.offset_x, y - run.offset_y, (float)run.pixel_width/density, (float)run.pixel_height/density};
    if (!original.valid()) return INVALID_RECT~;
    Rect bounds = self.clipping ? original.intersection(self.clip_bounds)! : original;
    if (!bounds.width || !bounds.height) return;
    if (self.count == self.quads.len) return SCENE_FULL~;
    self.quads[self.count++] = {.x = bounds.x, .y = bounds.y, .width = bounds.width, .height = bounds.height,
        .r = color.r, .g = color.g, .b = color.b, .a = color.a,
        .u = (float)run.x + (bounds.x - original.x)*density, .v = (float)run.y + (bounds.y - original.y)*density,
        .uw = bounds.width*density, .vh = bounds.height*density};
}

fn void? Scene.add(&self, Element element)
{
    if (!element.bounds.valid()) return INVALID_RECT~;
    Rect hit_bounds = element.bounds;
    if (self.clipping) hit_bounds = hit_bounds.intersection(self.clip_bounds)!;
    if (!hit_bounds.width || !hit_bounds.height) return;
    if (self.element_count == self.elements.len) return SCENE_FULL~;
    self.quad(element.bounds, element.background)!;
    element.bounds = hit_bounds;
    self.elements[self.element_count++] = element;
}

fn Action Scene.hit(&self, float x, float y)
{
    for (sz i = self.element_count; i > 0; i--)
    {
        Element e = self.elements[i - 1];
        if (e.action && e.bounds.contains(x, y)) return e.action;
    }
    return (Action)0;
}

fn gpu::Quad[] Scene.paint(&self) => self.quads[:self.count];

// Temporary 5x7 ASCII bitmap labels, drawn through the same wgpu quad pipeline.
// Each row occupies five low bits; lowercase maps to uppercase. No shaping claim.
fn ulong glyph(char c) @private
{
    switch (c)
    {
        case 'A': return 0x11_11_11_1f_11_11_0e;
        case 'B': return 0x1e_11_11_1e_11_11_1e;
        case 'C': return 0x0e_11_10_10_10_11_0e;
        case 'D': return 0x1e_11_11_11_11_11_1e;
        case 'E': return 0x1f_10_10_1e_10_10_1f;
        case 'F': return 0x10_10_10_1e_10_10_1f;
        case 'G': return 0x0e_11_13_10_10_11_0e;
        case 'H': return 0x11_11_11_1f_11_11_11;
        case 'I': return 0x0e_04_04_04_04_04_0e;
        case 'J': return 0x0e_11_01_01_01_01_07;
        case 'K': return 0x11_12_14_18_14_12_11;
        case 'L': return 0x1f_10_10_10_10_10_10;
        case 'M': return 0x11_11_11_15_15_1b_11;
        case 'N': return 0x11_11_13_15_19_11_11;
        case 'O': return 0x0e_11_11_11_11_11_0e;
        case 'P': return 0x10_10_10_1e_11_11_1e;
        case 'Q': return 0x0d_12_15_11_11_11_0e;
        case 'R': return 0x11_12_14_1e_11_11_1e;
        case 'S': return 0x1e_01_01_0e_10_10_0f;
        case 'T': return 0x04_04_04_04_04_04_1f;
        case 'U': return 0x0e_11_11_11_11_11_11;
        case 'V': return 0x04_0a_11_11_11_11_11;
        case 'W': return 0x0a_15_15_15_11_11_11;
        case 'X': return 0x11_11_0a_04_0a_11_11;
        case 'Y': return 0x04_04_04_04_0a_11_11;
        case 'Z': return 0x1f_10_08_04_02_01_1f;
        case '0': return 0x0e_11_19_15_13_11_0e;
        case '1': return 0x0e_04_04_04_04_0c_04;
        case '2': return 0x1f_10_08_04_02_11_0e;
        case '3': return 0x1e_01_01_0e_01_01_1e;
        case '4': return 0x02_02_1f_12_0a_06_02;
        case '5': return 0x1e_01_01_1e_10_10_1f;
        case '6': return 0x0e_11_11_1e_10_10_0e;
        case '7': return 0x08_08_04_04_02_01_1f;
        case '8': return 0x0e_11_11_0e_11_11_0e;
        case '9': return 0x0e_01_01_0f_11_11_0e;
        case '-': return 0x00_00_00_1f_00_00_00;
        case '.': return 0x04_00_00_00_00_00_00;
        case ':': return 0x00_04_00_00_04_00_00;
        case '+': return 0x00_04_04_1f_04_04_00;
        default: return 0;
    }
}

fn void? Scene.text(&self, String text, float x, float y, float scale, Color color)
{
    foreach (char c : text)
    {
        if (c >= 'a' && c <= 'z') c -= 32;
        ulong bits = glyph(c);
        for (uint row = 0; row < 7; row++)
        {
            for (uint col = 0; col < 5; col++)
            {
                if ((bits >> (row * 8)) & (1UL << (4 - col)))
                {
                    self.quad({x + (float)col * scale, y + (float)row * scale, scale, scale}, color)!;
                }
            }
        }
        x += 6 * scale;
    }
}

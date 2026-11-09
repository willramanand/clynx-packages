// GPUI architectural adaptation: retained entity state, ephemeral element/scene
// descriptions, separate hit testing. Not an upstream-compatible GPUI port yet.
module ui;
import gpu;

excuse { SCENE_FULL, INVALID_RECT }
typedef Action = uint;
struct Rect { float x, y, width, height; }
struct Color { float r, g, b, a; }
struct Element { Rect bounds; Color background; Action action; }
struct Column { float x, y, width, gap; }
struct Scene
{
    gpu::Quad[8192] quads;
    sz count;
    Element[64] elements;
    sz element_count;
}

fn Color rgb(uint color) => {
    (float)((color >> 16) & 255) / 255.0f,
    (float)((color >> 8) & 255) / 255.0f,
    (float)(color & 255) / 255.0f, 1.0f
};

fn Rect Column.next(&self, float height)
{
    Rect result = { self.x, self.y, self.width, height };
    self.y += height + self.gap;
    return result;
}

fn bool Rect.contains(self, float x, float y) =>
    x >= self.x && y >= self.y && x < self.x + self.width && y < self.y + self.height;

fn Element div(Rect bounds) => { .bounds = bounds };
fn Element Element.bg(self, Color background) { self.background = background; return self; }
fn Element Element.on_click(self, Action action) { self.action = action; return self; }

fn void Scene.reset(&self) { self.count = 0; self.element_count = 0; }

fn void? Scene.quad(&self, Rect r, Color color)
{
    if (self.count == self.quads.len) return SCENE_FULL~;
    if (!(r.width >= 0 && r.height >= 0)) return INVALID_RECT~;
    self.quads[self.count++] = { r.x, r.y, r.width, r.height, color.r, color.g, color.b, color.a };
}

fn void? Scene.add(&self, Element element)
{
    if (self.element_count == self.elements.len) return SCENE_FULL~;
    self.quad(element.bounds, element.background)!;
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
